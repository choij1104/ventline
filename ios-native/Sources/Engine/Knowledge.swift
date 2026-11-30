import Foundation

// VENTLINE knowledge base, ported 1:1 from the web engine v0.3.3 (index.html, section 1).
// Every number here is stated in JTS CPG 92 (09 Apr 2025) or the ARDSnet protocol card (07/2008),
// except entries marked LOCAL.

enum Source: String {
    case cpg = "CPG"
    case ards = "ARDS"

    var label: String {
        switch self {
        case .cpg: return "JTS CPG 92 (09 Apr 2025)"
        case .ards: return "ARDSnet card 07/2008"
        }
    }
}

func cite(_ s: Source, _ section: String) -> String { "[\(s.label) · \(section)]" }

enum VentProtocol: String, Codable, CaseIterable, Identifiable {
    case cpg92, ards
    var id: String { rawValue }
    var title: String {
        switch self {
        case .cpg92: return "JTS CPG 92 — Mechanical Ventilation Basics"
        case .ards: return "ARDSnet lung-protective protocol (ARDS)"
        }
    }
    var short: String { self == .ards ? "ARDSnet" : "CPG 92" }
}

struct ProtocolLimits {
    let rr: ClosedRange<Double>
    let vtKg: ClosedRange<Double>
    let peep: ClosedRange<Double>
    let fio2: ClosedRange<Double>
    let ps: ClosedRange<Double>
    let src: Source
    let sec: String
}

struct Device: Identifiable {
    let id: String
    let name: String
    let menuName: String
    let rr: ClosedRange<Double>
    let peep: ClosedRange<Double>
    let fio2: ClosedRange<Double>
    var minKg: Double? = nil
    var psMaxTotal: Double? = nil
    let note: String
    let sec: String
    var local: Bool = false
}

enum K {
    static let tblLo: [(Double, Double)] = [(0.3,5),(0.4,5),(0.4,8),(0.5,8),(0.5,10),(0.6,10),(0.7,10),(0.7,12),(0.7,14),(0.8,14),(0.9,14),(0.9,16),(0.9,18),(1.0,18),(1.0,20),(1.0,22),(1.0,24)]
    static let tblHi: [(Double, Double)] = [(0.3,5),(0.3,8),(0.3,10),(0.3,12),(0.3,14),(0.4,14),(0.4,16),(0.5,16),(0.5,18),(0.5,20),(0.6,20),(0.7,20),(0.8,20),(0.8,22),(0.9,22),(1.0,22),(1.0,24)]

    /// CPG 92 Appendix C / Initial settings
    static func ibwCpg(_ male: Bool, _ inch: Double) -> Double { (male ? 50 : 45) + 2.2 * (inch - 60) }
    /// ARDSnet Part I §1
    static func pbwArds(_ male: Bool, _ inch: Double) -> Double { (male ? 50 : 45.5) + 2.3 * (inch - 60) }

    static func proto(_ p: VentProtocol) -> ProtocolLimits {
        switch p {
        case .cpg92: return ProtocolLimits(rr: 10...30, vtKg: 4...8, peep: 5...20, fio2: 0.21...1.0, ps: 5...20, src: .cpg, sec: "Initial settings ranges")
        case .ards: return ProtocolLimits(rr: 6...35, vtKg: 4...8, peep: 5...24, fio2: 0.3...1.0, ps: 0...20, src: .ards, sec: "Part I; PEEP/FiO₂ table")
        }
    }

    // Device profiles (CPG 92 Appendices D–H). Only limits stated in the source are encoded.
    static let devices: [Device] = [
        Device(id: "generic", name: "Generic transport vent", menuName: "Generic transport vent (CPG 92 ranges)", rr: 10...30, peep: 5...20, fio2: 0.21...1.0,
               note: "CPG 92 ranges: rate 10–30, VT 4–8 mL/kg IBW, PEEP 5–20, FiO₂ 0.21–1.0, PS 5–20.", sec: "Initial settings"),
        Device(id: "impact754", name: "Impact 754", menuName: "Impact 754", rr: 10...30, peep: 5...20, fio2: 0.21...1.0,
               note: "Pre-mission check: rate 14, I:E 1:2, VT 6 mL/kg IBW, FiO₂ 100 %, high alarm 35, low alarm 15. Calibrate at each power-on. Some GCCs restrict use in CENTCOM.", sec: "Appendix D"),
        Device(id: "zoll731", name: "Zoll EMV+ 731", menuName: "Zoll EMV+ (731)", rr: 10...30, peep: 5...20, fio2: 0.21...1.0,
               note: "New patient: AC 14 (10–30), VT 6 mL/kg IBW, I:E 1:2, PEEP 5 (5–20). Factory adult default is I:E 1:3, FiO₂ 21 % — reset on start. Breath stacking: disconnect, then I:E 1:2 → 1:4. Bilevel only on Zoll.", sec: "Appendix E"),
        Device(id: "hamilton", name: "Hamilton-T1", menuName: "Hamilton-T1", rr: 10...30, peep: 5...20, fio2: 0.21...1.0, psMaxTotal: 30,
               note: "DoD version has no noninvasive mode. Run tightness and flow-sensor tests first. Enter sex and height, select ASV. PS is PEEP-compensated; PS + PEEP not above 30.", sec: "Appendix F"),
        Device(id: "save2", name: "SAVe II", menuName: "SAVe II", rr: 10...30, peep: 0...20, fio2: 0.21...1.0, minKg: 45,
               note: "BVM replacement for adults over 45 kg. Defaults to PEEP 0 — set PEEP per protocol. Short-term use only; move to 731, 754 or Hamilton-T1 as soon as feasible.", sec: "Appendix G"),
        Device(id: "sparrow", name: "Ventway Sparrow", menuName: "Ventway Sparrow", rr: 10...30, peep: 5...20, fio2: 0.30...0.95, minKg: 5,
               note: "Rate 14 (10–30), VT 6 mL/kg IBW, I:E 1:2, PEEP 5 (5–20). High-pressure O₂ mixer delivers 30–95 % FiO₂. Breath stacking: I:E 1:2 → 1:4.", sec: "Appendix H"),
        Device(id: "icu", name: "ICU ventilator", menuName: "ICU ventilator (no device limit encoded)", rr: 6...35, peep: 0...24, fio2: 0.21...1.0,
               note: "No device-specific limit encoded. Protocol limits still apply.", sec: "—", local: true),
    ]

    static func device(_ id: String) -> Device { devices.first { $0.id == id } ?? devices[0] }
}

// MARK: - JavaScript-compatible number formatting
// The engine text must read exactly as the validated web engine does, so these helpers
// reproduce JS Math.round, String(number) and Number.toFixed for the value ranges used here.

@inline(__always) func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }
@inline(__always) func r1(_ x: Double) -> Double { jsRound(x * 10) / 10 }
@inline(__always) func r2(_ x: Double) -> Double { jsRound(x * 100) / 100 }
@inline(__always) func clampD(_ x: Double, _ a: Double, _ b: Double) -> Double { max(a, min(b, x)) }

/// String(number) in JavaScript: integers print without a decimal point.
func js(_ x: Double) -> String {
    if x.isNaN { return "NaN" }
    if x == x.rounded(), abs(x) < 1e15 { return String(Int64(x)) }
    return "\(x)"
}

func fixed(_ x: Double, _ digits: Int) -> String { String(format: "%.\(digits)f", x) }
