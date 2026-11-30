import Foundation
import SwiftUI

// On-device session state. Nothing leaves the device; there is no account and no network.

enum ItemState: String, Codable { case open, done, sensed, skip, recheck, known }

struct ChecklistItem: Codable, Identifiable {
    var rec: Rec
    var state: ItemState
    var acknowledged = false
    var id: String { rec.uid }
}

struct Checklist: Codable {
    var title: String
    var sev: Sev
    var items: [ChecklistItem]

    var actionable: [ChecklistItem] { items.filter { $0.state != .sensed && $0.state != .known } }
    var knownCount: Int { items.filter { $0.state == .known }.count }
    var doneCount: Int { actionable.filter { $0.state != .open }.count }
    var activeIndex: Int? { items.firstIndex { $0.state == .open } }

    /// `acked`: advisories (no setting change) already checked for this patient. If one comes back
    /// word for word it is folded as "already checked" instead of asking for another tap.
    /// WARNING-level (crit) items are never folded.
    static func build(_ recs: [Rec], acked: Set<String> = []) -> Checklist {
        let act = recs.filter { $0.sev != .ok }, sensed = recs.filter { $0.sev == .ok }
        let items = act.map { ChecklistItem(rec: $0, state: ($0.change == nil && $0.sev != .crit && acked.contains($0.uid)) ? .known : .open) }
            + sensed.map { ChecklistItem(rec: $0, state: .sensed) }
        var lit: [Category] = []
        for r in act where (r.sev == .crit || r.sev == .warn) && r.category != .info && !lit.contains(r.category) { lit.append(r.category) }
        let sev: Sev = act.contains { $0.sev == .crit } ? .crit : act.contains { $0.sev == .warn } ? .warn : .ok
        let title = !lit.isEmpty ? lit.map { $0.name }.joined(separator: " + ") : (act.isEmpty ? "All parameters normal" : "Routine checks")
        return Checklist(title: title, sev: sev, items: items)
    }

    /// Annunciator state per category; handled items dim one step.
    func lamps() -> [Category: Sev] {
        var st: [Category: Sev] = [:]
        for it in items where it.rec.category != .info {
            var s = it.rec.sev
            if [.done, .skip, .recheck, .known].contains(it.state) { s = s == .crit ? .warn : s == .warn ? .info : s }
            if let cur = st[it.rec.category] { if s.rank > cur.rank || (cur == .ok && s != .ok) { st[it.rec.category] = s } } else { st[it.rec.category] = s }
        }
        return st
    }
}

struct LogEntry: Codable, Identifiable {
    enum Kind: String, Codable { case setup, check, applied, checked, skipped, note }
    var id = UUID()
    var t = Date()
    var kind: Kind
    var text: String
    var meas: Measurements? = nil
    var settings: Settings? = nil
}

struct Session: Codable {
    var patient: Patient
    var settings: Settings
    var tableHi = false
    var cond = Conditions()
    var gap: Gap? = nil
    var lastVent: Date? = nil
    var checklist: Checklist? = nil
    var lastRecs: [Rec] = []
    var lastMeas = Measurements()
    var log: [LogEntry] = []
    var demo = false
    var acked: [String]? = nil
}

@MainActor
final class Store: ObservableObject {
    @Published var session: Session? { didSet { save() } }
    @Published var acceptedNotice: Bool { didSet { UserDefaults.standard.set(acceptedNotice, forKey: "acceptedNotice") } }
    @Published var tab: Tab = .vent
    @Published var toast: String? = nil
    @Published var checkSeq = 0
    @Published var practiceDone: Set<Int> { didSet { UserDefaults.standard.set(Array(practiceDone), forKey: "practiceDone") } }

    enum Tab: String, Hashable { case vent, setup, trouble, tools, cases }

    private let key = "ventline.session.v1"

    init() {
        acceptedNotice = UserDefaults.standard.bool(forKey: "acceptedNotice")
        practiceDone = Set(UserDefaults.standard.array(forKey: "practiceDone") as? [Int] ?? [])
        if let d = UserDefaults.standard.data(forKey: key), let s = try? JSONDecoder().decode(Session.self, from: d) { session = s }
    }

    private func save() {
        if let s = session, let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: key) }
        else if session == nil { UserDefaults.standard.removeObject(forKey: key) }
    }

    func flash(_ t: String) {
        toast = t
        Task { try? await Task.sleep(nanoseconds: 2_200_000_000); if toast == t { toast = nil } }
    }

    // MARK: Setup

    func start(_ r: SetupResult, cond: Conditions, demo: Bool = false) {
        var s = Session(patient: r.patient, settings: r.settings, cond: cond)
        s.demo = demo
        let d = K.device(r.patient.device)
        s.log.append(LogEntry(kind: .setup, text: "\(r.patient.wLabel); \(r.patient.proto.short); \(d.name); conditions: \(cond.active.isEmpty ? "none" : cond.active.joined(separator: ", "))", settings: r.settings))
        session = s
    }

    func clear() { session = nil }

    // MARK: Engine

    private func engineState(_ s: Session) -> EngineState {
        EngineState(patient: s.patient, settings: s.settings, tableHi: s.tableHi, cond: s.cond, gap: s.gap,
                    lastVentMin: s.lastVent.map { ($0.timeIntervalSince1970 / 60).rounded() },
                    nowMin: (Date().timeIntervalSince1970 / 60).rounded())
    }

    /// Runs one check. Returns validation problems, if any.
    @discardableResult
    func runCheck(_ m: Measurements) -> [String] {
        guard var s = session else { return [] }
        let bad = m.validate()
        if !bad.isEmpty { return bad }
        if !m.hasAnyNumber { return ["Enter at least one reading."] }
        var st = engineState(s)
        let res = Engine.evaluate(m, &st)
        s.gap = st.gap
        s.lastRecs = res.recs
        s.checklist = Checklist.build(res.recs, acked: Set(s.acked ?? []))
        s.lastMeas = m
        s.log.append(LogEntry(kind: .check, text: "Next: \(res.next?.title ?? "none")", meas: m, settings: s.settings))
        if s.log.count > 2000 { s.log.removeFirst(s.log.count - 2000) }
        session = s
        checkSeq += 1
        return []
    }

    func apply(_ idx: Int) {
        guard var s = session, var cl = s.checklist, idx < cl.items.count, let ch = cl.items[idx].rec.change else { return }
        let before = s.settings
        s.settings.apply(ch)
        if before.rr != s.settings.rr || before.vt != s.settings.vt { s.lastVent = Date() }
        let keys = ch.keys
        for i in cl.items.indices {
            if i == idx { cl.items[i].state = .done }
            else if cl.items[i].state == .open, let c = cl.items[i].rec.change, c.keys.contains(where: keys.contains) { cl.items[i].state = .recheck }
        }
        s.checklist = cl
        let summary = ch.items.map { "\(paramLabel($0.0)) \(fmt($0.0, before.value($0.0))) → \(fmt($0.0, $0.1))" }.joined(separator: ", ")
        s.log.append(LogEntry(kind: .applied, text: "\(cl.items[idx].rec.id): \(summary)", settings: s.settings))
        session = s
        flash("Done: " + ch.items.map { "\(paramLabel($0.0)) \(fmt($0.0, $0.1))" }.joined(separator: ", "))
    }

    func acknowledge(_ idx: Int) {
        guard var s = session, var cl = s.checklist, idx < cl.items.count else { return }
        cl.items[idx].state = .done; cl.items[idx].acknowledged = true
        s.checklist = cl
        var a = s.acked ?? []
        if !a.contains(cl.items[idx].rec.uid) { a.append(cl.items[idx].rec.uid) }
        s.acked = a
        s.log.append(LogEntry(kind: .checked, text: "\(cl.items[idx].rec.id): \(cl.items[idx].rec.title)"))
        session = s
    }

    func skip(_ idx: Int) {
        guard var s = session, var cl = s.checklist, idx < cl.items.count else { return }
        cl.items[idx].state = .skip
        s.checklist = cl
        s.log.append(LogEntry(kind: .skipped, text: "\(cl.items[idx].rec.id): \(cl.items[idx].rec.title)"))
        session = s
        flash("Logged as skipped")
    }

    func updateSettings(_ new: Settings, tableHi: Bool) {
        guard var s = session else { return }
        let before = s.settings
        if before.rr != new.rr || before.vt != new.vt { s.lastVent = Date() }
        s.settings = new
        s.tableHi = tableHi
        let diffs = Param.allCases.filter { before.value($0) != new.value($0) }
            .map { "\(paramLabel($0)) \(fmt($0, before.value($0))) → \(fmt($0, new.value($0)))" }
        if !diffs.isEmpty { s.log.append(LogEntry(kind: .applied, text: "Manual: " + diffs.joined(separator: ", "), settings: new)) }
        session = s
    }

    var limits: Limits? {
        guard let s = session else { return nil }
        return Engine.limits(engineState(s))
    }

    // MARK: Demo (training only)

    func loadDemo() {
        var i = SetupInput()
        i.setting = .edu; i.male = true; i.heightIn = 70; i.proto = .cpg92; i.device = "zoll731"; i.cond.chest = true
        guard case .success(let r) = SetupEngine.run(i) else { return }
        start(r, cond: i.cond, demo: true)
        runCheck(Measurements(spo2: 88, etco2: 52, ppeak: 29, pplat: 24, sbp: 104, hr: 112))
    }
}
