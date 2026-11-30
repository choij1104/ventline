# VENTLINE 1.0 — App Store Connect metadata (draft)

- App Store name (30 max): VENTLINE: Setup to Sustain
- Subtitle (30 max): Field Mechanical Vent Handbook
- Home-screen name (CFBundleDisplayName): VENTLINE
- Bundle ID: com.hakoya.ventline · SKU: VENTLINE-IOS-001
- Seller: HAKOYA LLC · Copyright: © 2026 HAKOYA LLC
- Primary category: Medical · Secondary: Reference
- Price: USD 19.99 (paid app, no in-app purchase)
- Age rating: answer the questionnaire; medical/treatment information = Infrequent/Mild (expected 13+ or 16+ — use what App Store Connect computes)
- Privacy policy URL: https://choij1104.github.io/ventline/privacy.html
- App Privacy: Data Not Collected
- Export compliance: no non-exempt encryption (ITSAppUsesNonExemptEncryption = NO in the build)

## Promotional text (170 max)
Every rule checked against 600 reference cases. Workflow tested in 3,000+ simulated field sessions. Set it right, keep it right.

## Keywords (100 max)
ventilator,ventilation,PEEP,FiO2,ARDS,ARDSnet,TCCC,PFC,paramedic,flight,transport,critical care,JTS

## Description
VENTLINE is a field handbook for running a mechanical ventilator — from setup to sustain: the first settings, every adjustment after them, and the next problem.

Built for paramedics, flight medics and critical care transport crews who manage ventilated patients in the field, in the aircraft and in prolonged field care. It works fully offline and gives the same answer every time for the same inputs. Every step names its source.

SETUP
• Height and sex to predicted body weight, with both the CPG 92 and ARDSnet formulas shown
• Initial settings for JTS CPG 92 or the ARDSnet lung-protective protocol
• Device limits for the Impact 754, Zoll EMV+ 731, Hamilton-T1, SAVe II and Ventway Sparrow
• Conditions that change the start: hypoxia, obstructive disease, TBI, shock, chest trauma, burns, metabolic acidosis

VENT — ELECTRONIC CHECKLIST
• Enter SpO2, EtCO2, peak and plateau pressure, blood pressure and a blood gas when you have one
• Annunciator lamps for oxygenation, ventilation, pressure, circulation and device
• One active item at a time: the exact setting change (from → to), why, and the source
• Guardrails hold every change inside the tighter of the protocol limit and the ventilator's range, and say so
• Trends and an on-device log of every check, change and skip

TROUBLE
• DOPE work-up for airway compromise
• High- and low-pressure alarm lists, with the peak–plateau split read for you
• Low SpO2 and EtCO2 high/low work-ups, blood gas pattern and P/F ratio

TOOLS
• Minute ventilation, I:E times, driving pressure, compliance, S/F and P/F ratios
• Tidal volume quick table, ARDSnet PEEP/FiO2 tables with your current step marked
• Oxygen cylinder duration with a planning factor
• Daily SBT screen and SBT tolerance check

PRACTICE
• 15 training cases from the VENTLINE OPS handbook: blast, flight, smoke, drowning, nerve agent, pediatric fit, weaning and more. Decide your moves, then check the answer against the cards cited.

TESTED BEFORE RELEASE
The rule engine matches 600 of 600 reference cases, and the full workflow ran through more than 3,000 simulated field sessions (32,000+ checks) across five user types, six ventilators and in-flight emergencies. Simulations use a lung model to test the app's logic and workflow, not patient outcomes.

SOURCES
Joint Trauma System Clinical Practice Guideline 92, Mechanical Ventilation Basics (09 Apr 2025), and the NIH NHLBI ARDS Network protocol card. Values that are standard physiology or editable defaults rather than guideline content are tagged LOCAL.

No account. No network. No analytics. Nothing you enter leaves your iPhone.

VENTLINE is a reference and decision-support aid for trained clinicians. It does not replace clinical judgment, local medical direction or the current published guideline; check with a physician or your medical direction before making treatment decisions. It is not a medical device and has not been reviewed or cleared by the FDA. It does not calculate drug doses.

## App Review notes
VENTLINE is an offline clinical reference for paramedics, flight medics and critical care transport clinicians who operate mechanical ventilators. There is no login, no account and no network use; all data stays on the device.

To see the main features quickly: on first launch tap "I understand", then on the Vent tab tap "Load training patient". This loads an invented training patient and runs one check, which shows the electronic checklist (tap "Do it", "Checked" or "Skip"). Setup calculates initial settings from height and sex. Trouble, Tools and Practice work without a patient.

Clinical content follows the Joint Trauma System Clinical Practice Guideline 92, Mechanical Ventilation Basics (09 Apr 2025), and the NIH NHLBI ARDS Network protocol card; each recommendation shows its source section in the app. The app does not calculate drug doses (Guideline 1.4.2); sedation is mentioned only as guideline text. A first-launch notice and the About screen remind users to check with a physician or their medical direction (Guideline 1.4.1).

VENTLINE is a native SwiftUI app with its own rule engine, checklist interface, trends (Swift Charts) and practice cases. It is not built from a template and does not share a code base or design with the developer's other apps.
