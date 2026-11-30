import SwiftUI

let privacyURL = URL(string: "https://choij1104.github.io/ventline/privacy.html")!

struct InfoButton: View {
    @State private var show = false
    var body: some View {
        Button { show = true } label: { Image(systemName: "info.circle") }
            .accessibilityLabel("About, sources and intended use")
            .sheet(isPresented: $show) { InfoView() }
    }
}

struct InfoView: View {
    @Environment(\.dismiss) var dismiss
    var version: String { (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    PanelBox(title: "VENTLINE \(version)") {
                        Text("Field mechanical ventilation. Offline, deterministic decision support for clinicians who run transport ventilators in the field, in flight and in prolonged field care. Same inputs give the same output. Every step names its source.")
                            .font(VL.ui(15)).foregroundStyle(VL.text.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                    }
                    PanelBox(title: "Intended use") {
                        Text("Reference and decision-support aid for trained clinicians. It does not replace clinical judgment, local medical direction, or the current published guideline. Check with a physician or your medical direction before making treatment decisions. VENTLINE is not a medical device and has not been reviewed or cleared by the FDA.")
                            .font(VL.ui(15)).foregroundStyle(VL.text.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                    }
                    PanelBox(title: "How the engine works") {
                        Text("Patient state → rules → guardrails → one next step → log. Rules live in modules (CPG 92, ARDSnet, safety). Guardrails clip any proposed change to the tighter of the protocol limit and the ventilator's range, and say so when they do.")
                            .font(VL.ui(15)).foregroundStyle(VL.text.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                    }
                    PanelBox(title: "Sources") {
                        Bullets(items: [
                            "[CPG92] Joint Trauma System. Mechanical Ventilation Basics. CPG ID 92. 09 Apr 2025 (supersedes 27 Dec 2021).",
                            "[ARDSnet] NIH NHLBI ARDS Clinical Network. Mechanical Ventilation Protocol Summary (protocol card, rev. 07/2008).",
                            "Practice cases: VENTLINE OPS handbook (Auravyx Systems). Each answer step names the handbook card it comes from; each card cites its Joint Trauma System source."])
                    }
                    PanelBox(title: "Where the sources disagree") {
                        Text("Body weight: CPG 92 uses 2.2 kg per inch over 60 in (female base 45 kg); ARDSnet uses 2.3 kg per inch (female base 45.5 kg). VENTLINE uses the formula of the selected protocol and shows both. Rate: CPG 92 device range is 10–30/min; ARDSnet allows up to 35. PEEP: CPG 92 range 5–20; the ARDSnet tables reach 24. When a protocol step exceeds the ventilator range, the guardrail stops at the range and flags it.")
                            .font(VL.ui(15)).foregroundStyle(VL.text.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                    }
                    PanelBox(title: "Tags") {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Tag(text: "LOCAL")
                            Text("Standard physiology or an editable default, not guideline content.").font(VL.ui(15)).foregroundStyle(VL.text.opacity(0.88))
                        }
                    }
                    PanelBox(title: "Not in this version") {
                        Text("Pediatric settings, sedation and paralytic dosing (CPG 92 refers to the JTS PFC Analgesia and Sedation CPG), prone positioning, ECMO, pressure-support step-down schedule. Each waits for its primary source.")
                            .font(VL.ui(15)).foregroundStyle(VL.text.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                    }
                    PanelBox(title: "Privacy") {
                        Text("No account, no network, no analytics. Patient entries and the log stay on this device.").font(VL.ui(15)).foregroundStyle(VL.text.opacity(0.88))
                        Link("Privacy policy", destination: privacyURL).font(VL.ui(15, .semibold)).foregroundStyle(VL.cyan).frame(minHeight: 44)
                    }
                    Text("© 2026 HAKOYA LLC · Auravyx Systems").font(VL.mono(12)).foregroundStyle(VL.faint).padding(.top, 4)
                }
                .padding(14)
            }
            .screen()
            .navigationTitle("About").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }
}

/// First-launch notice (App Review Guideline 1.4.1: remind users to check with a physician).
struct NoticeView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Wordmark().padding(.top, 30)
                Text("Field Mechanical Ventilation").font(VL.mono(15, .bold)).foregroundStyle(VL.cyan)
                Text("Before you start").font(VL.ui(24, .bold)).foregroundStyle(VL.text)
                Bullets(items: [
                    "VENTLINE is a reference and decision-support aid for clinicians trained to run mechanical ventilators.",
                    "It follows JTS CPG 92 and the ARDSnet protocol card. Every step shows its source.",
                    "It does not replace clinical judgment, local medical direction or the current published guideline. Check with a physician or your medical direction before making treatment decisions.",
                    "It is not a medical device and has not been reviewed or cleared by the FDA.",
                    "Works fully offline. Nothing you enter leaves this device."])
                PrimaryButton(title: "I understand", color: VL.amber) { store.acceptedNotice = true }
                    .padding(.top, 8)
            }
            .padding(22)
        }
        .screen()
    }
}

struct Wordmark: View {
    var body: some View {
        HStack(spacing: 10) {
            WaveGlyph().stroke(VL.green, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)).frame(width: 54, height: 30)
            Text("VENTLINE").font(VL.mono(30, .heavy)).tracking(3).foregroundStyle(VL.text)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("VENTLINE")
    }
}

/// Square pressure waveform: the shape a volume-control breath draws on a ventilator screen.
struct WaveGlyph: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: 0, y: h * 0.85))
        p.addLine(to: CGPoint(x: w * 0.18, y: h * 0.85))
        p.addLine(to: CGPoint(x: w * 0.24, y: h * 0.12))
        p.addLine(to: CGPoint(x: w * 0.44, y: h * 0.30))
        p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.85))
        p.addLine(to: CGPoint(x: w * 0.68, y: h * 0.85))
        p.addLine(to: CGPoint(x: w * 0.74, y: h * 0.12))
        p.addLine(to: CGPoint(x: w * 0.94, y: h * 0.30))
        p.addLine(to: CGPoint(x: w, y: h * 0.85))
        return p
    }
}
