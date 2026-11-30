import Foundation

// Initial settings, ported from the web engine v0.3.3 (index.html, section 5).
// The preclinical swine setting of the research build is not part of the App Store app.

enum Setting: String, Codable, CaseIterable, Identifiable {
    case transport, icu, edu
    var id: String { rawValue }
    var title: String {
        switch self {
        case .transport: return "Transport / PFC (adult)"
        case .icu: return "ED / receiving facility (adult)"
        case .edu: return "Education / simulation"
        }
    }
}

struct SetupInput {
    var setting: Setting = .transport
    var male = true
    var heightIn: Double?
    var proto: VentProtocol = .cpg92
    var device = "generic"
    var cond = Conditions()
}

struct SetupResult {
    var patient: Patient
    var settings: Settings
    var recs: [Rec]
}

enum SetupEngine {
    static func run(_ i: SetupInput) -> Result<SetupResult, Rec> {
        guard let inch = i.heightIn, inch >= 48, inch <= 90 else {
            return .failure(Rec(id: "SETUP", sev: .crit, title: "Enter height (48–90 in)", body: "Needed for body weight."))
        }
        var recs: [Rec] = []
        let ibw = K.ibwCpg(i.male, inch), pbw = K.pbwArds(i.male, inch)
        let kg = i.proto == .ards ? pbw : ibw
        let wLabel = "\(i.proto == .ards ? "PBW" : "IBW") \(js(r1(kg))) kg"
        recs.append(Rec(id: "SETUP-WT", sev: .info, title: "Body weight \(js(r1(kg))) kg (\(i.proto == .ards ? "ARDSnet PBW" : "CPG 92 IBW"))",
                        body: "CPG 92: \(i.male ? "50" : "45") + 2.2 × (\(js(inch)) − 60) = \(js(r1(ibw))) kg. ARDSnet: \(i.male ? "50" : "45.5") + 2.3 × (\(js(inch)) − 60) = \(js(r1(pbw))) kg. The two sources differ by \(js(r1(abs(pbw - ibw)))) kg here; the selected protocol's formula is used.",
                        src: cite(.cpg, "IBW") + " " + cite(.ards, "Part I §1")))
        let d = K.device(i.device)
        var set: Settings
        if i.proto == .ards {
            set = Settings(vt: jsRound(8 * kg), rr: clampD(14, d.rr.lowerBound, d.rr.upperBound), peep: 5, fio2: 1.0, ie: 2, ps: nil, mode: "AC")
            recs.append(Rec(id: "SETUP-ARDS", sev: .info, title: "Initial VT 8 mL/kg = \(js(set.vt)) mL, then down 1 mL/kg at ≤ 2 h intervals to 6 mL/kg (\(js(jsRound(6 * kg))) mL)",
                            body: "Any mode. Rate to approximate baseline minute ventilation, not above 35. PEEP/FiO₂ from the table to PaO₂ 55–80 or SpO₂ 88–95 %. Check plateau within 4 h and after each change.",
                            src: cite(.ards, "Part I §2–6")))
        } else {
            let peep: Double = i.cond.hypox && !i.cond.shock ? 10 : 5
            set = Settings(vt: jsRound(6 * kg), rr: 14, peep: clampD(peep, d.peep.lowerBound, d.peep.upperBound), fio2: min(1.0, d.fio2.upperBound),
                           ie: i.cond.obstr ? 3 : 2, ps: nil, mode: i.device == "hamilton" ? "ASV" : "AC")
            var body = "Rate near the patient's pre-sedation rate (range 10–30). MV target 4–8 L/min. Start FiO₂ 100 % and titrate toward 40 % by SpO₂ and ABG. Measure peak about 5 min after start; set high alarm at peak + 10, low at peak − 5."
            if i.cond.hypox { body += i.cond.shock ? " Hypoxic but hypotensive: PEEP 10 is a consideration only with extreme caution; started at 5." : " Hypoxic: PEEP 10 considered; caution if BP falls." }
            if i.cond.obstr { body += " Obstructive: I:E 1:3 to 1:5." }
            recs.append(Rec(id: "SETUP-CPG", sev: .info, title: "AC, VT 6 mL/kg = \(js(set.vt)) mL, rate 14, PEEP \(js(set.peep)), FiO₂ \(fixed(set.fio2, 2)), I:E 1:\(js(set.ie))",
                            body: body, src: cite(.cpg, "Initial settings")))
        }
        if i.cond.shock {
            recs.append(Rec(id: "SETUP-SHOCK", sev: .warn, title: "Resuscitation before intubation", body: "Intubation and positive pressure before adequate resuscitation can cause circulatory collapse. Treat hemorrhage first.", src: cite(.cpg, "Hemorrhagic shock")))
        }
        if i.cond.chest {
            recs.append(Rec(id: "SETUP-CHEST", sev: .warn, title: "Rule out tension pneumothorax and hemothorax before positive pressure", body: "Positive pressure can convert a simple pneumothorax to tension. Decompress if suspected.", src: cite(.cpg, "Chest trauma")))
        }
        recs.append(Rec(id: "SETUP-SED", sev: .info, title: "Sedate before ventilating",
                        body: "Sedation (and paralysis as needed) comes before mechanical ventilation. Ketamine is first-line prehospital. Never paralyze a patient who has not received sedation. Dosing: JTS PFC Analgesia and Sedation CPG.",
                        src: cite(.cpg, "Sedation")))
        let pt = Patient(proto: i.proto, device: i.device, kg: r1(kg), actualKg: nil, wLabel: wLabel, male: i.male, heightIn: inch, envName: i.setting.title)
        return .success(SetupResult(patient: pt, settings: set, recs: recs))
    }
}

extension Rec: Error {}

// MARK: - Tools (section 6/7 of the web engine)

struct MechRow: Identifiable { let id = UUID(); let name: String; let value: String; let note: String }

enum Tools {
    static func mechanics(_ s: Settings, _ m: Measurements) -> [MechRow] {
        var rows: [MechRow] = []
        rows.append(MechRow(name: "Minute ventilation", value: "\(js(r1(s.vt * s.rr / 1000))) L/min", note: "CPG 92 range 4–8 L/min"))
        let cyc = 60 / s.rr, ti = cyc / (1 + s.ie), te = cyc - ti
        rows.append(MechRow(name: "Inspiratory / expiratory time", value: "\(js(r2(ti))) s / \(js(r2(te))) s", note: "CPG 92: average adult Ti 0.7–1 s"))
        if let pl = m.pplat {
            rows.append(MechRow(name: "Driving pressure (Pplat − PEEP)", value: "\(js(r1(pl - s.peep))) cmH₂O", note: "value only"))
            if pl > s.peep { rows.append(MechRow(name: "Static compliance", value: "\(js(r1(s.vt / (pl - s.peep)))) mL/cmH₂O", note: "VT ÷ (Pplat − PEEP)")) }
        }
        if let pk = m.ppeak, let pl = m.pplat { rows.append(MechRow(name: "Peak − plateau", value: "\(js(r1(pk - pl))) cmH₂O", note: "rises with airway resistance")) }
        if let sp = m.spo2, sp <= 97 { rows.append(MechRow(name: "S/F ratio", value: js(jsRound(sp / s.fio2)), note: "SpO₂ ÷ FiO₂ (valid when SpO₂ ≤ 97)")) }
        if let po = m.pao2 { rows.append(MechRow(name: "P/F ratio", value: js(jsRound(po / s.fio2)), note: "ARDSnet inclusion ≤ 300")) }
        if let a = m.paco2, let e = m.etco2 { rows.append(MechRow(name: "PaCO₂ − EtCO₂", value: "\(js(r1(a - e))) mmHg", note: "widens with dead space or low perfusion")) }
        if let pk = m.ppeak { rows.append(MechRow(name: "Alarm limits", value: "high \(js(pk + 10)) / low \(js(max(0, pk - 5)))", note: "CPG 92: peak + 10 / peak − 5")) }
        return rows
    }

    /// O2 cylinder duration. CPG 92: MV × FiO2 = L/min of O2; D cylinder ≈ 425 L at 2200 psi; plan 1.5–2×.
    static func oxygen(_ s: Settings, capacity: Double, fullPsi: Double, gaugePsi: Double, factor: Double, custom: Bool) -> Rec {
        let ve = s.vt * s.rr / 1000, lpm = ve * s.fio2
        let liters = capacity * gaugePsi / fullPsi
        let minRaw = liters / lpm, minPlan = liters / (lpm * factor)
        return Rec(id: "O2-DUR", sev: minPlan < 60 ? .warn : .info,
                   title: "About \(js(minPlan.rounded(.down))) min usable (\(js(minRaw.rounded(.down))) min on paper)",
                   body: "VE \(js(r1(ve))) L/min × FiO₂ \(fixed(s.fio2, 2)) = \(js(r1(lpm))) L/min O₂. Cylinder ≈ \(js(jsRound(liters))) L at \(js(gaugePsi)) psi. Planning factor \(js(factor))× → \(js(r1(lpm * factor))) L/min. Ventilator drive gas, if any, is not included.",
                   src: cite(.cpg, "O₂ requirement"), local: custom)
    }

    static func alarm(high: Bool, peak: Double?, plateau: Double?) -> [Rec] {
        var h: [Rec] = []
        if !high {
            h.append(Rec(id: "TR-LO", sev: .crit, title: "Low-pressure alarm", body: "", src: cite(.cpg, "Low-pressure alarms"), bullets: [
                "Extubation — secure the airway.",
                "Esophageal intubation — evaluate with DL/VL; abdominal breath sounds or gastric distention: remove, re-secure, place a gastric tube.",
                "Cuff — inflate to 25–35 cmH₂O; if it will not hold, exchange over a bougie.",
                "Disconnect or leak — check every connection, feel along the circuit for escaping air."]))
            return h
        }
        h.append(Rec(id: "TR-HI", sev: .crit, title: "High-pressure alarm", body: "", src: cite(.cpg, "High-pressure alarms"), bullets: [
            "Mainstem — pull back over a bougie, confirm bilateral ventilation.",
            "Tube obstruction — FiO₂ 1.0, suction.",
            "Circuit — kinks and connections.",
            "Pneumothorax / hemothorax — rule out and treat.",
            "Stacked breaths — disconnect, allow full exhalation, fix the cause (trigger, rate, short exhalation).",
            "Pulmonary edema — lengthen inspiratory time (1:3 → 1:2 → 1:1).",
            "Airway swelling — add or raise pressure support.",
            "High VT — lower 1 mL/kg (minimum 4).",
            "Patient waking — analgesia and sedation.",
            "Chest tube — disconnect and troubleshoot. Supine — raise the head of the bed.",
            "Alarm limits — reset only after the patient is optimized."]))
        if let pk = peak, let pl = plateau {
            if pl > pk {
                h.insert(Rec(id: "TR-CHK", sev: .crit, title: "Plateau cannot exceed peak", body: "Re-measure during a 0.5 s inspiratory pause."), at: 0)
            } else {
                let d = pk - pl
                if pl > 30 { h.insert(Rec(id: "TR-PL", sev: .crit, title: "Plateau \(js(pl)) — the lung or chest wall is stiff", body: "Think pneumothorax, mainstem, worsening lung injury, circumferential burn, abdominal pressure, auto-PEEP. Then the plateau rule: VT down 1 mL/kg.", src: cite(.ards, "Plateau goal"), local: true), at: 0) }
                if d >= 15 { h.insert(Rec(id: "TR-RES", sev: .warn, title: "Peak − plateau \(js(d)) — resistance problem", body: "Tube kink, secretions, biting, bronchospasm, circuit. Suction and check the tube first.", src: "peak–plateau split", local: true), at: 0) }
                if pl <= 30 && d < 15 { h.insert(Rec(id: "TR-OK", sev: .ok, title: "Peak \(js(pk)), plateau \(js(pl))", body: "Pressures acceptable. Look at patient and circuit."), at: 0) }
            }
        }
        return h
    }

    static func etco2(_ e: Double, rate rr: Double) -> Rec {
        if e > 45 {
            return Rec(id: "TR-EC-HI", sev: .warn, title: "EtCO₂ \(js(e)): new rate ≈ \(js(jsRound(e * rr / 40)))",
                       body: "EtCO₂ × rate ÷ 40 = \(js(e)) × \(js(rr)) ÷ 40. Check VE is not too low; look for pain, shivering, fever, infection. Device range is 10–30.", src: cite(.cpg, "Hypercapnia"))
        }
        if e < 35 {
            return Rec(id: "TR-EC-LO", sev: .warn, title: "EtCO₂ \(js(e)): find the cause", body: "", src: cite(.cpg, "Hypocapnia"), bullets: [
                "VE too high.", "Dyssynchrony — sedate, then paralyze if needed.", "Low perfusion — after a rapid drop, check the pulse and resuscitate.",
                "Mucus plug — suction; with a high-pressure alarm, take off the vent and allow full exhalation.",
                "Metabolic acidosis — do not normalize without ABG and expert consultation."])
        }
        return Rec(id: "TR-EC-OK", sev: .ok, title: "EtCO₂ \(js(e)) in 35–45", body: "", src: cite(.cpg, "PI monitoring"))
    }

    static func abg(ph: Double, paco2 pco2: Double, hco3: Double?, pao2 po2: Double?, fio2: Double?) -> [Rec] {
        let prim: String
        if ph < 7.35 {
            prim = pco2 > 45 ? "Respiratory acidosis (pH low, PaCO₂ high)" : (hco3 != nil && hco3! < 22 ? "Metabolic acidosis (pH low, HCO₃⁻ low)" : "Acidemia without high PaCO₂ — check HCO₃⁻")
        } else if ph > 7.45 {
            prim = pco2 < 35 ? "Respiratory alkalosis (pH high, PaCO₂ low)" : (hco3 != nil && hco3! > 26 ? "Metabolic alkalosis (pH high, HCO₃⁻ high)" : "Alkalemia without low PaCO₂ — check HCO₃⁻")
        } else {
            prim = "pH 7.35–7.45" + ((pco2 > 45 || pco2 < 35) ? " with abnormal PaCO₂ — compensated or mixed" : "")
        }
        var h = [Rec(id: "ABG-PAT", sev: .info, title: prim, body: "", src: "acid–base pattern", local: true)]
        if let po = po2, let f = fio2, f > 0 {
            h.append(Rec(id: "ABG-PF", sev: .info, title: "P/F \(js(jsRound(po / f)))", body: po / f <= 300 ? "Meets the ARDSnet inclusion threshold (≤ 300)." : "", src: cite(.ards, "Inclusion")))
        }
        if let b = hco3, b < 22, ph < 7.35 {
            h.append(Rec(id: "ABG-MET", sev: .warn, title: "Metabolic component", body: "Do not normalize breathing without ABG and expert consultation.", src: cite(.cpg, "Metabolic acidosis")))
        }
        return h
    }

    struct WeanScreen { var prevOK = true, effortOK = true, sbpOK = true, nmb = false }

    static func weanScreen(fio2 f: Double, peep p: Double, _ w: WeanScreen) -> Rec {
        var fail: [String] = []
        if !((f <= 0.40 && p <= 8) || (f < 0.50 && p < 5)) { fail.append("FiO₂ ≤ 0.40 and PEEP ≤ 8, or FiO₂ < 0.50 and PEEP < 5") }
        if !w.prevOK { fail.append("PEEP and FiO₂ ≤ previous day") }
        if !w.effortOK { fail.append("Acceptable spontaneous effort") }
        if !w.sbpOK { fail.append("SBP ≥ 90 without vasopressors") }
        if w.nmb { fail.append("No neuromuscular blockade") }
        if !fail.isEmpty {
            return Rec(id: "WEAN-A", sev: .warn, title: "Not ready for SBT today", body: "Unmet criteria below. Re-screen tomorrow.", src: cite(.ards, "Part II A"), bullets: fail)
        }
        return Rec(id: "WEAN-A", sev: .ok, title: "SBT criteria met",
                   body: "Trial up to 120 min on T-piece, trach collar, or CPAP ≤ 5 with PS < 5; FiO₂ < 0.5, PEEP < 5. The card also requires ≥ 12 h since enrollment.", src: cite(.ards, "Part II A–B"))
    }

    static func weanTolerance(spo2: Double?, pao2: Double?, vtKg: Double?, rr: Double?, ph: Double?, minutes: Double?, distress: Int) -> Rec {
        var fail: [String] = []
        if !((spo2 != nil && spo2! >= 90) || (pao2 != nil && pao2! >= 60)) { fail.append("SpO₂ ≥ 90 % and/or PaO₂ ≥ 60") }
        if let v = vtKg, v < 4 { fail.append("Spontaneous VT ≥ 4 mL/kg PBW") }
        if let r = rr, r > 35 { fail.append("RR ≤ 35/min") }
        if let p = ph, p < 7.30 { fail.append("pH ≥ 7.30") }
        if distress >= 2 { fail.append("No respiratory distress (\(distress) signs)") }
        if !fail.isEmpty { return Rec(id: "WEAN-B", sev: .crit, title: "Not tolerated — resume pre-trial settings", body: "Failed criteria below.", src: cite(.ards, "Part II B"), bullets: fail) }
        if let m = minutes, m >= 30 { return Rec(id: "WEAN-B", sev: .ok, title: "Tolerated ≥ 30 min — consider extubation", body: "", src: cite(.ards, "Part II B")) }
        return Rec(id: "WEAN-B", sev: .info, title: "Tolerating so far", body: "Keep assessing; consider extubation once tolerated ≥ 30 min (trial up to 120 min).", src: cite(.ards, "Part II B"))
    }
}
