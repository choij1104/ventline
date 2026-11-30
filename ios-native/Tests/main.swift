import Foundation

// Engine parity test. Compiled on the macOS CI runner together with Sources/Engine/*.swift:
//   swiftc -O Sources/Engine/*.swift Tests/main.swift -o enginetest && ./enginetest Tests/golden.json
// golden.json was produced by the web engine v0.3.3 (Tests/gen-golden.js) over 600 seeded cases.

struct GInput: Decodable {
    let proto: String, device: String, kg: Double, actualKg: Double?
    let set: GSet, table: String, cond: [String: Bool], m: GMeas, gap: GGap?
}
struct GSet: Decodable { let vt: Double, rr: Double, peep: Double, fio2: Double, ie: Double, ps: Double? }
struct GMeas: Decodable {
    let spo2: Double?, etco2: Double?, ppeak: Double?, pplat: Double?, sbp: Double?
    let ph: Double?, paco2: Double?, pao2: Double?, hco3: Double?
    let acute: Bool, stack: Bool
}
struct GGap: Decodable { let v: Double }
struct GRec: Decodable {
    let id: String, sev: String, title: String, body: String, src: String, local: Bool
    let change: [String: Double]?, guardNotes: [String], blocked: Bool
    enum CodingKeys: String, CodingKey { case id, sev, title, body, src, local, change, guardNotes = "guard", blocked }
}
struct GCase: Decodable { let input: GInput; let recs: [GRec]; let next: String?; let gapAfter: GGap? }

let path = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Tests/golden.json"
let cases = try JSONDecoder().decode([GCase].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
var fails = 0, recCount = 0

for (n, g) in cases.enumerated() {
    let i = g.input
    let c = Conditions(hypox: i.cond["hypox"] ?? false, obstr: i.cond["obstr"] ?? false, tbi: i.cond["tbi"] ?? false,
                       shock: i.cond["shock"] ?? false, chest: i.cond["chest"] ?? false, burn: i.cond["burn"] ?? false, metab: i.cond["metab"] ?? false)
    let pt = Patient(proto: VentProtocol(rawValue: i.proto)!, device: i.device, kg: i.kg, actualKg: i.actualKg, wLabel: "", male: true, heightIn: nil, envName: "")
    var st = EngineState(patient: pt, settings: Settings(vt: i.set.vt, rr: i.set.rr, peep: i.set.peep, fio2: i.set.fio2, ie: i.set.ie, ps: i.set.ps),
                         tableHi: i.table == "hi", cond: c, gap: i.gap.map { Gap(v: $0.v, t: Date()) }, lastVentMin: nil, nowMin: 0)
    let m = Measurements(spo2: i.m.spo2, etco2: i.m.etco2, ppeak: i.m.ppeak, pplat: i.m.pplat, sbp: i.m.sbp, hr: nil,
                         ph: i.m.ph, paco2: i.m.paco2, pao2: i.m.pao2, hco3: i.m.hco3, acute: i.m.acute, stack: i.m.stack)
    let res = Engine.evaluate(m, &st)
    var errs: [String] = []
    if res.recs.count != g.recs.count { errs.append("count \(res.recs.count) vs \(g.recs.count): \(res.recs.map { $0.id }) vs \(g.recs.map { $0.id })") }
    for (a, b) in zip(res.recs, g.recs) {
        recCount += 1
        if a.id != b.id { errs.append("id \(a.id) vs \(b.id)"); continue }
        if a.sev.rawValue != b.sev { errs.append("\(a.id) sev \(a.sev) vs \(b.sev)") }
        if a.title != b.title { errs.append("\(a.id) title\n   swift: \(a.title)\n   web:   \(b.title)") }
        if a.body != b.body { errs.append("\(a.id) body\n   swift: \(a.body)\n   web:   \(b.body)") }
        if a.src != b.src { errs.append("\(a.id) src\n   swift: \(a.src)\n   web:   \(b.src)") }
        if a.local != b.local { errs.append("\(a.id) local \(a.local) vs \(b.local)") }
        if a.blocked != b.blocked { errs.append("\(a.id) blocked") }
        if a.guardNotes != b.guardNotes { errs.append("\(a.id) guard\n   swift: \(a.guardNotes)\n   web:   \(b.guardNotes)") }
        let ac = Dictionary(uniqueKeysWithValues: (a.change?.items ?? []).map { ($0.0.rawValue, $0.1) })
        let bc = b.change ?? [:]
        if ac.count != bc.count || ac.contains(where: { abs((bc[$0.key] ?? .nan) - $0.value) > 1e-9 }) { errs.append("\(a.id) change \(ac) vs \(bc)") }
    }
    if res.next?.id != g.next { errs.append("next \(res.next?.id ?? "nil") vs \(g.next ?? "nil")") }
    if st.gap?.v != g.gapAfter?.v { errs.append("gap \(String(describing: st.gap?.v)) vs \(String(describing: g.gapAfter?.v))") }
    if !errs.isEmpty {
        fails += 1
        if fails <= 25 { print("CASE \(n) [\(i.proto) \(i.device)]"); errs.forEach { print("  " + $0) } }
    }
}
print("Engine parity: \(cases.count - fails)/\(cases.count) cases match, \(recCount) recommendations compared.")
exit(fails == 0 ? 0 : 1)
