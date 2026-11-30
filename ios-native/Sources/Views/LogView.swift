import SwiftUI
import Charts

/// Trends (Swift Charts) and the on-device event log for the current patient.
struct LogView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var confirmClear = false

    struct Pt: Identifiable { let id = UUID(); let t: Date; let v: Double }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let s = store.session {
                        let checks = s.log.filter { $0.kind == .check }
                        if checks.count < 2 {
                            PanelBox(title: "Trends") { Text("Trends appear after two checks.").font(VL.ui(15)).foregroundStyle(VL.dim) }
                        } else {
                            trend("SpO₂ %", checks.compactMap { e in e.meas?.spo2.map { Pt(t: e.t, v: $0) } }, band: 88...95, color: VL.cyan)
                            trend("EtCO₂ mmHg", checks.compactMap { e in e.meas?.etco2.map { Pt(t: e.t, v: $0) } }, band: 35...45, color: VL.green)
                            trend("Plateau cmH₂O", checks.compactMap { e in e.meas?.pplat.map { Pt(t: e.t, v: $0) } }, band: 0...30, color: VL.amber)
                            trend("FiO₂", checks.compactMap { e in e.settings.map { Pt(t: e.t, v: $0.fio2) } }, band: nil, color: VL.cyan)
                            trend("PEEP", checks.compactMap { e in e.settings.map { Pt(t: e.t, v: $0.peep) } }, band: nil, color: VL.cyan)
                            trend("Rate", checks.compactMap { e in e.settings.map { Pt(t: e.t, v: $0.rr) } }, band: nil, color: VL.green)
                        }
                        PanelBox(title: "Log", trailing: "\(s.log.count) entries") {
                            Text("On this device only. Not a medical record.").font(VL.ui(12)).foregroundStyle(VL.faint)
                            ForEach(Array(s.log.reversed().prefix(300))) { e in
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(e.kind.rawValue.uppercased()).font(VL.mono(10, .heavy)).foregroundStyle(color(e.kind))
                                        Spacer()
                                        Text(e.t.formatted(date: .omitted, time: .standard)).font(VL.mono(11)).foregroundStyle(VL.faint)
                                    }
                                    Text(describe(e)).font(VL.ui(14)).foregroundStyle(VL.text.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.vertical, 5)
                                Divider().overlay(VL.line)
                            }
                        }
                        ShareLink(item: exportText(s)) {
                            Text("SHARE LOG AS TEXT").font(VL.mono(14, .bold)).frame(maxWidth: .infinity, minHeight: 46)
                                .foregroundStyle(VL.cyan).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(VL.cyan.opacity(0.6), lineWidth: 1.5))
                        }
                        GhostButton(title: "New patient (clears)") { confirmClear = true }
                    }
                }
                .padding(14)
            }
            .screen()
            .navigationTitle("Trends & log").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .confirmationDialog("Clear this patient, the checklist and the log?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear", role: .destructive) { store.clear(); dismiss() }
                Button("Cancel", role: .cancel) {}
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder func trend(_ name: String, _ pts: [Pt], band: ClosedRange<Double>?, color: Color) -> some View {
        if pts.count >= 2 {
            PanelBox(title: name, trailing: pts.last.map { js(r2($0.v)) }) {
                Chart {
                    if let b = band {
                        RectangleMark(yStart: .value("lo", b.lowerBound), yEnd: .value("hi", b.upperBound))
                            .foregroundStyle(color.opacity(0.12))
                    }
                    ForEach(pts) { p in
                        LineMark(x: .value("Time", p.t), y: .value(name, p.v)).foregroundStyle(color).interpolationMethod(.monotone)
                        PointMark(x: .value("Time", p.t), y: .value(name, p.v)).foregroundStyle(color).symbolSize(20)
                    }
                }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisValueLabel(format: .dateTime.hour().minute()).foregroundStyle(VL.faint) } }
                .chartYAxis {
                    AxisMarks { _ in
                        AxisGridLine().foregroundStyle(VL.line)
                        AxisValueLabel().foregroundStyle(VL.faint)
                    }
                }
                .frame(height: 120)
            }
        }
    }

    func color(_ k: LogEntry.Kind) -> Color {
        switch k { case .applied: return VL.green; case .skipped: return VL.amber; case .check: return VL.cyan; default: return VL.dim }
    }

    func describe(_ e: LogEntry) -> String {
        guard e.kind == .check, let m = e.meas else { return e.text }
        let pairs: [(String, Double?)] = [("SpO₂", m.spo2), ("EtCO₂", m.etco2), ("peak", m.ppeak), ("plateau", m.pplat), ("SBP", m.sbp), ("HR", m.hr), ("pH", m.ph), ("PaCO₂", m.paco2), ("PaO₂", m.pao2), ("HCO₃⁻", m.hco3)]
        let r = pairs.compactMap { p in p.1.map { "\(p.0) \(js($0))" } }.joined(separator: ", ")
        return r + " → " + e.text
    }

    func exportText(_ s: Session) -> String {
        let df = ISO8601DateFormatter()
        var out = "VENTLINE log — \(s.patient.wLabel), \(s.patient.proto.short), \(K.device(s.patient.device).name)\nDevice only. Not a medical record.\n\n"
        for e in s.log { out += "\(df.string(from: e.t))  \(e.kind.rawValue)  \(describe(e))\n" }
        return out
    }
}
