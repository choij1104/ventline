import SwiftUI

// Practice cases from the VENTLINE OPS handbook. Patients are invented for training; every
// answer step names the handbook card it comes from, and each card cites its JTS source.

struct PracticeCase: Decodable, Identifiable {
    let n: Int
    let title: String
    let situation: String
    let vitals: [[String]]
    let questions: [String]
    let steps: [[String]]
    let key: String
    var id: Int { n }

    static let all: [PracticeCase] = {
        guard let url = Bundle.main.url(forResource: "cases", withExtension: "json"),
              let d = try? Data(contentsOf: url),
              let c = try? JSONDecoder().decode([PracticeCase].self, from: d) else { return [] }
        return c
    }()
}

struct CasesView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    PanelBox(title: "How to use") {
                        Bullets(items: ["Read the situation.", "Decide your next three moves before you reveal the answer.", "Check your answer against the cards cited."])
                        Text("Training scenarios with invented patients. They teach the cards; they are not protocols and add no rule that is not already on a card.")
                            .font(VL.ui(13)).foregroundStyle(VL.faint).fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(PracticeCase.all) { c in
                        NavigationLink(value: c.n) {
                            HStack(spacing: 12) {
                                Text(String(format: "%02d", c.n)).font(VL.mono(20, .heavy)).foregroundStyle(store.practiceDone.contains(c.n) ? VL.green : VL.amber).frame(width: 36)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(c.title).font(VL.ui(16, .semibold)).foregroundStyle(VL.text)
                                    Text(c.situation).font(VL.ui(13)).foregroundStyle(VL.dim).lineLimit(2)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: store.practiceDone.contains(c.n) ? "checkmark.circle.fill" : "chevron.right").foregroundStyle(store.practiceDone.contains(c.n) ? VL.green : VL.faint)
                            }
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(VL.panel, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(VL.line))
                        }
                        .buttonStyle(.plain)
                    }
                    Text("\(store.practiceDone.count) of \(PracticeCase.all.count) completed").font(VL.mono(12)).foregroundStyle(VL.faint)
                }
                .padding(14)
            }
            .screen()
            .navigationTitle("Practice").navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Int.self) { n in
                if let c = PracticeCase.all.first(where: { $0.n == n }) { CaseDetail(c: c) }
            }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { InfoButton() } }
        }
    }
}

struct CaseDetail: View {
    @EnvironmentObject var store: Store
    let c: PracticeCase
    @State private var reveal = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                PanelBox(title: "Case \(c.n)", trailing: "TRAINING · INVENTED PATIENT") {
                    Text(c.title).font(VL.ui(22, .bold)).foregroundStyle(VL.text)
                    Text(c.situation).font(VL.ui(16)).foregroundStyle(VL.text.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        ForEach(Array(c.vitals.enumerated()), id: \.offset) { _, v in
                            HStack {
                                Text(v.first ?? "").font(VL.mono(14)).foregroundStyle(VL.dim)
                                Spacer()
                                Text(v.count > 1 ? v[1] : "").font(VL.mono(16, .bold)).foregroundStyle(VL.green).multilineTextAlignment(.trailing)
                            }
                            .padding(.vertical, 7).padding(.horizontal, 10)
                            Divider().overlay(VL.line)
                        }
                    }
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 6))
                }
                PanelBox(title: "Your moves?") {
                    Bullets(items: c.questions)
                }
                if !reveal {
                    PrimaryButton(title: "Reveal answer", color: VL.amber) { withAnimation { reveal = true } }
                } else {
                    PanelBox(title: "Answer") {
                        ForEach(Array(c.steps.enumerated()), id: \.offset) { i, s in
                            HStack(alignment: .top, spacing: 10) {
                                Text("\(i + 1)").font(VL.mono(15, .heavy)).foregroundStyle(VL.cyan).frame(width: 20)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(s.first ?? "").font(VL.ui(15)).foregroundStyle(VL.text).fixedSize(horizontal: false, vertical: true)
                                    if s.count > 1 { Text("VENTLINE OPS card \(s[1])").font(VL.mono(11)).foregroundStyle(VL.faint) }
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                    PanelBox(title: "Teaching point") {
                        Text(c.key).font(VL.ui(17, .semibold)).foregroundStyle(VL.amber).fixedSize(horizontal: false, vertical: true)
                    }
                    if !store.practiceDone.contains(c.n) {
                        GhostButton(title: "Mark as completed") { store.practiceDone.insert(c.n) }
                    }
                }
            }
            .padding(14)
        }
        .screen()
        .navigationTitle("Case \(c.n)").navigationBarTitleDisplayMode(.inline)
    }
}
