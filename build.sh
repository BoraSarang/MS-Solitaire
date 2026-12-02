#!/bin/sh
# build.sh — MS-Solitaire: 검사 · PNG 렌더 · 앱 번들 조립.
#
#   ./build.sh test       규칙 테스트(swift test) + 화면·상태 자체 검사
#   ./build.sh selftest   화면·상태 자체 검사만
#   ./build.sh bench      레이아웃·렌더·저장 인코딩 시간 측정(창 없이)
#   ./build.sh build      디버그 빌드
#   ./build.sh shots [폴더]  게임·테마별 PNG를 창 없이 저장
#   ./build.sh package    릴리스 빌드 → ~/Applications/MS-Solitaire.app
#   ./build.sh run        설치된 앱 실행(창이 뜬다 — 사용자 확인 뒤에만)
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
cd "$HERE" || exit 1

APP_NAME="MS-Solitaire"
APP_ID="com.borasarang.MS-Solitaire"
APP_VERSION="0.7.17"
APP_BUILD="30"
APP_DEST="$HOME/Applications/$APP_NAME.app"
SHOTS_DIR="$HERE/shots"

usage() {
    echo "사용법: ./build.sh {test|selftest|bench|build|shots|package|run} [폴더]" >&2
    exit 2
}

do_test() {
    swift test
    swift run "$APP_NAME" --selftest
}

do_selftest() {
    swift run "$APP_NAME" --selftest
}

do_bench() {
    swift run "$APP_NAME" --bench
}

do_build() {
    swift build
}

do_shots() {
    dir=${1:-$SHOTS_DIR}
    mkdir -p "$dir"
    swift run "$APP_NAME" --shots "$dir"
    echo "[SHOTS] $dir"
}

do_package() {
    swift build -c release --product "$APP_NAME"
    bin=$(swift build -c release --product "$APP_NAME" --show-bin-path)
    if [ ! -x "$bin/$APP_NAME" ]; then
        echo "[PACKAGE] 실행 파일을 찾지 못했습니다: $bin/$APP_NAME" >&2
        exit 1
    fi
    if pgrep -f "$APP_DEST/Contents/MacOS/$APP_NAME" >/dev/null 2>&1; then
        echo "[PACKAGE] $APP_NAME 이(가) 실행 중입니다. 종료한 뒤 다시 실행하세요." >&2
        exit 1
    fi

    rm -rf "$APP_DEST"
    mkdir -p "$APP_DEST/Contents/MacOS" "$APP_DEST/Contents/Resources"
    cp "$bin/$APP_NAME" "$APP_DEST/Contents/MacOS/$APP_NAME"

    # SwiftPM 리소스 번들(문자열·lproj)을 앱 번들 안으로 복사한다.
    for bundle in "$bin"/*.bundle; do
        [ -d "$bundle" ] || continue
        cp -R "$bundle" "$APP_DEST/Contents/Resources/"
    done

    if [ -f "$HERE/AppIcon.icns" ]; then
        cp "$HERE/AppIcon.icns" "$APP_DEST/Contents/Resources/AppIcon.icns"
    fi

    cat > "$APP_DEST/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key>
	<string>$APP_NAME</string>
	<key>CFBundleDisplayName</key>
	<string>$APP_NAME</string>
	<key>CFBundleIdentifier</key>
	<string>$APP_ID</string>
	<key>CFBundleExecutable</key>
	<string>$APP_NAME</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>$APP_VERSION</string>
	<key>CFBundleVersion</key>
	<string>$APP_BUILD</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleLocalizations</key>
	<array>
		<string>en</string>
		<string>ko</string>
	</array>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>LSApplicationCategoryType</key>
	<string>public.app-category.card-games</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>LSMultipleInstancesProhibited</key>
	<true/>
	<key>NSHumanReadableCopyright</key>
	<string>Personal local game · Swift + SwiftUI · No network access</string>
</dict>
</plist>
PLIST

    codesign --force --sign - "$APP_DEST" >/dev/null 2>&1 || true
    codesign --verify --strict "$APP_DEST" || echo "[PACKAGE] 서명 확인 실패(그래도 실행은 됩니다)" >&2

    size=$(du -sh "$APP_DEST" | cut -f1)
    echo "[PACKAGE] $APP_DEST ($size)"
    echo "[PACKAGE] 버전 $APP_VERSION($APP_BUILD) · 실행 파일 $(ls -lh "$APP_DEST/Contents/MacOS/$APP_NAME" | awk '{print $5}')"
}

do_run() {
    if [ ! -d "$APP_DEST" ]; then
        echo "[RUN] 먼저 ./build.sh package 를 실행하세요." >&2
        exit 1
    fi
    open "$APP_DEST"
    echo "[RUN] $APP_DEST 실행"
}

[ $# -ge 1 ] || usage
cmd=$1
shift

case "$cmd" in
    test)     do_test ;;
    selftest) do_selftest ;;
    bench)    do_bench ;;
    build)    do_build ;;
    shots)    do_shots "$@" ;;
    package)  do_package ;;
    run)      do_run ;;
    *)        usage ;;
esac
