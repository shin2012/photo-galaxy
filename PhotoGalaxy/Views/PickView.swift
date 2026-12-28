import SwiftUI

/// 비슷한 사진 중 한 장. 추천이 이미 골라져 있고, 다른 사진을 누르면 바뀌어요.
struct PickView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var looking: Int?

    var body: some View {
        if let g = model.group {
            let focus = looking.flatMap { g.members.indices.contains($0) ? g.members[$0] : nil } ?? g.chosen
            VStack(spacing: 10) {
                AssetImage(id: focus, side: 900)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 14))
                    .frame(maxWidth: 300, maxHeight: 300)
                    .accessibilityLabel("고른 사진")
                Text(looking != nil ? "한 장씩 비교하고 있어요" : g.chosen == g.best ? g.reason : "직접 고른 사진이에요")
                    .font(.pre(16, .semibold))
                    .contentTransition(.opacity)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(Array(g.members.enumerated()), id: \.element) { i, id in thumb(g, i, id) }
                    }
                    .padding(4)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .defaultScrollAnchor(.center)
            }
            .padding(.vertical, 10)
            .task(id: g.id) { await scan(g.members.count) }
        }
    }

    private func thumb(_ g: PhotoGroup, _ i: Int, _ id: String) -> some View {
        let on = looking == nil && id == g.chosen
        return Button { looking = nil; model.choose(id) } label: {
            VStack(spacing: 4) {
                AssetImage(id: id).frame(width: 66, height: 66).clipShape(.rect(cornerRadius: 9))
                    .opacity(on || looking == i ? 1 : 0.5)
                    .overlay { if on { RoundedRectangle(cornerRadius: 11).stroke(Color.mark, lineWidth: 3).padding(-3) } }
                Text(id == g.best ? "추천" : on ? "내 선택" : " ").font(.pre(13, on ? .semibold : .regular, .caption)).foregroundStyle(on ? Color.ink : .quiet)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(i + 1)번째 사진\(id == g.best ? ", 추천" : "")")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func scan(_ n: Int) async {
        guard !still else { looking = nil; return }
        for i in 0..<min(n, 5) {
            looking = i
            try? await Task.sleep(for: .milliseconds(Int(380 / model.criteria.speed)))
            if Task.isCancelled || looking == nil { return }
        }
        looking = nil
    }
}
