import SwiftUI

// Flight-deck look: dark instrument panel, amber caution, red warning, cyan advisory, green normal.

enum VL {
    static let bg = Color(red: 0.035, green: 0.047, blue: 0.043)
    static let panel = Color(red: 0.075, green: 0.094, blue: 0.086)
    static let panel2 = Color(red: 0.11, green: 0.133, blue: 0.122)
    static let line = Color.white.opacity(0.10)
    static let text = Color(red: 0.90, green: 0.93, blue: 0.91)
    static let dim = Color(red: 0.58, green: 0.64, blue: 0.61)
    static let faint = Color(red: 0.36, green: 0.41, blue: 0.39)
    static let amber = Color(red: 1.0, green: 0.69, blue: 0.13)
    static let red = Color(red: 1.0, green: 0.33, blue: 0.30)
    static let cyan = Color(red: 0.28, green: 0.82, blue: 0.90)
    static let green = Color(red: 0.38, green: 0.89, blue: 0.52)
    static let magenta = Color(red: 0.86, green: 0.47, blue: 0.95)

    static func color(_ s: Sev) -> Color {
        switch s { case .crit: return red; case .warn: return amber; case .info: return cyan; case .ok: return green }
    }
    static func word(_ s: Sev) -> String {
        switch s { case .crit: return "WARNING"; case .warn: return "CAUTION"; case .info: return "ADVISORY"; case .ok: return "NORMAL" }
    }

    static func mono(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font { .system(size: size, weight: w, design: .monospaced) }
    static func ui(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: size, weight: w) }
}

struct PanelBox<Content: View>: View {
    var title: String? = nil
    var trailing: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let t = title {
                HStack {
                    Text(t.uppercased()).font(VL.mono(12, .bold)).tracking(1.6).foregroundStyle(VL.dim)
                    Spacer()
                    if let tr = trailing { Text(tr).font(VL.mono(12)).foregroundStyle(VL.faint) }
                }
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(VL.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(VL.line))
    }
}

struct Tag: View {
    let text: String
    var color: Color = VL.magenta
    var body: some View {
        Text(text).font(VL.mono(10, .bold)).tracking(0.8)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .foregroundStyle(color)
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(color.opacity(0.7)))
    }
}

struct SourceLine: View {
    let src: String
    let id: String
    var body: some View {
        if !src.isEmpty || !id.isEmpty {
            Text([src, id].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(VL.mono(11, .regular)).foregroundStyle(VL.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A finding or tool result, colored by severity, with its source.
struct RecCard: View {
    let rec: Rec
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle().fill(VL.color(rec.sev)).frame(width: 4)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(rec.title).font(VL.ui(16, .semibold)).foregroundStyle(VL.text).fixedSize(horizontal: false, vertical: true)
                    if rec.local { Tag(text: "LOCAL") }
                }
                if !rec.body.isEmpty { Text(rec.body).font(VL.ui(15)).foregroundStyle(VL.text.opacity(0.85)).fixedSize(horizontal: false, vertical: true) }
                if !rec.bullets.isEmpty { Bullets(items: rec.bullets) }
                if !rec.guardNotes.isEmpty {
                    Text("Guardrail: " + rec.guardNotes.joined(separator: " ")).font(VL.ui(13, .medium)).foregroundStyle(VL.amber).fixedSize(horizontal: false, vertical: true)
                }
                SourceLine(src: rec.src, id: rec.id)
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(VL.panel2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(VL.word(rec.sev)). \(rec.title). \(rec.body)")
    }
}

struct Bullets: View {
    let items: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, t in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("▪").font(VL.ui(11)).foregroundStyle(VL.dim)
                    Text(t).font(VL.ui(15)).foregroundStyle(VL.text.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Numeric entry that keeps an optional Double in sync with editable text.
struct NumField: View {
    let label: String
    @Binding var value: Double?
    var unit: String = ""
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(VL.mono(11, .medium)).foregroundStyle(VL.dim).lineLimit(1).minimumScaleFactor(0.8)
            HStack(spacing: 4) {
                TextField("—", text: $text)
                    .keyboardType(.decimalPad)
                    .font(VL.mono(20, .semibold))
                    .foregroundStyle(VL.text)
                    .focused($focused)
                    .onChange(of: text) { _, t in
                        let v = Double(t.replacingOccurrences(of: ",", with: "."))
                        if v != value { value = v }
                    }
                if !unit.isEmpty { Text(unit).font(VL.mono(11)).foregroundStyle(VL.faint) }
            }
            .padding(.horizontal, 10).frame(minHeight: 46)
            .background(VL.bg, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? VL.cyan : VL.line))
        }
        .onAppear { text = value.map(js) ?? "" }
        .onChange(of: value) { _, v in
            let parsed = Double(text.replacingOccurrences(of: ",", with: "."))
            if parsed != v { text = v.map(js) ?? "" }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
    }
}

struct PrimaryButton: View {
    let title: String
    var color: Color = VL.cyan
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title.uppercased()).font(VL.mono(15, .bold)).tracking(1.2)
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(VL.bg)
                .background(color, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}

struct GhostButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title.uppercased()).font(VL.mono(14, .bold)).tracking(1.0)
                .frame(maxWidth: .infinity, minHeight: 46)
                .foregroundStyle(VL.dim)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(VL.line, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

struct ToggleRow: View {
    let title: String
    @Binding var on: Bool
    var body: some View {
        Toggle(isOn: $on) { Text(title).font(VL.ui(15)).foregroundStyle(VL.text) }
            .tint(VL.cyan).frame(minHeight: 40)
    }
}

struct StaticNote: View {
    let text: String
    var src: String = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(VL.ui(15)).foregroundStyle(VL.text.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            if !src.isEmpty { SourceLine(src: src, id: "") }
        }
    }
}

extension View {
    func screen() -> some View {
        self.scrollContentBackground(.hidden).background(VL.bg.ignoresSafeArea())
    }
}
