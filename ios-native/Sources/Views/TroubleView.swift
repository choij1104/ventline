import SwiftUI

struct TroubleView: View {
    @EnvironmentObject var store: Store
    @State private var peak: Double?
    @State private var plat: Double?
    @State private var highAlarm = true
    @State private var alarmOut: [Rec] = []
    @State private var ec: Double?
    @State private var ecRate: Double?
    @State private var ecOut: Rec?
    @State private var ph: Double?
    @State private var pco2: Double?
    @State private var hco3: Double?
    @State private var po2: Double?
    @State private var bFio2: Double?
    @State private var abgOut: [Rec] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    PanelBox(title: "Airway compromise first") {
                        StaticNote(text: "Disconnect the ventilator. Bag with a PEEP valve (if available) and 100 % O₂. Then work through DOPE.", src: cite(.cpg, "Troubleshooting: airway compromise"))
                        dope("D", "Displacement", "Check tube depth, confirm by direct or video laryngoscopy. Advanced: pull back to the original depth. Pulled out: do not advance without laryngoscopy or bougie. In doubt: remove and bag.")
                        dope("O", "Obstruction", "Suction if indicated.")
                        dope("P", "Pressure", "Tension pneumothorax / hemothorax, chest tube function, auto-PEEP (can mimic tension), escharotomy need, sedation or paralysis.")
                        dope("E", "Equipment", "Ventilator working, O₂ tank not empty, trace every tube to the patient.")
                        StaticNote(text: "Waveform capnography helps find the cause.", src: cite(.cpg, "DOPE"))
                    }

                    PanelBox(title: "Pressure alarm") {
                        Picker("Alarm", selection: $highAlarm) { Text("High pressure").tag(true)
                            Text("Low pressure").tag(false) }.pickerStyle(.segmented)
                        if highAlarm {
                            HStack(spacing: 10) {
                                NumField(label: "Peak cmH₂O", value: $peak)
                                NumField(label: "Plateau cmH₂O", value: $plat)
                            }
                        }
                        PrimaryButton(title: "Work the alarm", color: VL.amber) { hideKeyboard(); alarmOut = Tools.alarm(high: highAlarm, peak: peak, plateau: plat) }
                        ForEach(alarmOut, id: \.uid) { RecCard(rec: $0) }
                    }

                    PanelBox(title: "Low SpO₂") {
                        Bullets(items: [
                            "FiO₂ to 1.0. Check chest rise, EtCO₂, probe placement. Run DOPE.",
                            "At altitude, increase FiO₂.",
                            "Gradual decline: raise PEEP and FiO₂ stepwise on the ARDSnet table.",
                            "Recruitment by bag: PEEP valve 15–20 cmH₂O, five breaths, each held 5–8 s. Watch BP; stop if it falls. Clamp the tube when switching vent ↔ bag. Reassess for tension pneumothorax.",
                            "Check O₂ supply pressure and connections."])
                        SourceLine(src: cite(.cpg, "Changes in respiratory status: hypoxia"), id: "")
                    }

                    PanelBox(title: "EtCO₂ high or low") {
                        HStack(spacing: 10) {
                            NumField(label: "EtCO₂ now", value: $ec)
                            NumField(label: "Rate now", value: $ecRate)
                        }
                        PrimaryButton(title: "Work it") {
                            hideKeyboard()
                            let rr = ecRate ?? store.session?.settings.rr
                            if let e = ec, let r = rr { ecOut = Tools.etco2(e, rate: r) }
                            else { ecOut = Rec(id: "TR-EC", sev: .warn, title: "Enter EtCO₂ and rate", body: "") }
                        }
                        if let r = ecOut { RecCard(rec: r) }
                    }

                    PanelBox(title: "Blood gas") {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            NumField(label: "pH", value: $ph)
                            NumField(label: "PaCO₂ mmHg", value: $pco2)
                            NumField(label: "HCO₃⁻ mEq/L", value: $hco3)
                            NumField(label: "PaO₂ mmHg", value: $po2)
                            NumField(label: "FiO₂", value: $bFio2)
                        }
                        PrimaryButton(title: "Interpret") {
                            hideKeyboard()
                            guard let p = ph, let c = pco2 else { abgOut = [Rec(id: "ABG", sev: .warn, title: "Need pH and PaCO₂", body: "")]; return }
                            abgOut = Tools.abg(ph: p, paco2: c, hco3: hco3, pao2: po2, fio2: bFio2 ?? store.session?.settings.fio2)
                        }
                        ForEach(abgOut, id: \.uid) { RecCard(rec: $0) }
                        StaticNote(text: "CPG 92 normal values: pH 7.35–7.45, PaO₂ 75–100, PaCO₂ 35–45, HCO₃⁻ 22–26, BE −2 to +2. Pattern naming is standard acid–base physiology (LOCAL); compensation formulas are not applied. To act on a blood gas, enter it under Readings on the Vent screen.", src: cite(.cpg, "Normal ABG values"))
                    }
                }
                .padding(14)
            }
            .screen()
            .navigationTitle("Trouble").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { InfoButton() } }
        }
    }

    func dope(_ letter: String, _ word: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(letter).font(VL.mono(28, .heavy)).foregroundStyle(VL.amber).frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(word).font(VL.ui(16, .semibold)).foregroundStyle(VL.text)
                Text(text).font(VL.ui(15)).foregroundStyle(VL.text.opacity(0.82)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
