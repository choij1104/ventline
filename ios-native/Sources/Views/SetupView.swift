import SwiftUI

struct SetupView: View {
    @EnvironmentObject var store: Store
    @State private var input = SetupInput()
    @State private var heightCm: Double?
    @State private var result: [Rec] = []
    @State private var error: Rec?
    @State private var confirmNew = false
    @State private var inclusion = [false, false, false, false]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    PanelBox(title: "Patient") {
                        Picker("Setting", selection: $input.setting) {
                            ForEach(Setting.allCases) { Text($0.title).tag($0) }
                        }.pickerStyle(.menu).tint(VL.cyan)
                        Picker("Sex", selection: $input.male) {
                            Text("Male").tag(true)
                            Text("Female").tag(false)
                        }.pickerStyle(.segmented)
                        HStack(spacing: 10) {
                            NumField(label: "Height (in)", value: Binding(get: { input.heightIn }, set: { v in
                                input.heightIn = v
                                let cm = v.map { jsRound($0 * 2.54) }
                                if cm != heightCm { heightCm = cm }
                            }))
                            NumField(label: "or Height (cm)", value: Binding(get: { heightCm }, set: { v in
                                heightCm = v
                                let inch = v.map { r1($0 / 2.54) }
                                if let i = inch, let cur = input.heightIn, abs(i - cur) < 0.06 { return }
                                input.heightIn = inch
                            }))
                        }
                        Text("Height sets the predicted body weight. Actual weight is not used for tidal volume.")
                            .font(VL.ui(13)).foregroundStyle(VL.faint).fixedSize(horizontal: false, vertical: true)
                    }

                    PanelBox(title: "Protocol") {
                        Picker("Primary protocol", selection: $input.proto) {
                            ForEach(VentProtocol.allCases) { Text($0.short).tag($0) }
                        }.pickerStyle(.segmented)
                        Text(input.proto.title).font(VL.ui(14)).foregroundStyle(VL.dim)
                        if input.proto == .ards { ardsInclusion }
                    }

                    PanelBox(title: "Ventilator") {
                        Picker("Ventilator", selection: $input.device) {
                            ForEach(K.devices) { Text($0.menuName).tag($0.id) }
                        }.pickerStyle(.menu).tint(VL.cyan)
                        let d = K.device(input.device)
                        StaticNote(text: d.note, src: d.local ? "LOCAL" : cite(.cpg, d.sec))
                    }

                    PanelBox(title: "Conditions") {
                        ToggleRow(title: "Hypoxic at start", on: $input.cond.hypox)
                        ToggleRow(title: "Obstructive disease (asthma / COPD)", on: $input.cond.obstr)
                        ToggleRow(title: "Traumatic brain injury", on: $input.cond.tbi)
                        ToggleRow(title: "Hemorrhagic shock / hypotension", on: $input.cond.shock)
                        ToggleRow(title: "Chest trauma", on: $input.cond.chest)
                        ToggleRow(title: "Burn / inhalation injury", on: $input.cond.burn)
                        ToggleRow(title: "Known metabolic acidosis", on: $input.cond.metab)
                    }

                    if let e = error { RecCard(rec: e) }

                    PrimaryButton(title: store.session == nil ? "Calculate initial settings" : "Start new patient", color: VL.amber) {
                        hideKeyboard()
                        if store.session != nil { confirmNew = true } else { calculate() }
                    }

                    if !result.isEmpty {
                        PanelBox(title: "Initial settings") {
                            VStack(spacing: 8) { ForEach(result, id: \.uid) { RecCard(rec: $0) } }
                            PrimaryButton(title: "Go to Vent") { store.tab = .vent }
                        }
                    }
                }
                .padding(14)
            }
            .screen()
            .navigationTitle("Setup").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { InfoButton() } }
            .confirmationDialog("Start a new patient? The current patient, checklist and log are cleared.", isPresented: $confirmNew, titleVisibility: .visible) {
                Button("Start new patient", role: .destructive) { calculate() }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    var ardsInclusion: some View {
        let items = ["Acute onset", "PaO₂/FiO₂ ≤ 300 (corrected for altitude)", "Bilateral infiltrates consistent with pulmonary edema", "No clinical evidence of left atrial hypertension"]
        let n = inclusion.filter { $0 }.count
        return VStack(alignment: .leading, spacing: 6) {
            Text("ARDSNET INCLUSION").font(VL.mono(11, .bold)).foregroundStyle(VL.faint).padding(.top, 4)
            ForEach(0..<4, id: \.self) { i in ToggleRow(title: items[i], on: $inclusion[i]) }
            Text(n == 4 ? "All four met: the ARDSnet protocol applies as written." : "\(n) of 4 met. The ARDSnet card is still a reasonable lung-protective default, but it is being used outside its inclusion criteria.")
                .font(VL.ui(14)).foregroundStyle(n == 4 ? VL.green : VL.amber).fixedSize(horizontal: false, vertical: true)
            SourceLine(src: cite(.ards, "Inclusion criteria"), id: "")
        }
    }

    func calculate() {
        switch SetupEngine.run(input) {
        case .failure(let r): error = r; result = []
        case .success(let r):
            error = nil
            result = r.recs
            store.start(r, cond: input.cond)
            store.flash("Initial settings loaded")
        }
    }
}
