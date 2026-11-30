import Foundation

// VENTLINE engine: patient state -> rules -> guardrails -> one next step.
// Ported 1:1 from the web engine v0.3.3 (index.html, section 3). Verified against
// Tests/golden.json, which the web engine generated (Tests/gen-golden.js).

enum Sev: String, Codable {
    case crit, warn, info, ok
    var rank: Int { switch self { case .crit: return 3; case .warn: return 2; case .info: return 1; case .ok: return 0 } }
}

enum Param: String, Codable, CaseIterable {
    case vt, rr, peep, fio2, ie, ps
    var label: String {
        switch self { case .vt: return "VT"; case .rr: return "Rate"; case .peep: return "PEEP"; case .fio2: return "FiO₂"; case .ie: return "I:E"; case .ps: return "PS" }
    }
}

/// Ordered change set, as in the JS object literal (insertion order is display order).
struct Change: Codable, Equatable {
    var items: [(Param, Double)] = []
    init(_ pairs: [(Param, Double)] = []) { items = pairs }
    subscript(_ k: Param) -> Double? { items.first { $0.0 == k }?.1 }
    var keys: [Param] { items.map { $0.0 } }
    var isEmpty: Bool { items.isEmpty }
    mutating func remove(_ k: Param) { items.removeAll { $0.0 == k } }
    static func == (a: Change, b: Change) -> Bool { a.items.count == b.items.count && zip(a.items, b.items).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 } }
    enum CodingKeys: CodingKey { case k, v }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let k = try c.decode([Param].self, forKey: .k), v = try c.decode([Double].self, forKey: .v)
        items = Array(zip(k, v))
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(items.map { $0.0 }, forKey: .k); try c.encode(items.map { $0.1 }, forKey: .v)
    }
}

struct Settings: Codable, Equatable {
    var vt: Double
    var rr: Double
    var peep: Double
    var fio2: Double
    var ie: Double
    var ps: Double?
    var mode: String = "AC"

    func value(_ k: Param) -> Double? {
        switch k { case .vt: return vt; case .rr: return rr; case .peep: return peep; case .fio2: return fio2; case .ie: return ie; case .ps: return ps }
    }
    mutating func set(_ k: Param, _ v: Double) {
        switch k { case .vt: vt = v; case .rr: rr = v; case .peep: peep = v; case .fio2: fio2 = v; case .ie: ie = v; case .ps: ps = v }
    }
    mutating func apply(_ c: Change) { for (k, v) in c.items { set(k, v) } }
}

struct Conditions: Codable, Equatable {
    var hypox = false, obstr = false, tbi = false, shock = false, chest = false, burn = false, metab = false
    var active: [String] {
        [("hypoxic", hypox), ("obstructive", obstr), ("TBI", tbi), ("shock", shock), ("chest trauma", chest), ("burn", burn), ("metabolic acidosis", metab)].filter { $0.1 }.map { $0.0 }
    }
}

struct Patient: Codable, Equatable {
    var proto: VentProtocol
    var device: String
    var kg: Double
    var actualKg: Double?
    var wLabel: String
    var male: Bool
    var heightIn: Double?
    var envName: String
}

struct Measurements: Codable, Equatable {
    var spo2: Double?, etco2: Double?, ppeak: Double?, pplat: Double?, sbp: Double?, hr: Double?
    var ph: Double?, paco2: Double?, pao2: Double?, hco3: Double?
    var acute = false, stack = false

    var hasAnyNumber: Bool { [spo2, etco2, ppeak, pplat, sbp, hr, ph, paco2, pao2, hco3].contains { $0 != nil } }

    func validate() -> [String] {
        var bad: [String] = []
        func chk(_ v: Double?, _ lo: Double, _ hi: Double, _ n: String) {
            if let v = v, v < lo || v > hi { bad.append("\(n) \(js(v)) looks wrong (expected \(js(lo))–\(js(hi))).") }
        }
        chk(spo2, 30, 100, "SpO₂"); chk(etco2, 0, 150, "EtCO₂"); chk(ppeak, 0, 80, "Peak"); chk(pplat, 0, 70, "Plateau")
        chk(ph, 6.5, 8, "pH"); chk(paco2, 5, 200, "PaCO₂"); chk(pao2, 10, 700, "PaO₂"); chk(sbp, 20, 300, "SBP")
        if let pk = ppeak, let pl = pplat, pl > pk { bad.append("Plateau cannot exceed peak. Re-measure with a 0.5 s pause.") }
        return bad
    }
}

struct Gap: Codable, Equatable { var v: Double; var t: Date }

struct Rec: Identifiable, Equatable, Codable {
    var id: String
    var sev: Sev
    var pri: Double = 0
    var title: String
    var body: String
    var src: String = ""
    var local = false
    var change: Change? = nil
    var guardNotes: [String] = []
    var blocked = false
    var bullets: [String] = []

    var category: Category { Category.of(id) }
    var uid: String { id + "|" + title }
}

/// Annunciator categories (flight-deck lamps).
enum Category: String, CaseIterable {
    case oxy = "OXY", co2 = "CO2", press = "PRESS", circ = "CIRC", dev = "DEV", info = "INFO"
    var name: String {
        switch self { case .oxy: return "Oxygenation"; case .co2: return "Ventilation"; case .press: return "Pressure"; case .circ: return "Circulation"; case .dev: return "Device"; case .info: return "Info" }
    }
    static func of(_ id: String) -> Category {
        func any(_ keys: [String]) -> Bool { keys.contains { id.contains($0) } }
        if any(["OXY", "SPO2"]) { return .oxy }
        if any(["ETCO2", "PACO2", "CEILING", "-PH", "HOLD"]) { return .co2 }
        if any(["PEAK", "PPLAT", "VTKG", "OBSTR", "-IE"]) { return .press }
        if any(["SHOCK", "DISC"]) { return .circ }
        if any(["DEV"]) { return .dev }
        return .info
    }
}

struct Limits {
    var rr: (Double, Double), peep: (Double, Double), fio2: (Double, Double), vt: (Double, Double)
    var why: [Param: String]
    func range(_ k: Param) -> (Double, Double)? {
        switch k { case .rr: return rr; case .peep: return peep; case .fio2: return fio2; case .vt: return vt; default: return nil }
    }
}

struct EngineState {
    var patient: Patient
    var settings: Settings
    var tableHi: Bool
    var cond: Conditions
    var gap: Gap?
    var lastVentMin: Double?
    var nowMin: Double
}

struct Ctx {
    let m: Measurements
    let s: Settings
    let p: Patient
    let cond: Conditions
    let dev: Device
    let vtKg: Double
    let tbl: [(Double, Double)]
    let tname: String
    let gap: Gap?
    let state: EngineState
    var proto: VentProtocol { p.proto }
}

func paramLabel(_ k: Param) -> String { k.label }
func fmt(_ k: Param, _ v: Double?) -> String {
    guard let v = v else { return "–" }
    if k == .fio2 { return fixed(v, 2) }
    if k == .ie { return "1:" + js(v) }
    return js(jsRound(v * 10) / 10)
}

enum Engine {
    static let holdMin: Double = 15 // LOCAL: wait for CO2 to settle after a rate or VT change

    static func limits(_ st: EngineState) -> Limits {
        let p = K.proto(st.patient.proto), d = K.device(st.patient.device)
        let kg = st.patient.kg
        let pName = p.src.label
        var why: [Param: String] = [:]
        why[.rr] = p.rr.upperBound > d.rr.upperBound
            ? "\(d.name) range \(js(d.rr.lowerBound))–\(js(d.rr.upperBound)) (\(Source.cpg.label) \(d.sec))"
            : "protocol max \(js(p.rr.upperBound)) (\(pName))"
        why[.peep] = p.peep.upperBound > d.peep.upperBound
            ? "\(d.name) range \(js(d.peep.lowerBound))–\(js(d.peep.upperBound))"
            : "protocol range \(js(p.peep.lowerBound))–\(js(p.peep.upperBound))"
        why[.fio2] = (d.fio2.upperBound < 1 || d.fio2.lowerBound > 0.21)
            ? "\(d.name) delivers \(js(jsRound(d.fio2.lowerBound * 100)))–\(js(jsRound(d.fio2.upperBound * 100))) %"
            : "protocol range"
        why[.vt] = "4–8 mL/kg (\(js(jsRound(4 * kg)))–\(js(jsRound(8 * kg))) mL)"
        return Limits(
            rr: (max(p.rr.lowerBound, d.rr.lowerBound), min(p.rr.upperBound, d.rr.upperBound)),
            peep: (max(p.peep.lowerBound, d.peep.lowerBound), min(p.peep.upperBound, d.peep.upperBound)),
            fio2: (max(p.fio2.lowerBound, d.fio2.lowerBound), min(p.fio2.upperBound, d.fio2.upperBound)),
            vt: (jsRound(p.vtKg.lowerBound * kg), jsRound(p.vtKg.upperBound * kg)),
            why: why)
    }

    static func guardChange(_ change: Change, _ st: EngineState) -> (Change, [String]) {
        let L = limits(st)
        var out = Change(), notes: [String] = []
        for (k, v0) in change.items {
            var v = v0
            if let rg = L.range(k) {
                let g = clampD(v, rg.0, rg.1)
                if g != v { notes.append("\(paramLabel(k)) \(fmt(k, v)) is outside \(L.why[k] ?? ""); held at \(fmt(k, g))."); v = g }
            }
            out.items.append((k, v))
        }
        return (out, notes)
    }

    static func makeCtx(_ m: Measurements, _ st: inout EngineState, now: Date = Date()) -> Ctx {
        if let a = m.paco2, let e = m.etco2, e > 5 { st.gap = Gap(v: r1(a - e), t: now) }
        let s = st.settings, p = st.patient
        return Ctx(m: m, s: s, p: p, cond: st.cond, dev: K.device(p.device), vtKg: s.vt / p.kg,
                   tbl: st.tableHi ? K.tblHi : K.tblLo, tname: st.tableHi ? "higher-PEEP" : "lower-PEEP", gap: st.gap, state: st)
    }

    struct Result { var recs: [Rec]; var next: Rec? }

    static func evaluate(_ m: Measurements, _ st: inout EngineState) -> Result {
        let c = makeCtx(m, &st)
        var recs: [Rec] = []
        for rule in Rules.all {
            for var r in rule.run(c) { if r.id.isEmpty { r.id = rule.id }; recs.append(r) }
        }
        for i in recs.indices {
            guard let ch = recs[i].change else { continue }
            let (g, notes) = guardChange(ch, st)
            var change = g
            recs[i].guardNotes = notes
            for k in change.keys where abs((st.settings.value(k) ?? 0) - (change[k] ?? 0)) <= 1e-6 { change.remove(k) }
            if change.isEmpty {
                if !notes.isEmpty { recs[i].title += " — blocked by limit"; recs[i].blocked = true }
                recs[i].change = nil
            } else {
                recs[i].change = change
            }
        }
        // Stable sort, same keys as the JS comparator.
        let indexed = recs.enumerated().sorted { a, b in
            let x = a.element, y = b.element
            if x.sev.rank != y.sev.rank { return x.sev.rank > y.sev.rank }
            let xc = x.change != nil ? 1 : 0, yc = y.change != nil ? 1 : 0
            if xc != yc { return xc > yc }
            if x.pri != y.pri { return x.pri > y.pri }
            return a.offset < b.offset
        }
        recs = indexed.map { $0.element }
        let next = recs.first { $0.change != nil } ?? recs.first { $0.sev != .ok } ?? recs.first
        return Result(recs: recs, next: next)
    }

    static func ventHold(_ c: Ctx, critical: Bool) -> Rec? {
        guard !critical, let last = c.state.lastVentMin else { return nil }
        let since = jsRound(c.state.nowMin - last)
        if since >= holdMin { return nil }
        return Rec(id: "HOLD-VENT", sev: .info, pri: -1, title: "CO₂ still settling — \(js(holdMin - since)) min left",
                   body: "Rate or VT changed \(js(since)) min ago. CO₂ takes about \(js(holdMin)) min to settle; acting earlier stacks corrections and overshoots. Re-check after the hold.",
                   src: "hold time", local: true)
    }

    static func nearestIdx(_ tbl: [(Double, Double)], _ fio2: Double, _ peep: Double) -> Int {
        var bi = 0, bd = 1e9
        for (i, q) in tbl.enumerated() { let d = abs(q.0 - fio2) * 20 + abs(q.1 - peep); if d < bd { bd = d; bi = i } }
        return bi
    }

    struct Step { var fio2: Double; var peep: Double; var onTable: Bool }

    /// One step along a PEEP/FiO2 table. On-table pair: adjacent pair. Off-table pair: one level on the
    /// axis that is out of line, so the patient walks onto the table without large jumps.
    static func tableStep(_ tbl: [(Double, Double)], _ fio2: Double, _ peep: Double, _ dir: Int) -> Step? {
        func eq(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }
        let levels = Array(Set(tbl.map { $0.1 })).sorted()
        let fLevels = Array(Set(tbl.map { $0.0 })).sorted()
        if let idx = tbl.firstIndex(where: { eq($0.0, fio2) && eq($0.1, peep) }) {
            let j = idx + dir
            if j < 0 || j >= tbl.count { return nil }
            return Step(fio2: tbl[j].0, peep: tbl[j].1, onTable: true)
        }
        let lvl = levels.filter { $0 <= peep + 0.001 }.last ?? levels[0]
        let fs = tbl.filter { eq($0.1, lvl) }.map { $0.0 }
        let fmax = fs.max() ?? 1
        if dir > 0 {
            if fio2 > fmax + 0.001 {
                guard let p = levels.first(where: { $0 > peep + 0.001 }) else { return nil }
                return Step(fio2: fio2, peep: p, onTable: false)
            }
            guard let f = fLevels.first(where: { $0 > fio2 + 0.001 }) else { return nil }
            return Step(fio2: f, peep: peep, onTable: false)
        } else {
            if fio2 > fmax + 0.001 {
                guard let f = fLevels.reversed().first(where: { $0 < fio2 - 0.001 }) else { return nil }
                return Step(fio2: max(f, fmax), peep: peep, onTable: false)
            }
            guard let p = levels.reversed().first(where: { $0 < peep - 0.001 }) else { return nil }
            return Step(fio2: fio2, peep: p, onTable: false)
        }
    }
}
