# PLAN v0.1 — MS-Solitaire: 5게임 네이티브 (macOS)

> 생성일: 2026-11-04 · 플랫폼: macos · 작업 크기: L
> 지원 언어: en(기본) + ko — `Resources/en.lproj/Localizable.strings`, `Resources/ko.lproj/Localizable.strings`

## 1. 목표
Microsoft Solitaire Collection과 **같은 규칙**으로 클론다이크·프리셀·스파이더·피라미드·트라이픽스 5게임을 플레이할 수 있는 macOS 앱을 새로 만든다.

## 2. 범위
- Klondike: 7열, 1장/3장 넘기기, 무제한 재순환, 표준 점수, 4 파운데이션
- FreeCell: 8열, 프리셀 4칸, 슈퍼무브, 4 파운데이션
- Spider: 10열, 1·2·4무늬, 5회 스톡 배분, 같은 무늬 K→A 세트 제거(+100), 500점 시작
- Pyramid: 28장 피라미드, 합 13 짝/King 단독, 스톡 3패스(2회 재순환), 줄 클리어 보너스
- TriPeaks: 3봉우리 28장(3·6·9·10), 스톡 23장 + 웨이스트 1장, 1패스, K-A 연결, 연속 제거 점수·봉우리 보너스
- 공통: 실행 취소, 힌트, 자동 이동(더블클릭), 드래그(클론다이크·프리셀·스파이더), 통계, 설정(테마·뒷면·난이도·언어), 이어하기, 우승 화면

## 3. 문서 위치
- PLAN: 본 문서
- TODO: `docs/TODO.md` (T-001~)
- DESIGN: `docs/DESIGN.md`
- API: 해당 없음 (`docs/api/README.md`)

## 4. 성능 예산
- 60fps · 다시 그리기 ≤60ms · 메모리 ≤300MB · Cold Start ≤1.5s (`rules/budgets.json` game)
- 스파이더 104장이 최악 조건. 카드는 그림자 없이 평면으로 그린다.

## 5. 에러 코드
- `E-MACOS-STORE-0001` 저장 실패 · `E-MACOS-STORE-0002` 불러오기 실패 · `E-MACOS-GAME-0001` 잘못된 배분
- 사용자 문구는 `Resources/{en,ko}.lproj/Localizable.strings`에 함께 추가한다.

## 6. 빌드 & 검증 계획
- `./build.sh test` — 게임별 규칙 단위 테스트
- `./build.sh selftest` — 창 없이 화면·상태 검사(배분 장수, 이동, 저장 왕복, 5게임 레이아웃)
- `./build.sh build` — SwiftPM 빌드
- `./build.sh package` — `~/Applications/MS-Solitaire.app` (사용자 확인 후)
- 시각 확인: 사용자 승인 후 실제 창 캡처 1회(5게임 × 테마 3조합은 `--shots`로 대체)

## 7. 구조
```
MS-Solitaire/
  Package.swift
  build.sh
  Sources/MSolitaireKit/   ← 규칙 엔진(창 없이 테스트)
    Card.swift GameCore.swift Klondike.swift FreeCell.swift Spider.swift
    Pyramid.swift TriPeaks.swift MakeGame.swift
  Sources/MSolitaire/      ← SwiftUI 앱
    MSolitaireApp.swift GameController.swift Theme.swift CardArt.swift Localization.swift
    BoardLayout.swift BoardView.swift RootView.swift SettingsView.swift StatsView.swift
    HelpView.swift SelfTest.swift Resources/{en,ko}.lproj/Localizable.strings
  Tests/MSolitaireKitTests/CoreTests.swift
  docs/
```

## 8. 위험·대응
- 규칙 차이(Pyramid 패스 수, TriPeaks K-A 연결) → 문서에 근거를 남기고 테스트로 고정한다(3패스, 연결 허용).
- 카드 104장 렌더 성능 → Canvas 1개 + 보이는 카드만 그리기, 그림자 제거.
- 새 프로젝트 번들 ID 충돌 → `com.borasarang.MS-Solitaire` 고유 ID 사용.
- 패키징은 `~/Applications/MS-Solitaire.app`를 덮어쓴다 → 실행 중이면 먼저 알린다.

## 9. 완료 정의(DoD)
- [x] 5게임 배분·이동·점수·승패 규칙이 단위 테스트로 고정됨 — `swift test` 27/27
- [x] 5게임 모두 실제로 한 판을 끝까지 진행할 수 있음(자동 완성 포함)
- [x] 실행 취소·힌트·새 게임·게임 전환·설정·통계·이어하기 동작
- [x] `swift test` 전부 통과 · `--selftest` 76/76 통과 · 빌드 성공(경고 0)
- [x] en/ko 문자열 키 누락 0 · README 두 언어 · AGENTS.local·DESIGN·TODO·CHANGELOG·세션 로그 갱신
- [x] `~/Applications/MS-Solitaire.app` 패키징 (사용자 요청에 따라 자율 진행)

## 10. 결과
- (2026-11-04) v0.1.0 완료. 5게임 엔진 + 앱 셸 + en/ko + 아이콘 + 패키징.
  - 규칙 테스트 27/27, 화면·상태 자체 검사 76/76, 시각 확인 PNG 19장.
  - 설치: `~/Applications/MS-Solitaire.app` (2.9MB, ad-hoc 서명).
  - 데이터: `~/Library/Application Support/MS-Solitaire/` · 로그: `~/Library/Logs/MS-Solitaire.log`.
  - 남은 일: 실제 플레이 피드백, 애니메이션·사운드·줌은 v0.2.
