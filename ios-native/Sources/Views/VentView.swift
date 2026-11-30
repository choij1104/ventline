import SwiftUI

/// Main working screen: settings readout, annunciators, electronic checklist, readings.
struct VentView: View {
    @EnvironmentObject var store: Store
    @State private var m = Measurements()
    @State private var problems: [String] = []
    @State private var showSettings = false
    @State private var showLog = false
    @State private var showAll = false
    @State private var showGas = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        if let s = store.session {
                            ReadoutPanel(session: s) { showSettings = true }
                            ChecklistPanel(session: s).id("top")
                            readings(s)
                            if !s.lastRecs.isEmpty {
                                PanelBox(title: "All findings", trailing: "\(s.lastRecs.count)") {
                                    DisclosureGroup(isExpanded: $showAll) {
                                        VStack(spacing: 8) { ForEach(s.lastRecs, id: \.uid) { RecCard(rec: $0) } }.padding(.top, 8)
                                    } label: { Text(showAll ? "Hide" : "Show every rule that fired").font(VL.ui(15)).foregroundStyle(VL.cyan) }
                                    .tint(VL.cyan)
                                }
                            }
                        } else {
                            Standby()
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                }
                .onChange(of: store.checkSeq) { _, _ in withAnimation { proxy.scrollTo("top", anchor: .top) } }
            }
            .screen()
            .navigationTitle("VENTLINE")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if store.session != nil {
                        Button { showLog = true } label: { Image(systemName: "chart.xyaxis.line") }.accessibilityLabel("Trends and log")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { InfoButton() }
            }
            .safeAreaInset(edge: .bottom) { if store.session != nil { runBar } }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Button("Done") { hideKeyboard() }
                    Spacer()
                    Button { run() } label: { Text("Run check").bold() }
                }
            }
            .sheet(isPresented: $showSettings) { if let s = store.session { SettingsSheet(session: s) } }
            .sheet(isPresented: $showLog) { LogView() }
            .onAppear {
                if let s = store.session, s.demo, m == Measurements() { m = s.lastMeas }
                showGas = [m.ph, m.paco2, m.pao2, m.hco3].contains { $0 != nil }
            }
        }
    }

    @ViewBuilder func readings(_ s: Session) -> some View {
        PanelBox(title: "Readings", trailing: "enter what you have") {
            let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
            LazyVGrid(columns: cols, spacing: 10) {
                NumField(label: "SpO₂ %", value: $m.spo2)
                NumField(label: "EtCO₂", value: $m.etco2)
                NumField(label: "Peak cmH₂O", value: $m.ppeak)
                NumField(label: "Plateau", value: $m.pplat)
                NumField(label: "SBP", value: $m.sbp)
                NumField(label: "HR", value: $m.hr)
            }
            DisclosureGroup(isExpanded: $showGas) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    NumField(label: "pH", value: $m.ph)
                    NumField(label: "PaCO₂ mmHg", value: $m.paco2)
                    NumField(label: "PaO₂ mmHg", value: $m.pao2)
                    NumField(label: "HCO₃⁻ mEq/L", value: $m.hco3)
                }
                .padding(.top, 8)
                if [m.ph, m.paco2, m.pao2, m.hco3].contains(where: { $0 != nil }) {
                    Button("Clear blood gas") { m.ph = nil; m.paco2 = nil; m.pao2 = nil; m.hco3 = nil }
                        .font(VL.ui(14)).foregroundStyle(VL.dim).frame(minHeight: 40)
                }
            } label: {
                Text(gasLabel).font(VL.mono(12, .bold)).tracking(1.2).foregroundStyle(VL.dim)
            }
            .tint(VL.dim)
            .frame(minHeight: 44)
            ToggleRow(title: "Sudden change (acute drop)", on: $m.acute)
            ToggleRow(title: "Breath stacking seen", on: $m.stack)
            ForEach(problems, id: \.self) { p in
                Text(p).font(VL.ui(14, .medium)).foregroundStyle(VL.red)
            }
            Text("SpO₂, EtCO₂ and peak pressure are enough to start. Add plateau and a blood gas when you have them. Re-measure about 5 minutes after any change.")
                .font(VL.ui(13)).foregroundStyle(VL.faint).fixedSize(horizontal: false, vertical: true)
        }
    }

    var gasLabel: String {
        let has = [m.ph, m.paco2, m.pao2, m.hco3].contains { $0 != nil }
        return has ? "BLOOD GAS · ENTERED" : "BLOOD GAS (IF YOU HAVE ONE)"
    }

    func run() {
        hideKeyboard()
        problems = store.runCheck(m)
        if problems.isEmpty { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    }

    var runBar: some View {
        VStack(spacing: 6) {
            if let p = problems.first {
                Text(p).font(VL.ui(13, .medium)).foregroundStyle(VL.red).lineLimit(2)
            }
            PrimaryButton(title: "Run check", color: VL.amber) { run() }
        }
        .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 6)
        .background(.ultraThinMaterial)
    }
}

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

struct Standby: View {
    @EnvironmentObject var store: Store
    var body: some View {
        PanelBox(title: "Standby") {
            Text("No patient").font(VL.mono(24, .bold)).foregroundStyle(VL.text)
            Text("Enter height, sex, protocol and ventilator in Setup. VENTLINE gives the initial settings, then one checklist per check: what is wrong, the next move, and the source behind it.")
                .font(VL.ui(15)).foregroundStyle(VL.dim).fixedSize(horizontal: false, vertical: true)
            PrimaryButton(title: "Open setup") { store.tab = .setup }
            GhostButton(title: "Load training patient") { store.loadDemo() }
        }
    }
}

/// Primary readout, styled like a ventilator settings strip.
struct ReadoutPanel: View {
    let session: Session
    let edit: () -> Void

    var body: some View {
        let s = session.settings, p = session.patient
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(p.wLabel).font(VL.mono(13, .bold)).foregroundStyle(VL.text)
                Text(p.proto.short).font(VL.mono(13)).foregroundStyle(VL.cyan)
                Text(K.device(p.device).name).font(VL.mono(13)).foregroundStyle(VL.dim).lineLimit(1)
                Spacer(minLength: 0)
                if session.demo { Tag(text: "TRAINING", color: VL.amber) }
            }
            HStack(spacing: 6) {
                cell("VT", js(s.vt), "\(js(r1(s.vt / p.kg)))/kg")
                cell("RATE", js(s.rr), "/min")
                cell("PEEP", js(s.peep), "cmH₂O")
                cell("FiO₂", fixed(s.fio2, 2), "")
                cell("I:E", "1:" + js(s.ie), "")
            }
            HStack {
                Text("MV \(js(r1(s.vt * s.rr / 1000))) L/min").font(VL.mono(12)).foregroundStyle(VL.dim)
                Spacer()
                Button(action: edit) {
                    Label("Edit settings", systemImage: "slider.horizontal.3").font(VL.mono(12, .bold)).foregroundStyle(VL.cyan)
                }
                .frame(minHeight: 44)
            }
            Lamps(state: session.checklist?.lamps() ?? [:])
        }
        .padding(12)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(VL.line))
    }

    func cell(_ k: String, _ v: String, _ u: String) -> some View {
        VStack(spacing: 2) {
            Text(k).font(VL.mono(10, .bold)).foregroundStyle(VL.dim)
            Text(v).font(VL.mono(22, .bold)).foregroundStyle(VL.green).lineLimit(1).minimumScaleFactor(0.6)
            Text(u).font(VL.mono(9)).foregroundStyle(VL.faint).lineLimit(1)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8)
        .background(VL.panel, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .combine)
    }
}

struct Lamps: View {
    let state: [Category: Sev]
    var body: some View {
        HStack(spacing: 6) {
            ForEach([Category.oxy, .co2, .press, .circ, .dev], id: \.self) { c in
                let s = state[c]
                let col = s.map { $0 == .ok ? VL.green : VL.color($0) } ?? VL.faint
                Text(c.rawValue).font(VL.mono(11, .heavy)).tracking(0.8)
                    .frame(maxWidth: .infinity, minHeight: 26)
                    .foregroundStyle(s == nil ? VL.faint : (s == .crit || s == .warn ? Color.black : col))
                    .background((s == .crit || s == .warn) ? col : Color.clear, in: RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(col.opacity(s == nil ? 0.4 : 0.9)))
                    .accessibilityLabel("\(c.name): \(s.map { VL.word($0) } ?? "no data")")
            }
        }
    }
}

/// Electronic checklist: one active item at a time, with Do it / Checked / Skip.
struct ChecklistPanel: View {
    @EnvironmentObject var store: Store
    let session: Session

    var body: some View {
        if let cl = session.checklist {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(cl.title.uppercased()).font(VL.mono(15, .heavy)).foregroundStyle(cl.sev == .ok ? VL.green : VL.color(cl.sev))
                    Spacer()
                    Text("\(cl.doneCount) / \(cl.actionable.count)").font(VL.mono(13, .bold)).foregroundStyle(VL.dim)
                }
                .padding(12)
                .background(VL.panel2)
                ForEach(Array(cl.items.enumerated()).filter { $0.element.state != .known }, id: \.element.id) { idx, it in
                    row(idx, it, active: idx == cl.activeIndex)
                    Divider().overlay(VL.line)
                }
                if cl.knownCount > 0 {
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(cl.items.filter { $0.state == .known }) { it in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("✓").font(VL.mono(13, .bold)).foregroundStyle(VL.faint)
                                    Text(it.rec.title).font(VL.ui(14)).foregroundStyle(VL.dim).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Text("Checked earlier for this patient and unchanged. A new value or a warning opens it again.")
                                .font(VL.ui(12)).foregroundStyle(VL.faint).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.top, 6)
                    } label: {
                        Text("ALREADY CHECKED (\(cl.knownCount))").font(VL.mono(12, .bold)).foregroundStyle(VL.faint)
                    }
                    .tint(VL.faint)
                    .padding(.horizontal, 12).frame(minHeight: 44)
                }
                if cl.activeIndex == nil {
                    Text("Checklist complete. Re-measure in about 5 minutes, then run the next check.")
                        .font(VL.ui(14)).foregroundStyle(VL.green).padding(12)
                }
            }
            .background(VL.panel, in: RoundedRectangle(cornerRadius: 10))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(cl.sev == .crit ? VL.red.opacity(0.6) : VL.line))
        } else {
            PanelBox(title: "Checklist") {
                Text("Enter readings below and run a check.").font(VL.ui(15)).foregroundStyle(VL.dim)
            }
        }
    }

    @ViewBuilder func row(_ idx: Int, _ it: ChecklistItem, active: Bool) -> some View {
        let r = it.rec
        let mark: String = {
            switch it.state { case .open: return active ? "▸" : "○"; case .done, .sensed, .known: return "✓"; case .skip: return "–"; case .recheck: return "↻" }
        }()
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(mark).font(VL.mono(16, .bold)).foregroundStyle(active ? VL.color(r.sev) : VL.faint).frame(width: 18)
                VStack(alignment: .leading, spacing: 3) {
                    if active && (r.sev == .crit || r.sev == .warn) {
                        Text(VL.word(r.sev)).font(VL.mono(11, .heavy)).foregroundStyle(VL.color(r.sev))
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(r.title).font(VL.ui(active ? 17 : 15, active ? .semibold : .regular))
                            .foregroundStyle(it.state == .open ? VL.text : VL.dim)
                            .strikethrough(it.state == .skip, color: VL.faint)
                            .fixedSize(horizontal: false, vertical: true)
                        if r.local { Tag(text: "LOCAL") }
                    }
                    if let t = stateTag(it) { Text(t).font(VL.mono(10, .bold)).foregroundStyle(VL.faint) }
                }
            }
            if active {
                if let ch = r.change {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(ch.keys, id: \.self) { k in
                            HStack(spacing: 8) {
                                Text(paramLabel(k)).font(VL.mono(15, .bold)).foregroundStyle(VL.dim).frame(width: 54, alignment: .leading)
                                Text(fmt(k, session.settings.value(k))).font(VL.mono(17)).foregroundStyle(VL.faint).strikethrough()
                                Image(systemName: "arrow.right").font(.system(size: 13, weight: .bold)).foregroundStyle(VL.dim)
                                Text(fmt(k, ch[k])).font(VL.mono(20, .heavy)).foregroundStyle(VL.cyan)
                            }
                        }
                    }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 6))
                    .accessibilityElement(children: .combine)
                }
                if !r.body.isEmpty { Text(r.body).font(VL.ui(15)).foregroundStyle(VL.text.opacity(0.86)).fixedSize(horizontal: false, vertical: true) }
                if !r.guardNotes.isEmpty { Text("Guardrail: " + r.guardNotes.joined(separator: " ")).font(VL.ui(13, .medium)).foregroundStyle(VL.amber).fixedSize(horizontal: false, vertical: true) }
                SourceLine(src: r.src, id: r.id)
                HStack(spacing: 10) {
                    if r.change != nil {
                        PrimaryButton(title: "Do it") { store.apply(idx); UINotificationFeedbackGenerator().notificationOccurred(.success) }
                    } else {
                        PrimaryButton(title: "Checked") { store.acknowledge(idx) }
                    }
                    GhostButton(title: "Skip") { store.skip(idx) }.frame(maxWidth: 110)
                }
            }
        }
        .padding(12)
        .background(active ? VL.color(r.sev).opacity(0.07) : Color.clear)
    }

    func stateTag(_ it: ChecklistItem) -> String? {
        switch it.state {
        case .sensed: return "SENSED NORMAL"
        case .skip: return "SKIPPED"
        case .recheck: return "SUPERSEDED — RECHECK"
        case .done: return it.acknowledged ? "CHECKED" : "DONE"
        case .known: return "ALREADY CHECKED"
        case .open: return nil
        }
    }
}

/// Manual settings edit.
struct SettingsSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let session: Session
    @State private var vt: Double?
    @State private var rr: Double?
    @State private var peep: Double?
    @State private var fio2: Double?
    @State private var ie: Double = 2
    @State private var ps: Double?
    @State private var tableHi = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    PanelBox(title: "Current ventilator settings") {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            NumField(label: "VT mL", value: $vt)
                            NumField(label: "Rate /min", value: $rr)
                            NumField(label: "PEEP", value: $peep)
                            NumField(label: "FiO₂ 0.21–1.0", value: $fio2)
                            NumField(label: "Pressure support", value: $ps)
                        }
                        Text("I:E").font(VL.mono(11, .medium)).foregroundStyle(VL.dim)
                        Picker("I:E", selection: $ie) {
                            ForEach([1, 1.5, 2, 3, 4, 5], id: \.self) { Text("1:" + js($0)).tag($0) }
                        }.pickerStyle(.segmented)
                        Text("PEEP/FiO₂ TABLE").font(VL.mono(11, .medium)).foregroundStyle(VL.dim).padding(.top, 4)
                        Picker("Table", selection: $tableHi) {
                            Text("Lower PEEP").tag(false)
                            Text("Higher PEEP").tag(true)
                        }.pickerStyle(.segmented)
                        if let L = store.limits {
                            Text("Limits for this protocol and ventilator: rate \(js(L.rr.0))–\(js(L.rr.1)), PEEP \(js(L.peep.0))–\(js(L.peep.1)), FiO₂ \(fixed(L.fio2.0, 2))–\(fixed(L.fio2.1, 2)), VT \(js(L.vt.0))–\(js(L.vt.1)) mL.")
                                .font(VL.ui(13)).foregroundStyle(VL.faint).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    PrimaryButton(title: "Save settings") {
                        var n = session.settings
                        if let v = vt { n.vt = v }; if let v = rr { n.rr = v }; if let v = peep { n.peep = v }
                        if let v = fio2 { n.fio2 = min(1, max(0.21, v)) }
                        n.ie = ie; n.ps = ps
                        store.updateSettings(n, tableHi: tableHi)
                        dismiss()
                    }
                }
                .padding(14)
            }
            .screen()
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .onAppear {
            let s = session.settings
            vt = s.vt; rr = s.rr; peep = s.peep; fio2 = s.fio2; ie = s.ie; ps = s.ps; tableHi = session.tableHi
        }
        .preferredColorScheme(.dark)
    }
}
