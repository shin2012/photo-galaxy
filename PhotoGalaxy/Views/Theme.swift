import SwiftUI

extension Color {
    private static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { t in
            let v = t.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
        })
    }
    static let ground = pair(0xECEAE5, 0x131312)
    static let ink = pair(0x1B1A18, 0xF3F1EC)
    static let quiet = pair(0x5F5C55, 0xAAA69D)
    static let card = pair(0xFFFFFF, 0x22211F)
    static let hair = pair(0xD3CFC6, 0x3A3835)
    static let folder = pair(0xA9A396, 0xCFC9BC)
    static let folderBack = pair(0x8D8779, 0xA8A294)
    static let mark = pair(0xE4472F, 0xE4472F)
    static let markBack = pair(0xB23421, 0xB23421)
}

extension Font {
    static func pre(_ size: CGFloat, _ weight: Weight = .regular, _ style: TextStyle = .body) -> Font {
        let name = switch weight {
        case .bold: "Pretendard-Bold"
        case .semibold: "Pretendard-SemiBold"
        default: "Pretendard-Regular"
        }
        return .custom(name, size: size, relativeTo: style)
    }
}

struct MainButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.pre(17, .bold))
            .foregroundStyle(Color.ground)
            .padding(.horizontal, 34)
            .frame(minHeight: 52)
            .background(Color.ink, in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.pre(15))
            .foregroundStyle(Color.quiet)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

/// 사진 보관함의 사진 한 장. 정사각형으로 채워요.
struct AssetImage: View {
    let id: String
    var side: CGFloat = 220
    @State private var image: UIImage?

    var body: some View {
        Color.hair
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }
            .clipped()
            .task(id: id) { image = await PhotoLibrary.display(id, side: side) }
    }
}
