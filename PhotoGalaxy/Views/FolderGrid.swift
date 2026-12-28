import SwiftUI

struct FolderGrid: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var width
    let open: (Album) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: width == .regular ? 8 : 4), spacing: 14) {
            ForEach(Album.allCases) { a in
                Button { open(a) } label: { cell(a) }
                    .buttonStyle(.plain)
                    .disabled(model.phase != .done)
            }
        }
    }

    private func cell(_ a: Album) -> some View {
        let n = model.shown[a] ?? 0
        return VStack(spacing: 1) {
            FolderIcon(album: a, peeks: model.peeks[a] ?? [], badge: a == .review && model.phase == .done && n > 0)
                .onGeometryChange(for: CGPoint.self) { g in
                    let f = g.frame(in: .global)
                    return CGPoint(x: f.midX, y: f.minY + f.height * 0.35)
                } action: { model.scene.folders[a] = $0 }
                .padding(.bottom, 5)
            Text(a.name).font(.pre(14, .semibold, .footnote)).lineLimit(1).minimumScaleFactor(0.8)
            Text("\(n.formatted())장").font(.pre(13, .regular, .caption)).foregroundStyle(Color.quiet).monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(a.name) \(n)장")
    }
}

private struct FolderIcon: View {
    let album: Album
    let peeks: [UIImage]
    let badge: Bool

    var body: some View {
        let hot = album == .print
        ZStack(alignment: .topLeading) {
            (hot ? Color.markBack : .folderBack).frame(width: 22, height: 12).clipShape(.rect(cornerRadius: 4))
            (hot ? Color.markBack : .folderBack).frame(width: 54, height: 38).clipShape(.rect(cornerRadius: 6)).offset(y: 4)
            ForEach(Array(peeks.enumerated()), id: \.offset) { i, img in
                Image(uiImage: img).resizable().frame(width: 23, height: 23).clipShape(.rect(cornerRadius: 2))
                    .rotationEffect(.degrees(Double(i - 1) * 7))
                    .offset(x: 4 + CGFloat(i) * 12, y: i == 1 ? -2 : 1)
            }
            (hot ? Color.mark : .folder).frame(width: 54, height: 26).clipShape(.rect(cornerRadius: 6)).offset(y: 16)
        }
        .frame(width: 54, height: 42, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if badge { Circle().fill(Color.mark).stroke(Color.ground, lineWidth: 2).frame(width: 12, height: 12).offset(x: 4, y: -3) }
        }
    }
}
