# 사진 은하

아이폰 사진 보관함을 은하처럼 띄우고, 폴더로 정리해 주는 개인용 앱이에요. 분석은 모두 아이폰 안에서 하고, 사진을 지우는 기능은 없어요.

## 아이폰에 설치하기

Xcode 16 이상, iOS 18 이상이 필요해요.

1. `PhotoGalaxy.xcodeproj`를 열어요.
2. PhotoGalaxy 타깃 → Signing & Capabilities에서 본인 Apple ID를 Team으로 골라요. 번들 ID가 겹친다고 나오면 `PRODUCT_BUNDLE_IDENTIFIER`만 바꾸면 돼요.
3. 아이폰을 연결하고 실행(⌘R)해요.

무료 Apple ID로 설치한 앱은 7일 뒤 다시 설치해야 해요.

## 흐름

1. **분석**: 최근 사진부터 Apple Vision으로 분석해요. 끝난 사진은 은하에서 또렷해져요. 중간에 꺼도 이어서 하고, 충전 중에도 iOS가 허락하는 시간에 진행해요.
2. **정리**: 연도순으로 폴더에 들어가요. 확신이 낮은 사진은 `확인 필요`로 모여요.
3. **고르기**: 비슷한 사진 묶음 중 우열을 가리기 어려운 것만 보여줘요. 나머지는 추천대로 골라요.
4. **인화함**: 잘 나온 사진을 따로 모아요.
5. **저장**: 버튼을 누를 때만 사진 앱의 `사진 은하` 폴더에 앨범을 만들어요. 원본은 그대로예요.

## 고치고 싶을 때

| 바꾸고 싶은 것 | 파일 |
| --- | --- |
| 어떤 라벨이 어느 폴더로 가는지 | `PhotoGalaxy/Core/Classifier.swift`의 `table` |
| 기준의 처음 값 | `PhotoGalaxy/Core/Models.swift`의 `Criteria` |
| 대표 사진과 인화함을 고르는 식 | `PhotoGalaxy/Core/Plan.swift` |
| 은하 모양과 속도 | `PhotoGalaxy/Core/Galaxy.swift` |
| 색과 글꼴 | `PhotoGalaxy/Views/Theme.swift` |

폴더에서 사진을 고른 뒤 판단 문구를 누르면 Vision이 찾은 라벨이 나와요. 그 이름을 `table`에 넣으면 분류가 바뀌어요. 관찰값과 판단을 따로 저장해서 다시 분석하지 않아도 돼요.

## 테스트

`swift test`로 판단 로직을 확인해요(맥·리눅스 모두 가능). Push하면 GitHub Actions가 앱을 빌드하고, 시뮬레이터 화면과 로그를 `ci-results` 브랜치에 남겨요. 순서는 `scripts/ci.sh`에 있어요.

`docs/prototype/index.html`은 처음 만든 웹 시안이에요. `Tests/Fixtures`의 사진은 테스트용으로 그린 그림이에요. 글꼴은 Pretendard(SIL Open Font License)예요.
