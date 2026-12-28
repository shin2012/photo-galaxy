import SpriteKit
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var opened: Album?
    @State private var adjusting = false
    @State private var drag: CGFloat = 0

    var body: some View {
        ZStack {
            Color.ground.ignoresSafeArea()
            SpriteView(scene: model.scene, options: [.allowsTransparency])
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            GeometryReader { geo in
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(spacing: 0) {
                            Header()
                            stage.frame(maxWidth: .infinity, minHeight: 250, maxHeight: .infinity)
                            Actions(open: { opened = $0 }).padding(.bottom, 14)
                            FolderGrid(open: { opened = $0 })
                            AdjustPanel(open: $adjusting).id("adjust")
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .frame(maxWidth: 860)
                        .frame(maxWidth: .infinity, minHeight: geo.size.height)
                    }
                    .scrollIndicators(.hidden)
                    .onChange(of: adjusting) { _, on in
                        if on { withAnimation(still ? nil : .snappy) { scroll.scrollTo("adjust", anchor: .top) } }
                    }
                }
            }
        }
        .overlay(alignment: .bottom) { if opened == nil { NoticeBar() } }
        .sheet(item: $opened) { AlbumSheet(album: $0).environment(model) }
        .onAppear { model.scene.paint(dark: scheme == .dark); model.scene.still = still; model.scene.speed_ = model.criteria.speed; model.boot() }
        .onChange(of: scheme) { _, s in model.scene.paint(dark: s == .dark) }
        .onChange(of: still) { _, s in model.scene.still = s }
        .foregroundStyle(Color.ink)
        .tint(Color.mark)
        #if DEBUG
        .task { await demo() }
        #endif
    }

    #if DEBUG
    /// CI가 화면을 찍을 때만 써요: `--demo`로 켜면 끝까지 혼자 진행해요
    private func demo() async {
        guard ProcessInfo.processInfo.arguments.contains("--demo") else { return }
        while model.phase != .done {
            try? await Task.sleep(for: .seconds(3))
            if Task.isCancelled { return }
            if model.phase == .idle, model.canStart, !model.analyzing { model.start() }
            if model.phase == .picking { model.nextGroup() }
        }
    }
    #endif

    private var stage: some View {
        ZStack {
            Color.clear.contentShape(.rect)
            if model.phase == .picking { PickView() }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.scene.stage = $0 }
        .simultaneousGesture(
            DragGesture(minimumDistance: 8)
                .onChanged { model.scene.drag($0.translation.width - drag); drag = $0.translation.width }
                .onEnded { _ in drag = 0; model.scene.release() }
        )
    }
}

private struct Header: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.pre(33, .bold, .largeTitle)).tracking(-0.6).monospacedDigit().minimumScaleFactor(0.7).lineLimit(1)
            Text(subtitle).font(.pre(16)).foregroundStyle(Color.quiet).monospacedDigit()
            if model.years.count > 1 { yearRow.padding(.top, 4) }
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch model.phase {
        case .loading: "사진을 불러오는 중"
        case .needsAccess: "사진 은하"
        case .empty: "사진이 없어요"
        case .idle: "사진 \(model.total.formatted())장"
        case .sorting: model.year.map { "\(String($0))년" } ?? "정리 중"
        case .picking: "비슷한 사진 \(model.group?.members.count ?? 0)장"
        case .printing: "인화할 사진 담는 중"
        case .done: "정리 끝"
        }
    }

    private var subtitle: String {
        let review = model.plan.counts[.review] ?? 0
        return switch model.phase {
        case .loading: "사진이 많으면 조금 걸려요"
        case .needsAccess: "분석은 모두 이 아이폰 안에서만 해요"
        case .empty: "아래에서 범위를 넓혀 보세요"
        case .idle: model.analyzing ? "\(model.analyzed.formatted())장 분석했어요" : span
        case .sorting: "\(model.passed.formatted()) / \(model.plan.albums.count.formatted())장"
        case .picking: "나머지는 지우지 않고 앨범에 그대로 둬요"
        case .printing: "\(model.passed.formatted()) / \(model.plan.prints.count.formatted())장"
        case .done: review > 0 ? "\((model.plan.albums.count - review).formatted())장은 앨범에, \(review.formatted())장만 봐주세요" : "\(model.plan.albums.count.formatted())장이 모두 제자리에 있어요"
        }
    }

    private var span: String {
        guard let a = model.years.first, let b = model.years.last else { return "" }
        return a == b ? "\(String(a))년" : "\(String(a))년부터 \(String(b))년까지"
    }

    private var yearRow: some View {
        // 해가 많으면 지금 정리하는 해를 가운데로 따라가요
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(model.years, id: \.self) { y in
                        let now = y == model.year
                        Text(String(y))
                            .font(.pre(14, now ? .bold : .regular, .footnote))
                            .foregroundStyle(model.year.map { y <= $0 } ?? true ? Color.ink : Color.quiet)
                            .padding(.bottom, 3)
                            .overlay(alignment: .bottom) { if now { Color.mark.frame(height: 2) } }
                            .id(y)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.center)
            .onChange(of: model.year) { _, y in if let y { withAnimation { scroll.scrollTo(y, anchor: .center) } } }
        }
    }
}

private struct Actions: View {
    @Environment(AppModel.self) private var model
    let open: (Album) -> Void

    var body: some View {
        VStack(spacing: 2) {
            switch model.phase {
            case .loading: ProgressView().frame(minHeight: 52)
            case .needsAccess: Button("내 사진 불러오기") { Task { await model.requestAccess() } }.buttonStyle(MainButton())
            case .empty, .printing: EmptyView()
            case .idle:
                Button(model.analyzing ? "분석한 만큼 정리하기" : "정리 시작") { model.start() }
                    .buttonStyle(MainButton()).disabled(!model.canStart).opacity(model.canStart ? 1 : 0.35)
            case .sorting: Button("건너뛰기") { model.skip() }.buttonStyle(QuietButton()).background(Color.ground, in: .capsule)
            case .picking:
                Button(model.remaining > 0 ? "다음 묶음" : "이대로 담기") { model.nextGroup() }.buttonStyle(MainButton())
                if model.remaining > 0 { Button("남은 \(model.remaining)묶음은 추천대로") { model.skip() }.buttonStyle(QuietButton()) }
            case .done: finished
            }
        }
        .frame(maxWidth: .infinity, minHeight: 98, alignment: .top)
    }

    @ViewBuilder private var finished: some View {
        let review = model.plan.counts[.review] ?? 0
        let save = Button(model.saving ? "저장하는 중" : model.needsSave ? "사진 앱에 앨범으로 저장" : "저장했어요") { Task { await model.save() } }
            .disabled(model.saving || !model.needsSave)
        if review > 0 {
            Button("\(review.formatted())장 확인하기") { open(.review) }.buttonStyle(MainButton())
            save.buttonStyle(QuietButton())
        } else {
            save.buttonStyle(MainButton())
            Button("처음부터 다시 보기") { model.restart() }.buttonStyle(QuietButton())
        }
    }
}

struct NoticeBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let n = model.notice {
            HStack(spacing: 4) {
                Text(n.text).font(.pre(15)).padding(.vertical, 12)
                if let o = n.undo {
                    Button("되돌리기") { model.undo(o) }.font(.pre(15, .bold)).frame(minHeight: 44).padding(.leading, 10)
                }
            }
            .padding(.horizontal, 20)
            .foregroundStyle(Color.ground)
            .background(Color.ink, in: .rect(cornerRadius: 24))
            .padding(.horizontal, 16).padding(.bottom, 12)
            .task(id: n.id) {
                try? await Task.sleep(for: .seconds(4.2))
                if !Task.isCancelled, model.notice?.id == n.id { model.notice = nil }
            }
        }
    }
}
