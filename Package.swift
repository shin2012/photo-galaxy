// swift-tools-version: 5.10
// 앱 안의 판단 로직(PhotoGalaxy/Core)만 떼어 `swift test`로 검증하기 위한 패키지예요. 앱 자체는 PhotoGalaxy.xcodeproj로 빌드해요.
import PackageDescription

let package = Package(
    name: "PhotoGalaxyCore",
    targets: [
        .target(name: "Core", path: "PhotoGalaxy/Core"),
        .testTarget(name: "CoreTests", dependencies: ["Core"], path: "Tests/CoreTests"),
    ]
)
