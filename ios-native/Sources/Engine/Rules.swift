import Foundation

// Rule modules, ported 1:1 from the web engine v0.3.3 (index.html, section 3: SAFE, CPG92, ARDS).
// Text is kept word for word; Tests/golden.json checks id, severity, title, body, source and change.

struct Rule {
    let id: String
    let run: (Ctx) -> [Rec]
}

private func one(_ r: Rec?) -> [Rec] { r.map { [$0] } ?? [] }

enum Rules {
    static let all: [Rule] = safe + cpg92 + ards

    // MARK: Safety (always on)
    static let safe: [Rule] = [
        Rule(id: "SAFE-DISC") { c in
            guard let pk = c.m.ppeak, pk <= c.s.peep + 2, c.s.vt > 0 else { return [] }
            return [Rec(id: "SAFE-DISC", sev: .crit, pri: 9, title: "No pressure delivered — disconnect, leak, or extubation",
                        body: "Low-pressure state. Bag with 100 % O₂ while you check: extubation, esophageal tube, cuff (inflate to 25–35 cmH₂O; if it will not hold, exchange over a bougie), every connection.",
                        src: cite(.cpg, "Low-pressure alarms"), change: Change([(.fio2, 1.0)]))]
        },
        Rule(id: "SAFE-PEAK") { c in
            guard let pk = c.m.ppeak, pk > 35 else { return [] }
            return [Rec(id: "SAFE-PEAK", sev: .crit, pri: 8, title: "Peak \(js(pk)) above 35 — high-pressure alarm",
                        body: "Work the high-pressure list in Trouble: mainstem, tube or circuit obstruction (FiO₂ 1.0 and suction), pneumothorax/hemothorax, stacking, patient arousal, chest tube.",
                        src: cite(.cpg, "High-pressure alarms; alarm threshold 35"))]
        },
        Rule(id: "SAFE-VTKG") { c in
            if c.vtKg > 8.05 {
                return [Rec(id: "SAFE-VTKG", sev: .crit, title: "VT \(js(r1(c.vtKg))) mL/kg is above 8", body: "Range is 4–8 mL/kg IBW.",
                            src: cite(.cpg, "Initial settings"), change: Change([(.vt, jsRound(6 * c.p.kg))]))]
            }
            if c.vtKg < 3.95 {
                return [Rec(id: "SAFE-VTKG", sev: .warn, title: "VT \(js(r1(c.vtKg))) mL/kg is below 4", body: "Minimum is 4 mL/kg.",
                            src: cite(.ards, "Plateau goal"), change: Change([(.vt, jsRound(4 * c.p.kg))]))]
            }
            return []
        },
        Rule(id: "SAFE-SPO2-LOW") { c in
            guard let sp = c.m.spo2, sp < 85 else { return [] }
            return [Rec(id: "SAFE-SPO2-LOW", sev: .crit, pri: 7, title: "SpO₂ \(js(sp)) %",
                        body: "Treat as airway compromise until proven otherwise: disconnect, bag with 100 % O₂ and PEEP valve, run DOPE.",
                        src: cite(.cpg, "Airway compromise; DOPE") + " — 85 % cut-off is LOCAL; CPG threshold < 90 % is handled by CPG-OXY",
                        local: true, change: c.s.fio2 < 1 ? Change([(.fio2, 1.0)]) : nil)]
        },
        Rule(id: "SAFE-REFRACT") { c in
            let L = Engine.limits(c.state)
            let hyp = (c.m.spo2.map { $0 < (c.proto == .ards ? 88 : 90) } ?? false) || (c.m.pao2.map { $0 < 55 } ?? false)
            if !hyp || c.s.fio2 < L.fio2.1 - 0.001 || c.s.peep < L.peep.1 { return [] }
            let pl = c.m.pplat
            let over = (pl ?? 0) > 30 && pl != nil
            return [Rec(id: "SAFE-REFRACT", sev: .crit, pri: 6, title: "Hypoxemia at the limits of the protocol and ventilator",
                        body: "FiO₂ \(fixed(c.s.fio2, 2)) and PEEP \(js(c.s.peep)) are at the ceiling (\(L.why[.peep] ?? "")). There are no further protocol steps. Re-run DOPE, consider a bag recruitment (PEEP valve 15–20, five breaths held 5–8 s; stop if BP falls), request teleconsultation, and make evacuation the priority."
                            + (over ? " Plateau \(js(pl!)) is above 30 even with PEEP at the ceiling; neither source gives a rule for this — escalate rather than adding pressure." : ""),
                        src: cite(.cpg, "Hypoxia steps 1–5; Appendix J teleconsultation") + " " + cite(.ards, "PEEP/FiO₂ table top"), local: over)]
        },
        Rule(id: "SAFE-DEV") { c in
            var out: [Rec] = []
            if c.p.device == "save2" {
                out.append(Rec(id: "SAFE-DEV", sev: .info, title: "SAVe II is a short-term vent", body: "Move to a 731, 754 or Hamilton-T1 as soon as feasible. It defaults to PEEP 0 — confirm PEEP is set.", src: cite(.cpg, "Appendix G")))
            }
            if let mk = c.dev.minKg, let a = c.p.actualKg, a > 0, a < mk {
                out.append(Rec(id: "SAFE-DEV", sev: .crit, title: "\(c.dev.name) is for patients over \(js(mk)) kg", body: "Use a different device.", src: cite(.cpg, c.dev.sec)))
            }
            if c.p.device == "hamilton", let ps = c.s.ps, ps != 0, ps + c.s.peep > 30 {
                out.append(Rec(id: "SAFE-DEV", sev: .warn, title: "PS + PEEP above 30", body: "Hamilton-T1 PS is PEEP-compensated; total should not exceed 30.", src: cite(.cpg, "Appendix F"), change: Change([(.ps, max(0, 30 - c.s.peep))])))
            }
            return out
        },
    ]

    static let stackBody = "Raising the rate shortens exhalation and traps more air. Do not raise the rate: disconnect 3–5 s to let the chest fall, lengthen exhalation (I:E), and fix the cause (triggering, high rate, incomplete exhalation). Accept the higher CO₂ until stacking is gone."

    // MARK: JTS CPG 92
    static let cpg92: [Rule] = [
        Rule(id: "CPG-OXY") { c in
            guard c.proto == .cpg92, let sp = c.m.spo2 else { return [] }
            if sp < 90 {
                if c.m.acute || c.s.fio2 < 1 {
                    return [Rec(id: "CPG-OXY", sev: .crit, title: "SpO₂ below 90 — FiO₂ to 1.0, then DOPE",
                                body: "Check chest rise, EtCO₂, and probe placement. At altitude, more FiO₂ is expected. If the decline was gradual and FiO₂ is already high, step PEEP up the ARDSnet table next.",
                                src: cite(.cpg, "Hypoxia steps 1–2"), change: Change([(.fio2, 1.0)]))]
                }
                let q = Engine.tableStep(c.tbl, c.s.fio2, c.s.peep, +1)
                let shock = (c.m.sbp.map { $0 < 90 } ?? false) || c.cond.shock
                return [Rec(id: "CPG-OXY", sev: .crit, title: q != nil ? "On FiO₂ 1.0 — raise PEEP to \(js(q!.peep))" : "At the top of the table",
                            body: (q != nil ? "Gradual deterioration: increase PEEP stepwise per the ARDSnet \(c.tname) table (one step at a time). " : "No higher PEEP on the table. ")
                                + "Consider a bag recruitment (PEEP valve 15–20, five breaths held 5–8 s); stop if BP falls." + (shock ? " Hypotension present — PEEP can worsen BP; extreme caution." : ""),
                            src: cite(.cpg, "Hypoxia steps 3–4") + " " + cite(.ards, "PEEP/FiO₂ table"),
                            change: q.map { Change([(.fio2, $0.fio2), (.peep, $0.peep)]) })]
            }
            if sp > 95 && c.s.fio2 > 0.4 {
                guard let q = Engine.tableStep(c.tbl, c.s.fio2, c.s.peep, -1) else { return [] }
                let f = max(0.4, q.fio2)
                return [Rec(id: "CPG-OXY", sev: .info, title: "SpO₂ \(js(sp)) % on FiO₂ \(fixed(c.s.fio2, 2)) — step down",
                            body: "Titrate down toward FiO₂ 0.40 using SpO₂ and ABG. One step down the \(c.tname) table: FiO₂ \(fixed(f, 2)) / PEEP \(js(q.peep)).",
                            src: cite(.cpg, "Initial settings: FiO₂ start 100 %, titrate to 40 %") + " " + cite(.ards, "PEEP/FiO₂ table"),
                            change: Change([(.fio2, f), (.peep, q.peep)]))]
            }
            return [Rec(id: "CPG-OXY", sev: .ok, title: "SpO₂ \(js(sp)) % — oxygenation acceptable",
                        body: c.s.fio2 > 0.4 ? "Keep titrating FiO₂ toward 0.40 as SpO₂ and ABG allow." : "Hold.", src: cite(.cpg, "SpO₂ < 90 indicates a problem"))]
        },
        Rule(id: "CPG-ETCO2") { c in
            guard let raw = c.m.etco2 else { return [] }
            if let pk = c.m.ppeak, pk <= c.s.peep + 2 { return [] }
            if c.proto == .cpg92 && c.m.paco2 != nil { return [] } // a fresh blood gas outranks EtCO2 (see CPG-PACO2)
            if let h = Engine.ventHold(c, critical: c.m.acute) { return [h] }
            let rr = c.s.rr
            let g: Gap? = (c.gap != nil && abs(c.gap!.v) > 5) ? c.gap : nil
            let e = g != nil ? jsRound(raw + g!.v) : raw
            let gapNote = g != nil ? " Read against the last blood gas: EtCO₂ \(js(raw)) + gap \(js(g!.v)) ≈ PaCO₂ \(js(e))." : ""
            let metab = c.cond.metab || (c.m.hco3.map { $0 < 22 } ?? false)
                || ((c.m.ph.map { $0 < 7.35 } ?? false) && (c.m.paco2.map { $0 <= 45 } ?? false))
            let lab = g != nil ? "Est. PaCO₂ \(js(e)) (EtCO₂ \(js(raw)))" : "EtCO₂ \(js(e))"
            if e > 45 {
                if c.proto == .ards && c.m.ph != nil {
                    return [Rec(id: "CPG-ETCO2", sev: .info, title: lab, body: "In ARDS mode the pH rule drives rate (see pH step)." + gapNote, src: cite(.ards, "pH goal"))]
                }
                let nr = jsRound(e * rr / 40)
                if c.m.stack && nr > rr {
                    return [Rec(id: "CPG-ETCO2", sev: .warn, pri: 1, title: "CO₂ high but breaths are stacking", body: Rules.stackBody,
                                src: cite(.cpg, "Stacked breaths / air trapping"), change: c.s.ie < 4 ? Change([(.ie, min(5, c.s.ie + 1))]) : nil)]
                }
                return [Rec(id: "CPG-ETCO2", sev: .warn, title: "\(lab) — hypoventilation",
                            body: "New rate = \(g != nil ? "est. PaCO₂" : "EtCO₂") × rate ÷ 40 = \(js(e)) × \(js(rr)) ÷ 40 ≈ \(js(nr)). Also look for a hypermetabolic cause (pain, shivering, fever, infection) and check VE is not too low."
                                + gapNote + (c.cond.tbi ? " TBI: CO₂ control matters most here." : ""),
                            src: cite(.cpg, "Hypercapnia"), local: g != nil, change: Change([(.rr, nr)]))]
            }
            if e < 35 {
                if metab {
                    return [Rec(id: "CPG-ETCO2", sev: .warn, title: "\(lab) with metabolic acidosis",
                                body: "Do not normalize breathing without an ABG and expert consultation. Low EtCO₂ with hyperventilation: consider sepsis." + gapNote,
                                src: cite(.cpg, "Hypocapnia; metabolic acidosis"))]
                }
                let lowPerf = c.m.sbp.map { $0 < 90 } ?? false
                if lowPerf || c.m.acute {
                    return [Rec(id: "CPG-ETCO2", sev: .crit, title: "\(lab) — check perfusion",
                                body: "A rapid EtCO₂ drop can mean low perfusion. Check the pulse; resuscitate hypovolemia or sepsis. Suction for mucus plugs." + gapNote,
                                src: cite(.cpg, "Hypocapnia: low perfusion"))]
                }
                let nr = jsRound(e * rr / 40)
                return [Rec(id: "CPG-ETCO2", sev: .warn, title: "\(lab) — VE may be too high",
                            body: "Rule out dyssynchrony (sedate, then paralyze if needed). If VE is simply high, reduce rate. Same ratio as the CPG hypercapnia formula gives ≈ \(js(nr))."
                                + gapNote + (c.cond.tbi ? " TBI: avoid hyperventilation." : ""),
                            src: cite(.cpg, "Hypocapnia") + " ratio applied downward", local: true, change: Change([(.rr, nr)]))]
            }
            return [Rec(id: "CPG-ETCO2", sev: .ok, title: "\(lab) — in 35–45", body: "Ventilation on target." + gapNote, src: cite(.cpg, "PI monitoring: EtCO₂ 35–45"), local: g != nil)]
        },
        Rule(id: "CPG-PACO2") { c in
            guard c.proto == .cpg92, let a = c.m.paco2 else { return [] }
            if let h = Engine.ventHold(c, critical: c.m.ph.map { $0 < 7.15 } ?? false) { return [h] }
            let rr = c.s.rr
            let gap = c.m.etco2.map { a - $0 }
            if a > 45 {
                let nr = jsRound(a * rr / 40)
                if c.m.stack && nr > rr {
                    return [Rec(id: "CPG-PACO2", sev: .warn, pri: 1, title: "CO₂ high but breaths are stacking", body: Rules.stackBody,
                                src: cite(.cpg, "Stacked breaths / air trapping"), change: c.s.ie < 4 ? Change([(.ie, min(5, c.s.ie + 1))]) : nil)]
                }
                let et = c.m.etco2
                return [Rec(id: "CPG-PACO2", sev: .warn, pri: 1,
                            title: "PaCO₂ \(js(a)) above 35–45" + ((gap != nil && et! <= 45) ? " while EtCO₂ reads \(js(et!))" : ""),
                            body: ((gap != nil && gap! > 10) ? "EtCO₂ is under-reading PaCO₂ by \(js(r1(gap!))) mmHg (dead space or low perfusion). Steer by the blood gas until the gap is known. " : "")
                                + "Same ratio as the CPG EtCO₂ formula, applied to PaCO₂: \(js(a)) × \(js(rr)) ÷ 40 ≈ \(js(nr)).",
                            src: cite(.cpg, "Normal ABG values; hypercapnia formula") + " applied to PaCO₂", local: true, change: Change([(.rr, nr)]))]
            }
            if a < 35 && !(c.cond.metab || (c.m.hco3.map { $0 < 22 } ?? false)) {
                return [Rec(id: "CPG-PACO2", sev: .info, title: "PaCO₂ \(js(a)) below 35–45", body: "VE may be too high. Rule out dyssynchrony and low perfusion first.", src: cite(.cpg, "Normal ABG values; hypocapnia"))]
            }
            return []
        },
        Rule(id: "CPG-CEILING") { c in
            guard c.proto == .cpg92 else { return [] }
            let maxRr = Engine.limits(c.state).rr.1
            let g = (c.gap != nil && abs(c.gap!.v) > 5) ? c.gap!.v : 0
            let co2: Double? = c.m.paco2 ?? c.m.etco2.map { $0 + g }
            guard let co = co2, co > 45, c.s.rr >= maxRr else { return [] }
            if let h = Engine.ventHold(c, critical: false) { return [h] }
            let pl = c.m.pplat
            let canVt = pl != nil && pl! <= 28 && c.vtKg < 7.95
            return [Rec(id: "CPG-CEILING", sev: .warn, pri: 2, title: "Rate at \(js(maxRr)) (vent ceiling) and CO₂ still \(js(jsRound(co)))",
                        body: (canVt ? "Plateau \(js(pl!)) leaves room: VT up 1 mL/kg (CPG range 4–8) while plateau stays ≤ 30. " : pl == nil ? "Measure plateau before raising VT. " : "Plateau leaves no room for more VT. ")
                            + "If this is lung injury, the ARDSnet goal is pH 7.30–7.45, not a normal PaCO₂ — get a pH and consider switching the protocol to ARDSnet. Request teleconsultation.",
                        src: cite(.cpg, "Initial settings VT 4–8; Appendix J teleconsultation") + " " + cite(.ards, "Plateau and pH goals"), local: true,
                        change: canVt ? Change([(.vt, jsRound(min(8, c.vtKg + 1) * c.p.kg))]) : nil)]
        },
        Rule(id: "CPG-ABG-FIRST") { c in
            guard c.proto == .cpg92, c.gap == nil, c.m.paco2 == nil, c.m.etco2 != nil else { return [] }
            return [Rec(id: "CPG-ABG-FIRST", sev: .info, pri: -1, title: "Get a blood gas when you can",
                        body: "Until a blood gas sets the PaCO₂–EtCO₂ gap, EtCO₂ can read normal while PaCO₂ is high (shock, lung injury, large dead space). Titrate with the ABG; do not normalize breathing on EtCO₂ alone when the picture does not fit.",
                        src: cite(.cpg, "FiO₂ titration using ABG; metabolic acidosis: ABG before normalizing"), local: true)]
        },
        Rule(id: "CPG-ALARMS") { c in
            guard let pk = c.m.ppeak, pk > c.s.peep + 2 else { return [] }
            return [Rec(id: "CPG-ALARMS", sev: .info, pri: -1, title: "Set alarms: high \(js(pk + 10)), low \(js(max(0, pk - 5)))",
                        body: "High = peak + 10. Low = peak − 5. Re-measure peak about 5 minutes after any setting change.", src: cite(.cpg, "Initial settings: alarms"))]
        },
        Rule(id: "CPG-OBSTR") { c in
            guard c.cond.obstr || c.m.stack else { return [] }
            let want: Double = c.m.stack && ["zoll731", "sparrow"].contains(c.p.device) ? 4 : 3
            if c.s.ie >= want { return [] }
            return [Rec(id: "CPG-OBSTR", sev: c.m.stack ? .warn : .info,
                        title: c.m.stack ? "Breath stacking — disconnect, then lengthen exhalation" : "Obstructive disease — longer exhalation",
                        body: (c.m.stack ? "Disconnect for 3–5 s to let the chest fall, then reconnect. " : "") + "I:E 1:3 to 1:5 may be needed. Change I:E 1:\(js(c.s.ie)) → 1:\(js(want)).",
                        src: cite(.cpg, c.m.stack ? "Air trapping; Appendix E/H" : "Obstructive disease I:E"), change: Change([(.ie, want)]))]
        },
        Rule(id: "CPG-SHOCK") { c in
            let low = c.m.sbp.map { $0 < 90 } ?? false
            if !low && !c.cond.shock { return [] }
            return [Rec(id: "CPG-SHOCK", sev: low ? .warn : .info, title: low ? "SBP \(js(c.m.sbp!)) on PEEP \(js(c.s.peep))" : "Shock patient on positive pressure",
                        body: "Positive pressure and PEEP can worsen BP; air trapping cuts preload and can progress to PEA. Resuscitate; relieve auto-PEEP by disconnecting 3–5 s. Do not raise PEEP casually.",
                        src: cite(.cpg, "Resuscitation before intubation; air trapping"))]
        },
        Rule(id: "CPG-CHEST") { c in
            one(c.cond.chest ? Rec(id: "CPG-CHEST", sev: .info, pri: -2, title: "Chest trauma",
                                   body: "Positive pressure can turn a simple pneumothorax into tension. Rising peak, falling SpO₂ or BP: decompress.", src: cite(.cpg, "Chest trauma")) : nil)
        },
        Rule(id: "CPG-BURN") { c in
            one(c.cond.burn ? Rec(id: "CPG-BURN", sev: .info, pri: -2, title: "Burn / inhalation injury",
                                  body: "Saline may help suctioning. Circumferential chest burns with rising pressures: assess for escharotomy.", src: cite(.cpg, "Burn; DOPE pressure")) : nil)
        },
    ]

    // MARK: ARDSnet
    static let ards: [Rule] = [
        Rule(id: "ARDS-OXY") { c in
            guard c.proto == .ards else { return [] }
            let po2 = c.m.pao2, sp = c.m.spo2
            if po2 == nil && sp == nil { return [] }
            // PaO2 takes precedence when given
            let low = po2 != nil ? po2! < 55 : sp! < 88
            let high = po2 != nil ? po2! > 80 : sp! > 95
            if low {
                guard let q = Engine.tableStep(c.tbl, c.s.fio2, c.s.peep, +1) else {
                    return [Rec(id: "ARDS-OXY", sev: .crit, title: "Below goal at the top of the table", body: "FiO₂ 1.0 / PEEP 24. No further step on the card; rescue therapy is outside this protocol.", src: cite(.ards, "PEEP/FiO₂ table"))]
                }
                return [Rec(id: "ARDS-OXY", sev: .crit, title: "Oxygenation below goal — step up",
                            body: "\(c.tname) table: FiO₂ \(fixed(c.s.fio2, 2)) / PEEP \(js(c.s.peep)) → FiO₂ \(fixed(q.fio2, 2)) / PEEP \(js(q.peep)).\(q.onTable ? "" : " Current pair is off the table; this step walks it onto the table one level at a time.")",
                            src: cite(.ards, "Oxygenation goal; PEEP/FiO₂ table"), local: !q.onTable, change: Change([(.fio2, q.fio2), (.peep, q.peep)]))]
            }
            if high {
                guard let q = Engine.tableStep(c.tbl, c.s.fio2, c.s.peep, -1) else {
                    return [Rec(id: "ARDS-OXY", sev: .info, title: "Above goal at the bottom of the table", body: "FiO₂ 0.3 / PEEP 5. Run the weaning screen.", src: cite(.ards, "Part II A"))]
                }
                return [Rec(id: "ARDS-OXY", sev: .info, title: "Oxygenation above goal — step down",
                            body: "\(c.tname) table: → FiO₂ \(fixed(q.fio2, 2)) / PEEP \(js(q.peep)).\(q.onTable ? "" : " Off-table pair: one level at a time.")",
                            src: cite(.ards, "Oxygenation goal"), local: !q.onTable, change: Change([(.fio2, q.fio2), (.peep, q.peep)]))]
            }
            return [Rec(id: "ARDS-OXY", sev: .ok, title: "Oxygenation at goal", body: "PaO₂ 55–80 or SpO₂ 88–95 %.", src: cite(.ards, "Oxygenation goal"))]
        },
        Rule(id: "ARDS-PPLAT") { c in
            guard let pl = c.m.pplat else { return [] }
            let vk = c.vtKg, kg = c.p.kg
            let acidOverride = (c.m.ph.map { $0 < 7.15 } ?? false) && c.s.rr >= 35
            if pl > 30 && !acidOverride {
                if vk > 4.05 {
                    return [Rec(id: "ARDS-PPLAT", sev: .crit, title: "Plateau \(js(pl)) above 30 — VT down 1 mL/kg",
                                body: "\(js(r1(vk))) → \(js(r1(max(4, vk - 1)))) mL/kg. Re-check plateau after the change.",
                                src: cite(.ards, "Plateau goal"), change: Change([(.vt, jsRound(max(4, vk - 1) * kg))]))]
                }
                return [Rec(id: "ARDS-PPLAT", sev: .crit, title: "Plateau \(js(pl)) above 30 at VT 4 mL/kg", body: "VT is at the floor.", src: cite(.ards, "Plateau goal"))]
            }
            if c.proto == .ards && pl < 25 && vk < 5.95 {
                return [Rec(id: "ARDS-PPLAT", sev: .info, title: "Plateau \(js(pl)) and VT under 6 — VT up 1 mL/kg", body: "Until plateau > 25 or VT = 6.",
                            src: cite(.ards, "Plateau goal"), change: Change([(.vt, jsRound(min(6, vk + 1) * kg))]))]
            }
            if c.proto == .ards && pl < 30 && c.m.stack && vk < 7.95 {
                return [Rec(id: "ARDS-PPLAT", sev: .warn, title: "Stacking with plateau under 30 — VT may rise", body: "1 mL/kg steps to 7–8 mL/kg while plateau stays under 30.",
                            src: cite(.ards, "Plateau goal"), change: Change([(.vt, jsRound(min(8, vk + 1) * kg))]))]
            }
            if pl <= 30 {
                return [Rec(id: "ARDS-PPLAT", sev: .ok, title: "Plateau \(js(pl)) ≤ 30", body: "Re-check with a 0.5 s pause at least every 4 h and after each VT or PEEP change.", src: cite(.ards, "Plateau goal"))]
            }
            return []
        },
        Rule(id: "ARDS-PH") { c in
            guard let ph = c.m.ph, c.proto == .ards else { return [] }
            let rr = c.s.rr
            if ph < 7.15 {
                if rr < 35 {
                    return [Rec(id: "ARDS-PH", sev: .crit, title: "pH \(js(ph)) — rate to 35", body: "If pH stays below 7.15 at rate 35, raise VT 1 mL/kg (plateau may exceed 30). NaHCO₃ may be given.",
                                src: cite(.ards, "pH goal"), change: Change([(.rr, 35)]))]
                }
                return [Rec(id: "ARDS-PH", sev: .crit, title: "pH \(js(ph)) at rate 35 — VT up 1 mL/kg", body: "Until pH > 7.15. Plateau target of 30 may be exceeded. NaHCO₃ may be given.",
                            src: cite(.ards, "pH goal"), change: Change([(.vt, jsRound(min(8, c.vtKg + 1) * c.p.kg))]))]
            }
            if let h = Engine.ventHold(c, critical: ph < 7.15), ph >= 7.15, ph < 7.30 || ph > 7.45 { return [h] }
            if ph < 7.30 {
                if let a = c.m.paco2, a < 25 {
                    return [Rec(id: "ARDS-PH", sev: .warn, title: "pH \(js(ph)) but PaCO₂ under 25", body: "Stop raising rate. The acidosis is metabolic; treat the cause.", src: cite(.ards, "pH goal"))]
                }
                return [Rec(id: "ARDS-PH", sev: .warn, title: "pH \(js(ph)) — increase rate", body: "Until pH > 7.30 or PaCO₂ < 25, maximum 35. The card gives no step size; +2/min is an editable default.",
                            src: cite(.ards, "pH goal"), local: true, change: Change([(.rr, min(35, rr + 2))]))]
            }
            if ph > 7.45 {
                return [Rec(id: "ARDS-PH", sev: .info, title: "pH \(js(ph)) — decrease rate if possible", body: "Step −2/min is an editable default.",
                            src: cite(.ards, "pH goal"), local: true, change: Change([(.rr, rr - 2)]))]
            }
            return [Rec(id: "ARDS-PH", sev: .ok, title: "pH \(js(ph)) at goal", body: "7.30–7.45.", src: cite(.ards, "pH goal"))]
        },
        Rule(id: "ARDS-IE") { c in
            one(c.s.ie < 1 ? Rec(id: "ARDS-IE", sev: .warn, title: "Inspiration longer than expiration", body: "Keep I shorter than E.", src: cite(.ards, "I:E goal"), change: Change([(.ie, 2)])) : nil)
        },
        Rule(id: "ARDS-WEAN") { c in
            guard c.proto == .ards else { return [] }
            if (c.s.fio2 <= 0.40 && c.s.peep <= 8) || (c.s.fio2 < 0.5 && c.s.peep < 5) {
                return [Rec(id: "ARDS-WEAN", sev: .info, pri: -1, title: "FiO₂/PEEP meet the SBT screen threshold", body: "Run the full daily screen in Wean.", src: cite(.ards, "Part II A"))]
            }
            return []
        },
    ]
}
