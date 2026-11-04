# AGENTS.local.md — MS-Solitaire
> 위치: /Users/lee/Documents/Apps/MS-Solitaire/AGENTS.local.md
> 공통 가이드(~/.config/opencode/AGENTS.md, rules/*)는 재작성하지 않는다. 이 프로젝트에서 **달라지는 것만** 기록한다.

## 1. 프로젝트 정보
- **프로젝트명**: MS-Solitaire
- **플랫폼**: macos (game) — `rules/platforms/AGENTS.macos.md` 적용
- **기술 스택**: Swift 6 + SwiftUI `Canvas` + SwiftPM (Xcode 프로젝트 없음, 외부 런타임 의존 없음)
- **선정 이유**: 기존 P-Solitaire 네이티브 자산과 같은 도구·검증 방식(창 없이 테스트)을 쓰면서 5게임을 한 엔진으로 묶기 위해
- **design_profile**: **custom** — Microsoft Solitaire Collection을 참고한 클래식 탁자·카드 룩. 토큰은 `docs/DESIGN.md`·`Sources/MSolitaire/Theme.swift`
- **지원 언어**: en(기본) + ko — 앱 UI·README 모두 동일 (`rules/i18n.md`). 시스템 로케일을 따르고 설정에서 전환
- **작업 모드 기본값**: 정식

## 2. 번들 ID / 앱 이름
- macOS bundleIdentifier: `com.borasarang.MS-Solitaire`
- 앱 이름·실행 파일: `MS-Solitaire` · 설치 위치 `~/Applications/MS-Solitaire.app`
- 설정·전적: `~/Library/Application Support/MS-Solitaire/settings.json` · `stats.json` · `save.json`
- 로그: `~/Library/Logs/MS-Solitaire.log`

## 3. 성능 예산 Override
- budgets.json `game` 기본값: 목표 60fps · 다시 그리기 **60ms 이하** · 메모리 **≤300MB** · Cold Start ≤1.5s
- 카드 104장(스파이더) + 그림자 없는 평면 카드로 그린다. 예산 초과 시 WARN + `docs/TODO.md` ③에 기록

## 4. 프로젝트 특화 규칙
- **규칙은 Kit에만**: 카드·배분·이동·점수·힌트는 `Sources/MSolitaireKit`. 앱 타깃은 그리기·입력·메뉴·저장만.
- **5게임**: Klondike(1/3장) · FreeCell · Spider(1/2/4무늬) · Pyramid(3패스) · TriPeaks(1패스, K-A 연결)
  - 규칙 기준: Microsoft Solitaire Collection. 세부는 `docs/DESIGN.md` §3.
- **좌표계**: 배치·히트테스트·드래그는 1x 논리 좌표. 배율은 렌더 경계에서만.
- **카드 식별**: `Card.id`(덱에서 고유). 스파이더 중복 카드는 id로 구분하고 규칙 비교는 `(suit, rank)`.
- **저장**: `GameController`를 거쳐 JSON atomic write. 저장 파일은 앱 전용 경로만 사용한다.
- **검증 추가**: 규칙 변경 시 `swift test`, 화면·상태는 `--selftest`, 시각은 `--shots` 중 해당 검증을 함께 추가한다.
- **파괴적 동작**: 진행 중인 판에서 새 게임·게임 전환 시 확인을 받는다.
- **UI 문구**: 하드코딩 금지, `Resources/{en,ko}.lproj/Localizable.strings`만 사용.

## 5. 빌드·검증
```sh
./build.sh test      # swift test (규칙) — 창 없이
./build.sh selftest  # swift run MS-Solitaire --selftest (화면·상태, 창 없이)
./build.sh bench     # 레이아웃·렌더·인코딩 시간 (창 없이)
./build.sh build     # 디버그 빌드
./build.sh package   # 릴리스 빌드 → ~/Applications/MS-Solitaire.app (덮어씀)
./build.sh run       # 설치본 실행 (포커스를 가져온다 — 사용자 확인 후)
```
- 창을 띄우지 않는 검증을 우선한다. 실제 창 캡처는 사용자 승인 후 `open -g` + `screencapture -l <창ID>`.
- `~/Applications/MS-Solitaire.app` 패키징은 기존 앱을 덮어쓰므로 실행 중이면 먼저 알린다.

## 6. 디자인 토큰
- 색·폰트·간격·카드 크기·게임별 배치는 `docs/DESIGN.md` + `Sources/MSolitaire/Theme.swift`.
- 기본 창 1080×760 · 카드 80×112 · 간격 14 · 여백 24 · 상단 바 52 · 하단 바 56.
- 배경 3종(클래식 초록·파란 탁자·어두운 탁자) × 카드 뒷면 3종(푸른 격자·붉은 햇살·청록 물방울).
