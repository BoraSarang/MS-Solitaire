# PLAN v0.5 — 매일이 다른 느낌 (macos)

> 작성 2026-11-22 · 상태: 승인됨(사용자 선택 v0.5) · 범위: 오늘의 보물 · 오늘의 임무 · 오늘의 변형
> 이전: v0.4.7 (PR #4 `bad5ead`) · 다음: v0.6 주간 콘텐츠

## 1. 목표

지금 일일 콘텐츠는 매일 **같은 형식**(승리 + 점수 + 시간/이동/무취소)이라 판만 바뀐다.
v0.5는 판 위에 **세 가지 다른 목표 층**을 얹어, 같은 5게임을 해도 날마다 플레이 방식이 달라지게 한다.

| 층 | 이름 | 플레이어가 하는 일 | 보상 |
|---|---|---|---|
| 찾기 | **오늘의 보물** | 게임·날짜마다 금테 카드 3장을 파운데이션/제거로 없앤다 | 3/3마다 별 1 (하루 최대 5) |
| 하기 | **오늘의 임무** | 판이 아니라 행동 목표 3개를 채운다 | 모두 완료 시 별 1 (하루 1) |
| 규칙 | **오늘의 변형** | 오늘의 도전에 붙는 제한(취소 금지·힌트 금지·시간 제한)을 지킨다 | 달성 시 별 1 (하루 1) |

별 상한: 기존 18 + 보물 5 + 임무 1 + 변형 1 = **25/일**.
`별 클럽` 임계값은 그대로 두고, 하루 상한만 18 → 25로 표시를 바꾼다.

## 2. 범위

### 포함
- `TreasureHunt` 모델: 날짜·게임·옵션 → 금테 카드 3장(중복 없는 랭크 우선)
- `MissionPlan`/`MissionDay` 모델: 날짜 시드 → 임무 3개, 진행 카운터
- `DailyTwist` 모델: 날짜 시드 → 변형 1개
- `DailyState` 확장: `treasures`, `twists`, `missions`, `missionRewardDays` (모두 optional 디코드)
- `GameController` 훅: 시작/이동/승리/패배/실행 취소/힌트
- UI: `DailyView` 임무 카드 + 보물 칩 + 변형 배지, 상단 바 보물 칩, 카드 금테, 결과 패널 보너스 표시
- 문자열 en/ko, 자체 검사, PNG, 문서

### 제외 (v0.6+)
- 주간 원정대·주간 보스·시즌 트랙
- 카드 앨범·퍼즐 랩·새 게임(Golf/Yukon)
- 온라인 순위·계정 (로컬 전용 유지)
- 스토어 배포 (금지)

## 3. 데이터 모델

### 3.1 오늘의 보물
```swift
struct TreasureKey: Codable, Hashable, Sendable { let suit: Suit; let rank: Rank }

struct TreasureHunt: Equatable, Sendable {
    let day: String
    let kind: GameKind
    let keys: [TreasureKey]        // 정확히 3
    static func make(day:kind:options:) -> TreasureHunt
    func collectedCount(in game: BaseGame) -> Int
}
```
- 후보: 게임 옵션의 실제 덱 무늬(스파이더 1무늬=스페이드, 2무늬=스페이드·하트, 4무늬=전체) × 13랭크.
- 시드: `DailyClock.seed("treasure|\(day)|\(kind.rawValue)|\(suits)")`.
- 3장은 **서로 다른 랭크**를 우선. 부족하면 남은 후보로 채운다.
- 수집 판정: ① 파운데이션에 그 카드가 있거나 ② 판 어디에도 그 카드가 없으면(제거) 수집.
  - 클론다이크·프리셀: 파운데이션 도달.
  - 스파이더: 완성 세트가 파운데이션으로 이동.
  - 피라미드·트라이픽스: 짝/연속 제거로 판에서 사라짐.
- 별 기록: 3/3을 모으면(승리 여부와 무관) `dailyState.treasures["day|kind"] = true`.
  - 자유 플레이도 오늘 날짜로 기록(하루 게임당 1회). 일일·연습·과거 날짜도 해당 날짜 키로 기록.
  - 재도전으로 중복 별을 만들 수 없다(키가 하루·게임당 1개).

### 3.2 오늘의 임무
```swift
enum MissionKind: String, Codable, CaseIterable { case wins2, clean1, noHint1, plays3,
                                                        score2000, daily1, event1,
                                                        treasure1, twist1 }
struct Mission: Identifiable, Equatable, Sendable { let kind: MissionKind; let target: Int }
struct MissionPlan: Equatable, Sendable {
    let day: String; let missions: [Mission]   // 정확히 3, 중복 없음
    static func make(day:) -> MissionPlan
}
struct MissionDay: Codable, Equatable, Sendable {
    var finished = 0, wins = 0, cleanWins = 0, noHintWins = 0, score = 0
}
```
- 매일 코어 1개(`wins2`/`plays3`/`score2000`) + 보조 2개(`clean1`/`noHint1`/`daily1`/`event1`/`treasure1`/`twist1`)를 날짜 시드로 고른다.
- 진행도는 저장 카운터 + `DailyState`에서 계산한다.
  - `daily1`: 오늘 일일 결과 중 승리 수
  - `event1`: 오늘 이벤트 승리
  - `treasure1`: 오늘 보물 완성 세트 수
  - `twist1`: 오늘 변형 달성
- 세 임무 모두 목표 도달 시 `missionRewardDays.insert(today)`, 별 1, 토스트 1회.
- 임무는 **오늘만** 계산한다. 과거 날짜 도전의 승리는 `wins`/`score` 카운터에는 들어가지만 `daily1`에는 들어가지 않는다.

### 3.3 오늘의 변형
```swift
enum DailyTwist: String, Codable, Sendable {
    case noUndo, noHint, timeLimit, cleanSheet
    static func make(day:) -> DailyTwist
    func isMet(won:elapsed:usedUndo:usedHint:) -> Bool
    var titleKey: String
    var detailKey: String
}
```
- **오늘의 도전(일일)에만** 적용한다. 이벤트·컬렉션·자유 플레이는 제외.
- `noUndo`: 진행 중 실행 취소 버튼 비활성 + 호출 시 안내.
- `noHint`: 힌트 버튼 비활성 + 호출 시 안내.
- `timeLimit`: 12분. 초과 시 `game.status = .lost`로 패배 처리.
- `cleanSheet`: 제한은 없지만 취소·힌트를 쓰면 달성 실패.
- 달성 + 승리 + 순위전이면 `dailyState.twists[day] = true` (하루 1별).

### 3.4 저장
`daily.json`의 `DailyState`에 필드를 추가한다. 기존 파일은 없으면 기본값으로 읽는다.
```swift
var treasures: [String: Bool] = [:]          // "day|kind"
var twists: [String: Bool] = [:]             // "day"
var missions: [String: MissionDay] = [:]     // "day"
var missionRewardDays: Set<String> = []      // "day"
```
- `dailyStars(on:)` = 게임 결과 + 이벤트 + 보물 + 변형 + 임무 보상.
- `totalStars` = 전체 일일/이벤트 + `treasures.count` + `twists.count` + `missionRewardDays.count`.
- `DailyDaySummary.stars`도 같은 계산을 쓴다.

## 4. 화면

### 4.1 상단 바
- 일일 칩 오른쪽에 **보물 칩**: `◇ 1/3` (3/3이면 금색 `◆ 3/3`, 수령 완료면 체크).
- 표시 조건: 자유 플레이 또는 일일 도전 중. 이벤트·컬렉션에서는 숨긴다.
- 변형이 있으면 도전 배너에 `변형 · 취소 금지` 칩을 추가한다.

### 4.2 오늘의 도전 시트
- 머리말: 날짜 옆에 변형 배지(`오늘의 변형 · 힌트 금지`).
- 이벤트 카드 아래 **오늘의 임무** 카드: 3개 미니 타일(아이콘·제목·`2/3` 진행 막대·별 보상).
- 게임 행: 목표 칩 옆에 보물 칩 `◇ 3` (완료 시 금색 `◆ 3/3`).
- 하단에 `보물·임무·변형은 오늘 날짜에만 별에 반영됩니다` 1줄.
- 시트 높이 660 → 700 (임무 카드 공간).

### 4.3 카드·결과
- 금테 카드는 앞면일 때 금색 2px 테두리 + 왼쪽 아래 작은 별. 카드 뒷면은 표시하지 않는다(정보 은닉 유지).
- 결과 패널의 도전 요약에 `보물 3/3`·`변형 달성` 칩을 추가한다.
- 보물 3/3·임무 완료·변형 달성은 기존 상태 문구로 1회 알린다.

## 5. 검증

- `swift test` 기존 29/29 유지.
- `--selftest` 신규:
  - 보물: 날짜·게임 고정, 3장·랭크 중복 없음, 스파이더 무늬 제한, 수집 판정(파운데이션/제거), 별 합산.
  - 임무: 3개·중복 없음, 날짜 고정, 진행 계산, 완료 시 별 1회, `dailyStars` 반영.
  - 변형: 날짜 고정, `isMet` 4종, 실행 취소/힌트 차단, 시간 초과 패배.
  - 저장: 새 필드가 없는 기존 `daily.json` 디코드, 라운드트립.
  - i18n: en/ko 키 집합 동일(기존 검사).
- `--shots`: `daily-ko`/`daily-en`에 임무·보물·변형이 보이게 샘플 데이터 추가, `daily-treasure-ko`(금테 카드 3장) 추가.
- `--bench`: 보드 렌더 경로 변화 없음(카드 테두리 1회 추가). 60fps 예산 확인.
- DoD: 문서(PLAN/TODO/CHANGELOG/README/DESIGN), `build.sh` 0.5.0(12), 패키징.

## 6. 리스크·롤백

| 리스크 | 대응 |
|---|---|
| 별 인플레이션 | 보물 하루 5·임무 1·변형 1로 상한 고정. 컬렉션 별은 그대로 |
| 금테 카드가 안 보이는 판 | 시작부터 앞면인 카드 위주로 후보를 고르지 않고, 3장 모두 판에 존재하는 카드로 고른다. 뒷면은 뒤집히면 표시 |
| 스파이더 1무늬에 없는 무늬 선택 | 옵션의 실제 무늬만 후보로 사용 |
| 기존 저장 파일 호환 | 모든 신규 필드 optional 디코드 + 기본값 |
| 임무 파밍(재시작 반복) | `finished` 기준으로 계산. 재시작은 카운트하지 않음 |
| 변형 시간 제한이 과도 | 12분, 일일에서만, 실패해도 다른 게임은 계속 가능 |
| 롤백 | v0.4.7 태그/커밋 `bad5ead`로 revert. `daily.json`은 신규 키를 무시하므로 구버전 실행 가능 |

## 7. 작업 목록

- [ ] **T-029 보물 모델·판정** — `DailyExtras.swift`, `DailyState` 확장, 컨트롤러 수집·기록
- [ ] **T-030 보물 UI** — 금테 카드, 상단 칩, 게임 행 칩, 결과 칩
- [ ] **T-031 임무 모델·카운터** — `MissionPlan`, `MissionDay`, 시작/종료 훅, 자동 수령
- [ ] **T-032 임무 UI** — 시트 임무 카드, 진행 막대, 토스트
- [ ] **T-033 변형 모델·적용** — `DailyTwist`, 취소/힌트 차단, 시간 초과, 배지
- [ ] **T-034 검증·문서·패키징** — selftest·shots·bench, CHANGELOG/README/DESIGN/TODO, 0.5.0(12)

## 8. v0.6 / v0.7 로드맵 (참고)

- **v0.6 주간**: 주간 원정대(5게임 릴레이·목숨 2) + 주간 보스/상자 + 월간 시즌 트랙.
  `WeeklyRunState`·`SeasonState`, `ActiveChallenge.mode` 확장, `weekly.json`/`season.json`.
- **v0.7 수집·퍼즐**: 카드 앨범 4종×13장 + par 퍼즐 랩(기존 `Solvability` 활용) + 게임별 랭크/퍼펙트.
  `AlbumState`·`PuzzleState`, 앨범 그리드 UI, `--audit-puzzles`.
- **v0.8 새 판**: Golf/Yukon 규칙·레이아웃·일일/컬렉션 카탈로그 확장.
