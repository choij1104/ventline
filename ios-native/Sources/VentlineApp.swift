import SwiftUI

@main
struct VentlineApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(VL.cyan)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        Group {
            if store.acceptedNotice {
                TabView(selection: $store.tab) {
                    VentView().tabItem { Label("Vent", systemImage: "waveform.path.ecg") }.tag(Store.Tab.vent)
                    SetupView().tabItem { Label("Setup", systemImage: "person.crop.rectangle") }.tag(Store.Tab.setup)
                    TroubleView().tabItem { Label("Trouble", systemImage: "exclamationmark.triangle") }.tag(Store.Tab.trouble)
                    ToolsView().tabItem { Label("Tools", systemImage: "gauge.with.dots.needle.33percent") }.tag(Store.Tab.tools)
                    CasesView().tabItem { Label("Practice", systemImage: "list.bullet.clipboard") }.tag(Store.Tab.cases)
                }
            } else {
                NoticeView()
            }
        }
        .overlay(alignment: .bottom) {
            if let t = store.toast {
                Text(t).font(VL.mono(13, .bold)).foregroundStyle(VL.bg)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(VL.green, in: Capsule())
                    .padding(.bottom, 70)
                    .transition(.opacity)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.toast)
        .onAppear(perform: applyLaunchRoute)
    }

    /// Screenshot automation: -route tab:<name>, -demo YES (used only by the CI simulator run).
    private func applyLaunchRoute() {
        let d = UserDefaults.standard
        if d.bool(forKey: "demo") && store.session == nil { store.loadDemo() }
        if let r = d.string(forKey: "route"), r.hasPrefix("tab:"), let t = Store.Tab(rawValue: String(r.dropFirst(4))) { store.tab = t }
    }
}
