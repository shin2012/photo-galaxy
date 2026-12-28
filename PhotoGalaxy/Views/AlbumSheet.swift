import SwiftUI

struct AlbumSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let album: Album
    @State private var selected: String?

    var body: some View {
        let photos = model.photos(in: album)
        VStack(spacing: 0) {
            HStack {
                Text("\(album.name) \(photos.count.formatted())장").font(.pre(21, .bold, .title2))
                Spacer()
                Button("닫기") { dismiss() }.buttonStyle(QuietButton())
            }
            .padding(.leading, 20).padding(.trailing, 6).padding(.top, 12)
            if photos.isEmpty {
                ContentUnavailableView(album == .review ? "다 봤어요" : "아직 비어 있어요", systemImage: album == .review ? "checkmark" : "folder")
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 4)], spacing: 4) {
                        ForEach(photos) { p in
                            Button { selected = p.id } label: {
                                AssetImage(id: p.id).aspectRatio(1, contentMode: .fill).clipShape(.rect(cornerRadius: 6))
                                    .overlay { if p.id == current(photos)?.id { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.mark, lineWidth: 3) } }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(p.date.formatted(date: .long, time: .shortened))
                        }
                    }
                    .padding(.horizontal, 12).padding(.bottom, 12)
                }
            }
            NoticeBar()
            if let p = current(photos) { MoveBar(photo: p, album: album) }
        }
        .foregroundStyle(Color.ink)
        .background(Color.card.ignoresSafeArea())
        .presentationDetents([.large])
    }

    /// '확인 필요'에서는 첫 장이 이미 선택돼 있어서, 앨범만 누르면 다음 장으로 넘어가요
    private func current(_ photos: [PhotoRecord]) -> PhotoRecord? {
        photos.first { $0.id == selected } ?? (album == .review ? photos.first : nil)
    }
}

private struct MoveBar: View {
    @Environment(AppModel.self) private var model
    let photo: PhotoRecord
    let album: Album
    @State private var why = false

    var body: some View {
        let v = model.plan.verdicts[photo.id] ?? Classifier.classify(photo), at = model.plan.albums[photo.id] ?? .review
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            Button { why.toggle() } label: {
                HStack(spacing: 6) {
                    Text(line(v, at)).font(.pre(15))
                    Image(systemName: "chevron.down").font(.caption2.bold()).rotationEffect(.degrees(why ? 180 : 0)).foregroundStyle(Color.quiet)
                }
                .frame(minHeight: 32).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("판단 근거 보기")
            if why { Text(evidence).font(.pre(13, .regular, .caption)).foregroundStyle(Color.quiet).textSelection(.enabled) }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    if album != .print {
                        ForEach(order(v, at)) { a in
                            chip(a.name, strong: at == .review && a == v.album) { model.move(photo.id, to: a) }
                        }
                    }
                    chip(model.plan.prints.contains(photo.id) ? "인화함에서 빼기" : "인화함에 담기", strong: false) { model.togglePrint(photo.id) }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 16).padding(.bottom, 12)
    }

    private func order(_ v: Classifier.Verdict, _ at: Album) -> [Album] {
        let rest = Album.content.filter { $0 != at }
        guard at == .review else { return rest }
        return [v.album, v.runnerUp] + rest.filter { $0 != v.album && $0 != v.runnerUp }
    }

    private func line(_ v: Classifier.Verdict, _ at: Album) -> String {
        let c = Int((v.confidence * 100).rounded())
        if model.overrides.moved[photo.id] != nil { return "직접 옮긴 사진이에요" }
        if v.confidence == 0 { return "무엇인지 알아보지 못했어요" }
        return at == .review ? "\(v.album.name) 같은데 확신은 \(c)%예요" : "\(v.album.name) \(c)% 확신"
    }

    private var evidence: String {
        var out = photo.labels.prefix(6).map { "\($0.name) \(Int($0.confidence * 100))%" }
        if photo.faceCount > 0 { out.append("얼굴 \(photo.faceCount)개") }
        if photo.isScreenshot { out.append("화면 캡처") }
        return out.isEmpty ? "찾은 라벨이 없어요" : out.joined(separator: " · ")
    }

    private func chip(_ t: String, strong: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.pre(15, strong ? .bold : .regular)).padding(.horizontal, 15).frame(minHeight: 44)
                .foregroundStyle(strong ? Color.card : .ink)
                .background { if strong { Capsule().fill(Color.ink) } else { Capsule().strokeBorder(Color.hair) } }
        }
        .buttonStyle(.plain)
    }
}
