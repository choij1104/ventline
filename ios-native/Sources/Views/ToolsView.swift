import SwiftUI

struct ToolsView: View {
    @EnvironmentObject var store: Store
    // oxygen
    @State private var dCylinder = true
    @State private var cap: Double? = 425
    @State private var full: Double? = 2200
    @State private var gauge: Double?
    @State private var factor: Double = 1.5
    @State private var o2Out: Rec?
    // wean
    @State private var wF: Double?
    @State private var wP: Double?
    @State private var ws = Tools.WeanScreen()
    @State private var wsOut: Rec?
    @State private var tSpo2: Double?
    @State private var tPo2: Double?
    @State private var tVt: Double?
    @State private var tRr: Double?
    @State private var tPh: Double?
    @State private var tMin: Double?
    @State private var distress = [false, false, false, false, false]
    @State private var tolOut: Rec?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let s = store.session {
                        mechanics(s)
                        vtTable(s)
                    } else {
                        PanelBox(title: "Mechanics") { Text("Set up a patient first. Mechanics and the tidal volume table use the current settings.").font(VL.ui(15)).foregroundStyle(VL.dim) }
                    }
                    oxygen
                    peepTables
                    wean
                }
                .padding(14)
            }
            .screen()
            .navigationTitle("Tools").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { InfoButton() } }
        }
    }

    func mechanics(_ s: Session) -> some View {
        PanelBox(title: "Mechanics", trailing: "LOCAL physiology") {
            ForEach(Tools.mechanics(s.settings, s.lastMeas)) { r in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(r.name).font(VL.ui(15)).foregroundStyle(VL.text)
                        Spacer()
                        Text(r.value).font(VL.mono(16, .bold)).foregroundStyle(VL.green)
                    }
                    Text(r.note).font(VL.ui(12)).foregroundStyle(VL.faint)
                }
                .padding(.vertical, 4)
                Divider().overlay(VL.line)
            }
            Text("Uses the current settings and the last readings from the Vent screen. Formulas are standard respiratory physiology; no target is claimed where the sources give none.")
                .font(VL.ui(12)).foregroundStyle(VL.faint).fixedSize(horizontal: false, vertical: true)
        }
    }

    func vtTable(_ s: Session) -> some View {
        let kg = s.patient.kg
        return PanelBox(title: "Tidal volume quick table", trailing: s.patient.wLabel) {
            HStack(spacing: 6) {
                ForEach([4.0, 5, 6, 7, 8], id: \.self) { x in
                    let cur = abs(s.settings.vt / kg - x) < 0.25
                    VStack(spacing: 2) {
                        Text("\(js(x)) mL/kg").font(VL.mono(11, cur ? .bold : .regular)).foregroundStyle(cur ? VL.bg : VL.dim)
                        Text(js(jsRound(x * kg))).font(VL.mono(18, .bold)).foregroundStyle(cur ? VL.bg : VL.text)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(cur ? VL.green : VL.panel2, in: RoundedRectangle(cornerRadius: 6))
                }
            }
            SourceLine(src: cite(.cpg, "Initial settings: VT 4–8 mL/kg"), id: "")
        }
    }

    var oxygen: some View {
        PanelBox(title: "Oxygen duration") {
            Picker("Cylinder", selection: $dCylinder) {
                Text("D (≈ 425 L at 2200 psi)").tag(true)
                            Text("Other cylinder").tag(false)
            }.pickerStyle(.segmented)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                if !dCylinder {
                    NumField(label: "Full capacity (L)", value: $cap)
                    NumField(label: "Full pressure (psi)", value: $full)
                }
                NumField(label: "Gauge now (psi)", value: $gauge)
            }
            Picker("Planning factor", selection: $factor) { Text("Plan 1.5×").tag(1.5)
                            Text("Plan 2×").tag(2.0) }.pickerStyle(.segmented)
            PrimaryButton(title: "Calculate") {
                hideKeyboard()
                guard let s = store.session else { o2Out = Rec(id: "O2", sev: .warn, title: "Set up a patient first", body: "Uses current VT, rate and FiO₂."); return }
                let c: Double? = dCylinder ? 425 : cap
                let f: Double = dCylinder ? 2200 : (full ?? 2200)
                guard let cc = c, cc > 0, let g = gauge, g > 0 else { o2Out = Rec(id: "O2", sev: .warn, title: "Enter capacity and gauge pressure", body: ""); return }
                o2Out = Tools.oxygen(s.settings, capacity: cc, fullPsi: f, gaugePsi: g, factor: factor, custom: !dCylinder)
            }
            if let r = o2Out { RecCard(rec: r) }
            SourceLine(src: cite(.cpg, "O₂ requirement: minute ventilation × FiO₂ = L/min of O₂; D cylinder ≈ 425 L at 2200 psi; plan 1.5–2× for fill, leaks, dead space"), id: "")
        }
    }

    var peepTables: some View {
        let s = store.session
        return PanelBox(title: "ARDSnet PEEP / FiO₂ tables") {
            table("Lower PEEP / higher FiO₂", K.tblLo, on: s.map { !$0.tableHi } ?? false, s?.settings)
            table("Higher PEEP / lower FiO₂", K.tblHi, on: s.map { $0.tableHi } ?? false, s?.settings)
            SourceLine(src: cite(.ards, "PEEP/FiO₂ tables"), id: "")
        }
    }

    func table(_ title: String, _ tbl: [(Double, Double)], on: Bool, _ set: Settings?) -> some View {
        let cur = (on && set != nil) ? Engine.nearestIdx(tbl, set!.fio2, set!.peep) : -1
        return VStack(alignment: .leading, spacing: 6) {
            Text(title + (on ? "  · in use" : "")).font(VL.mono(12, .bold)).foregroundStyle(on ? VL.cyan : VL.dim)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    VStack(spacing: 3) {
                        Text("FiO₂").font(VL.mono(11, .bold)).foregroundStyle(VL.dim).frame(width: 44, height: 28)
                        Text("PEEP").font(VL.mono(11, .bold)).foregroundStyle(VL.dim).frame(width: 44, height: 28)
                    }
                    ForEach(Array(tbl.enumerated()), id: \.offset) { i, q in
                        VStack(spacing: 3) {
                            Text(fixed(q.0, 1)).font(VL.mono(13)).foregroundStyle(VL.text).frame(width: 38, height: 28)
                            Text(js(q.1)).font(VL.mono(14, .bold)).foregroundStyle(i == cur ? VL.bg : VL.text)
                                .frame(width: 38, height: 28)
                                .background(i == cur ? VL.green : VL.panel2, in: RoundedRectangle(cornerRadius: 4))
                        }
                    }
                }
            }
        }
    }

    var wean: some View {
        VStack(spacing: 14) {
            PanelBox(title: "Daily SBT screen") {
                Text("ARDSnet Part II A. CPG 92 has no weaning protocol; it names pressure support as the ideal weaning mode.")
                    .font(VL.ui(13)).foregroundStyle(VL.faint).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    NumField(label: "FiO₂", value: $wF)
                    NumField(label: "PEEP", value: $wP)
                }
                ToggleRow(title: "PEEP and FiO₂ ≤ yesterday", on: $ws.prevOK)
                ToggleRow(title: "Acceptable spontaneous effort", on: $ws.effortOK)
                ToggleRow(title: "SBP ≥ 90 without pressors", on: $ws.sbpOK)
                ToggleRow(title: "Neuromuscular blockade", on: $ws.nmb)
                Text("Effort may be checked by cutting the set rate 50 % for 5 minutes.").font(VL.ui(13)).foregroundStyle(VL.faint)
                PrimaryButton(title: "Screen") {
                    hideKeyboard()
                    let f = wF ?? store.session?.settings.fio2, p = wP ?? store.session?.settings.peep
                    guard let ff = f, let pp = p else { wsOut = Rec(id: "WEAN", sev: .warn, title: "Enter FiO₂ and PEEP", body: ""); return }
                    wsOut = Tools.weanScreen(fio2: ff, peep: pp, ws)
                }
                if let r = wsOut { RecCard(rec: r) }
            }
            PanelBox(title: "SBT tolerance (up to 2 h)") {
                Text("T-piece, trach collar, or CPAP ≤ 5 with PS < 5; FiO₂ < 0.5, PEEP < 5.").font(VL.ui(13)).foregroundStyle(VL.faint)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    NumField(label: "SpO₂ %", value: $tSpo2)
                    NumField(label: "PaO₂ (opt.)", value: $tPo2)
                    NumField(label: "VT mL/kg", value: $tVt)
                    NumField(label: "Resp. rate", value: $tRr)
                    NumField(label: "pH", value: $tPh)
                    NumField(label: "Minutes", value: $tMin)
                }
                Text("DISTRESS SIGNS (TWO OR MORE = DISTRESS)").font(VL.mono(11, .bold)).foregroundStyle(VL.faint).padding(.top, 4)
                let signs = ["Heart rate > 120 % of baseline", "Marked accessory muscle use", "Abdominal paradox", "Diaphoresis", "Marked dyspnea"]
                ForEach(0..<5, id: \.self) { i in ToggleRow(title: signs[i], on: $distress[i]) }
                PrimaryButton(title: "Assess") {
                    hideKeyboard()
                    if tSpo2 == nil && tPo2 == nil { tolOut = Rec(id: "WEAN-B", sev: .warn, title: "Enter SpO₂ or PaO₂", body: ""); return }
                    tolOut = Tools.weanTolerance(spo2: tSpo2, pao2: tPo2, vtKg: tVt, rr: tRr, ph: tPh, minutes: tMin, distress: distress.filter { $0 }.count)
                }
                if let r = tolOut { RecCard(rec: r) }
            }
        }
    }
}
