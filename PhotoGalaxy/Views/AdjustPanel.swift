import SwiftUI

/// 평소엔 한 줄로 접혀 있고, 펼치면 모든 기준이 나와요. 바꾸는 즉시 적용·저장돼요.
struct AdjustPanel: View {
    @Environment(AppModel.self) private var model
    @Binding var open: Bool

    var body: some View {
        @Bindable var m = model
        VStack(spacing: 0) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                HStack(spacing: 6) {
                    Text("기준 직접 조정")
                    Image(systemName: "chevron.down").font(.caption2.bold()).rotationEffect(.degrees(open ? 180 : 0))
                }
            }
            .buttonStyle(QuietButton())
            .accessibilityValue(open ? "펼침" : "접힘")
            if open {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("정리할 범위").font(.pre(16, .semibold))
                        Picker("정리할 범위", selection: $m.criteria.scope) {
                            ForEach(Criteria.Scope.allCases, id: \.self) { Text($0.name).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(.vertical, 12)
                    row("자동으로 담을 확신", $m.criteria.threshold, 0.2...0.95, 0.05) { v in
                        let n = model.plan.counts[.review] ?? 0
                        return "\(percent(v))" + (model.phase == .done ? " · 확인할 사진 \(n.formatted())장" : "")
                    }
                    row("비슷한 사진으로 묶는 폭", $m.criteria.similarity, 0.1...1.2, 0.05) { v in
                        model.phase == .done ? "\(model.plan.groups.count.formatted())묶음" : v < 0.35 ? "거의 같은 사진만" : v < 0.65 ? "보통" : "넓게"
                    }
                    row("직접 볼 묶음", $m.criteria.reviewLimit.double, 0...30, 1) { v in v == 0 ? "모두 추천대로" : "헷갈리는 \(Int(v))묶음" }
                    row("고를 때 표정", $m.criteria.faceWeight, 0...1, 0.05, weight)
                    row("고를 때 또렷함", $m.criteria.sharpWeight, 0...1, 0.05, weight)
                    row("고를 때 밝기", $m.criteria.lightWeight, 0...1, 0.05, weight)
                    row("인화함에 담을 양", $m.criteria.printRatio, 0...0.3, 0.01) { v in
                        "전체의 \(percent(v))" + (model.phase == .done ? " · \(model.plan.prints.count.formatted())장" : "")
                    }
                    row("움직이는 속도", $m.criteria.speed, 0.5...3, 0.25) { v in "\(v.formatted())배" }
                    Button("기준을 처음 값으로") { model.criteria = Criteria() }
                        .font(.pre(15)).foregroundStyle(Color.mark).frame(minHeight: 44)
                        .padding(.top, 14)
                        .disabled(model.criteria == Criteria())
                }
                .padding(.horizontal, 18).padding(.vertical, 6)
                .background(Color.card, in: .rect(cornerRadius: 18))
                .frame(maxWidth: 560)
                .padding(.bottom, 16)
            }
        }
        .padding(.top, 10)
        .disabled(model.phase == .sorting || model.phase == .printing)
    }

    private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
    private func weight(_ v: Double) -> String { v == 0 ? "보지 않음" : v < 0.35 ? "조금" : v < 0.7 ? "보통" : "중요하게" }

    private func row(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double, _ say: (Double) -> String) -> some View {
        VStack(spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.pre(16, .semibold))
                Spacer(minLength: 12)
                Text(say(value.wrappedValue)).font(.pre(15)).foregroundStyle(Color.quiet).monospacedDigit().multilineTextAlignment(.trailing)
            }
            Slider(value: value, in: range, step: step) { Text(title) }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Color.hair.frame(height: 1) }
    }
}

private extension Int {
    var double: Double {
        get { Double(self) }
        set { self = Int(newValue.rounded()) }
    }
}
