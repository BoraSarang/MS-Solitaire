# PLAN v0.6 — 주간 원정대·시즌 (macos)

> 작성 2026-11-23 · 상태: 승인됨(사용자 선택 v0.6) · 범위: 주간 원정대 · 주간 보스/상자 · 월간 시즌 트랙
> 이전: v0.5.0 (PR #6 `5114d02`) · 다음: v0.7 카드 앨범·퍼즐·랭크

## 1. 목표

v0.5까지 콘텐츠는 **하루** 단위로 끝났다. 오늘의 도전을 다 하면 다음 날까지 기다리는 것 외에 할 일이 없다.
v0.6은 **주·월 단위 목표**를 얹어 며칠에 걸쳐 이어서 할 이유를 만든다.

| 층 | 이름 | 플레이어가 하는 일 | 보상 |
|---|---|---|---|
| 주 | **주간 원정대** | 5게임을 순서대로 잇는 릴레이. 목숨 2개로 5단계 완주 | 단계 승리별 별 1 + 상자 별 1~3 |
| 주 | **주간 보스** | 원정대 마지막 5단계(보스)를 이긴다 | 상자 개봉의 전제 |
| 월 | **시즌 트랙** | 그 달의 일일·주간 별로 XP를 쌓는다 | 6단계, 수령 시 보너스 별 2~6 |

- 주는 **월요일 시작~일요일**이다. 날짜가 바뀌어도 같은 주면 같은 원정대가 이어진다.
- 새 저장 파일 `weekly.json`·`season.json`. 모두 optional 디코드로 기존 파일과 호환한다.
- 별 클럽 총합에 주간(단계+상자)·시즌 보너스 별을 더한다. 하루 상한(25)은 건드리지 않는다.

## 2. 범위

### 포함
- `WeekClock`: 월요일 시작·주 범위 표시·달 키
- `WeeklyPlan`/`WeeklyStage`/`WeeklyRun`/`WeeklyState`
- `SeasonPlan`/`SeasonTier`/`SeasonState`
- `ChallengeMode.weekly`, `ActiveChallenge`/`ChallengeSummary` 주간 필드
- `GameController`: 시작·재시작·다음 단계·기록·상자·시즌 XP/수령·저장/복원
- UI: `JourneyView` 주간·시즌 탭, 상단 바 `모험` 버튼(⌘J), 결과 패널 단계/상자 칩, 도움말
- 문자열 en/ko, 자체 검사, PNG, 문서

### 제외 (v0.7)
- 카드 앨범·퍼즐 랩·게임별 랭크
- 새 게임(Golf/Yukon)
- 온라인 순위·계정, 스토어 배포(금지)

## 3. 데이터 모델

### 3.1 주간 원정대
```swift
enum WeekClock {
    static func start(day: String) -> String      // 그 주 월요일
    static func end(start:) -> String             // 일요일
    static func days(start:) -> [String]          // 7일
}

struct WeeklyStage {
    let index: Int, kind: GameKind
    let seed: UInt64, options: GameOptions
    let goals: [DailyGoal], tier: Int
    var isBoss: Bool { index == WeeklyPlan.stageCount - 1 }
}

struct WeeklyPlan {
    static let stageCount = 5
    static let startingLives = 2
    let weekStart: String
    let stages: [WeeklyStage]
    static func make(weekStart:) -> WeeklyPlan
}

struct WeeklyRun: Codable {
    var weekStart: String
    var stage = 0
    var lives = 2
    var results: [Int: DailyResult]
    var completed = false, failed = false
    var chestStars = 0
}

struct WeeklyState: Codable {
    var runs: [String: WeeklyRun]     // 키: 주 시작일
}
```
- **게임 순서**: 주 시작일의 주 순번(`dayOrdinal / 7`)으로 5게임을 회전한다. 같은 주는 항상 같은 순서.
- **판 시드**: 컬렉션 감사에서 승리가 검증된 `game.<kind>#<pick>` 도전의 시드·옵션을 그대로 쓴다.
  `pick = seed("weekly|<weekStart>|<index>") % 8`. 검증 시드가 없으면 날짜 시드로 대체한다.
- **목표**: `GoalTuning.make(kind:seed:tier:)`. tier는 `min(3, (index+1)/2 + 보스 1)`.
  표시 난이도는 목표 tier와 실제 판 옵션(넘기기·무늬) 중 높은 쪽.
- **진행**: 이기면 `stage += 1`, 지면 `lives -= 1`. 목숨 0이면 `failed`.
  5단계를 모두 이기면 `completed = true`, `chestStars = 1 + max(0, lives)` (1~3).
- **다시 시작**: 실패한 주만 1단계·목숨 2로 되돌리고 결과를 비운다. 완주한 주는 되돌리지 않는다.
- **별**: `stars = 이긴 단계 수 + chestStars`. `totalStars`는 모든 주의 합.

### 3.2 시즌 트랙
```swift
struct SeasonTier { let index, xp, stars: Int }
enum SeasonPlan {
    static let tiers: [SeasonTier] = [
        .init(index: 0, xp: 40,  stars: 2),
        .init(index: 1, xp: 100, stars: 3),
        .init(index: 2, xp: 180, stars: 3),
        .init(index: 3, xp: 280, stars: 4),
        .init(index: 4, xp: 400, stars: 5),
        .init(index: 5, xp: 550, stars: 6),
    ]
    static func reached(_ xp: Int) -> Int
}

struct SeasonState: Codable {
    var claimed: [String: Set<Int>]   // "yyyy-MM-01" → 수령한 tier
}
```
- **XP** = 그 달 일일·이벤트 별 합(`dailyState.dailyStars`) + 그 달에 시작한 주의 주간 별.
  달을 걸친 주는 **주 시작일의 달**로 센다.
- **수령**: tier별 한 번. 달이 바뀌면 새로 수령할 수 있다(과거 달 기록은 유지).
- 보너스 별은 `SeasonState.totalStars`로 별 클럽 합계에 더한다.

### 3.3 저장·복원
- `weekly.json`(`WeeklyState`), `season.json`(`SeasonState`).
- `restoreProgress`에 `weekly:`·`season:` 인자를 추가해 `--shots`·검사에서 상태를 주입한다.
- 진행 중 주간 단계는 기존 `save.json`의 `challenge`(mode `.weekly`, id `"<weekStart>#<stage>"`)로 복원한다.

## 4. 화면

### 4.1 모험 시트 (`JourneyView`)
- 상단 바 `모험` 버튼 · 메뉴 `모험`(⌘J) · 도움말. 4탭(주간·시즌·앨범·퍼즐) 중 v0.6은 주간·시즌을 채운다.
- 폭 800, 탭별 높이(주간 580·시즌 620). ScrollView 없이 고정 배치해 오프스크린 캡처에서도 전체가 보인다.
- **주간 탭**: 주 범위·상태(시작 전/진행/실패/완주)·목숨·별·상자 칩, 5단계 행(게임·난이도·목표·별).
  주 버튼은 `시작`/`다음 단계`/`단계 재도전`/`주 다시 시작`, 완주 시 상자 결과.
- **시즌 탭**: 이번 달 XP·진행 막대·수령 수, 6단계 행(XP·보너스 별·받기/수령함/잠김).
- 시트는 `controller.openJourney(tab)`로 열고, 도전 시작 시 닫는다.

### 4.2 결과 패널
- 주간: `단계 n/5`·`상자 +n★` 칩, 주 버튼은 `다음 단계`(완주/실패면 `모험으로`).
- 퍼즐(v0.7): `기준` 칩과 `퍼즐 랩으로` 복귀.

## 5. 검증

- `swift test` 29/29 유지.
- `--selftest` 신규:
  - 주: 월요일 시작·7일·같은 주 고정, 5단계·게임 중복 없음·검증 시드 사용, tier/보스.
  - 진행: 승리 → 다음 단계, 패배 → 목숨 감소·0이면 실패, 완주 상자 1~3, 완주 주 재시작 불가.
  - 시즌: XP 합산(일일+주간, 달 경계), 수령 1회·월별 독립·보너스 별 합.
  - 저장: 신규 파일 없는 상태 디코드, 라운드트립, `totalStars` 합산.
- `--shots`: 주간(진행 2단계)·시즌(1단계 수령) 표본, en/ko.
- `--bench`: 보드 렌더 경로 변화 없음.
- DoD: PLAN/DESIGN/TODO/CHANGELOG/README, `build.sh` 버전, 패키징.

## 6. 리스크·롤백

| 리스크 | 대응 |
|---|---|
| 풀 수 없는 주간 판 | 컬렉션 감사에서 승리가 검증된 시드만 사용 |
| 목숨 2개가 과도 | 단계별 재도전 자유(실패 시에만 목숨 감소), 주 다시 시작 제공 |
| 주간 별 인플레이션 | 주 최대 8별(단계 5 + 상자 3). 하루 상한과 별 클럽 임계값 유지 |
| 달 경계 주 | 주 시작일의 달로만 계산해 중복 집계 방지 |
| 기존 저장 호환 | 신규 파일 없음/필드 누락 시 기본값 |
| 롤백 | v0.5.0 `36dc068`로 revert. 신규 파일은 구버전이 읽지 않는다 |

## 7. 작업 목록

- [x] **T-035 주 모델** — `WeekClock`, `WeeklyPlan/Stage/Run/State`, 검증 시드
- [x] **T-036 주 진행·보상** — 목숨·실패·완주·상자·재시작
- [x] **T-037 시즌 모델** — `SeasonPlan/State`, XP·수령
- [x] **T-038 컨트롤러·저장** — `.weekly` 분기, `weekly.json`/`season.json`, 복원
- [x] **T-039 UI** — `JourneyView` 주간·시즌, 모험 버튼(⌘J), 결과 칩, 도움말
- [x] **T-040 검증·문서** — selftest·shots·bench, PLAN/DESIGN/TODO/CHANGELOG/README
