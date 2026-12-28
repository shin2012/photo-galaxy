#!/bin/bash
# GitHub Actions(맥)에서 돌아요: 빠진 자산 채우기 → 테스트 → 빌드 → 시뮬레이터 화면 찍기.
# 로그와 화면은 ci-results 브랜치에 남아요.
set -uo pipefail
ROOT="$PWD"; OUT="$ROOT/out"; APP=kr.b-612.photogalaxy
BOT=(-c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com")
rm -rf "$OUT"; mkdir -p "$OUT"

publish() {
  local code=$?
  echo "$code" > "$OUT/exit.txt"; echo "${GITHUB_SHA:-local}" > "$OUT/commit.txt"
  cp ~/Library/Logs/DiagnosticReports/PhotoGalaxy*.ips "$OUT/" 2>/dev/null
  # 체크아웃 때 받은 권한으로 out 폴더만 별도 브랜치에 올려요
  export GIT_DIR="$ROOT/.git" GIT_WORK_TREE="$OUT" GIT_INDEX_FILE="$ROOT/.git/ci-index"
  rm -f "$GIT_INDEX_FILE"
  cd "$OUT" && git add -A && git push -qf origin "$(git "${BOT[@]}" commit-tree -m "${GITHUB_SHA:-local}" "$(git write-tree)")":refs/heads/ci-results
  exit "$code"
}
trap publish EXIT

step() { echo "::group::$1"; shift; "$@"; local c=$?; echo "::endgroup::"; return $c; }

fonts() {
  ls PhotoGalaxy/Fonts/Pretendard-Bold.otf >/dev/null 2>&1 && return 0
  local t; t=$(mktemp -d)
  (cd "$t" && npm pack pretendard@1.3.9 >/dev/null && tar xzf pretendard-1.3.9.tgz) || return 1
  mkdir -p PhotoGalaxy/Fonts
  cp "$t"/package/dist/public/static/Pretendard-{Regular,SemiBold,Bold}.otf PhotoGalaxy/Fonts/
}

drawings() {
  ls PhotoGalaxy/Assets.xcassets/AppIcon.appiconset/icon.png Tests/Fixtures/00.jpg >/dev/null 2>&1 && return 0
  python3 -m venv "$RUNNER_TEMP/v" && . "$RUNNER_TEMP/v/bin/activate" && pip install -q pillow playwright \
    && playwright install chromium >/dev/null && python3 scripts/make_assets.py
}

keep_assets() {
  git add PhotoGalaxy/Fonts PhotoGalaxy/Assets.xcassets Tests/Fixtures
  git diff --cached --quiet && return 0
  git "${BOT[@]}" commit -qm "글꼴, 아이콘, 테스트 그림 추가" && git "${BOT[@]}" pull -q --rebase && git push -q
}

build() {
  xcodebuild -version | tee "$OUT/xcode.txt"
  xcodebuild -project PhotoGalaxy.xcodeproj -target PhotoGalaxy -configuration Debug -sdk iphonesimulator \
    SYMROOT="$ROOT/build" CODE_SIGNING_ALLOWED=NO build > "$OUT/build.log" 2>&1
  local c=$?
  grep -E "(error|warning):" "$OUT/build.log" | sort -u | tee "$OUT/issues.txt" | head -60
  return $c
}

screens() {
  local id
  id=$(xcrun simctl list devices available -j | jq -r '[.devices | to_entries[] | select(.key|test("iOS")) | .value[] | select(.name|test("^iPhone 1[67]( Pro)?$"))][-1].udid')
  xcrun simctl boot "$id"; xcrun simctl bootstatus "$id" -b >/dev/null
  xcrun simctl addmedia "$id" Tests/Fixtures/*.jpg
  xcrun simctl install "$id" build/Debug-iphonesimulator/PhotoGalaxy.app || return 1
  xcrun simctl privacy "$id" grant photos $APP
  xcrun simctl launch --console-pty "$id" $APP --demo > "$OUT/app.log" 2>&1 &
  for i in $(seq -w 1 45); do sleep 1.5; xcrun simctl io "$id" screenshot "$OUT/$i.png" >/dev/null 2>&1; done
  sips -Z 1000 "$OUT"/*.png >/dev/null
  xcrun simctl spawn "$id" launchctl list | grep -q $APP || { echo "앱이 중간에 꺼졌어요"; return 1; }
}

step "글꼴" fonts || exit 11
step "아이콘과 테스트 그림" drawings || exit 12
step "자산 저장" keep_assets || echo "자산을 저장소에 넣지 못했어요(빌드는 계속해요)"
swift test > "$OUT/test.log" 2>&1 || { tail -40 "$OUT/test.log"; exit 13; }
step "앱 빌드" build || exit 14
step "화면" screens || exit 15
