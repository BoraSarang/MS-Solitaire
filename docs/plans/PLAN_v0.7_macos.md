# PLAN v0.7 — 카드 앨범·퍼즐 랩·게임별 랭크 (macos)

> 작성 2026-11-23 · 상태: 승인됨(사용자 선택 v0.7) · 범위: 카드 앨범 · par 퍼즐 · 게임별 랭크
> 이전: v0.6 주간·시즌 · 다음: v0.8 새 판(Golf/Yukon)

## 1. 목표

v0.6이 **언제 다시 올지**를 만들었다면, v0.7은 **무엇을 모을지**를 만든다.

| 층 | 이름 | 플레이어가 하는 일 | 보상 |
|---|---|---|---|
| 수집 | **카드 앨범** | 이길 때마다 52장 중 한 장을 모은다 | 무늬 완성 별 1, 전체 완성 별 3 |
| 도전 | **퍼즐 랩** | 게임마다 고정 판 3개를 기준 이동 수 안에, 힌트 없이 이긴다 | 별 0~3, 최고 기록 유지 |
| 표시 | **게임별 랭크** | 게임별 누적 승리 수 | 6단계 랭크(새내기~전설) |

- 새 저장 파일 `album.json`·`puzzles.json`. 모두 optional 디코드.
- 앨범·퍼즐 별도 별 클럽 총합에 더한다.

## 2. 범위

### 포함
- `AlbumCard`/`AlbumCatalog`/`AlbumState`
- `PuzzleDef`/`PuzzleCatalog`/`PuzzleState`
- `GameRank`
- `ChallengeMode.puzzle`, `ActiveChallenge`/`ChallengeSummary` 퍼즐 필드
- `GameController`: 승리 시 앨범 해금, 퍼즐 시작·기록·복귀, 저장/복원
- UI: `JourneyView` 앨범·퍼즐 탭, 결과 패널 앨범 카드/기준 칩, 통계 랭크 열
- 문자열 en/ko, 자체 검사, PNG, 문서

### 제외
- 새 게임(Golf/Yukon, v0.8)
- 앨범 카드 교환·중복 카드 경제
- 온라인 순위·계정, 스토어 배포(금지)

## 3. 데이터 모델

### 3.1 카드 앨범
```swift
struct AlbumCard: Codable, Hashable, Identifiable {
    let suit: Suit, rank: Rank
    var id: String { "\(suit.rawValue)|\(rank.rawValue)" }
}

enum AlbumCatalog {
    static let total = 52, perSuit = 13
    static let order: [AlbumCard]      // seed("album-order|v1") 고정 셔플
}

struct AlbumState: Codable {
    var cards: Set<String> = []
    var rewardedSuits: Set<String> = []
    mutating func unlockNext() -> AlbumCard?
    var stars: Int                      // 완성 무늬 + (52장 완성 시 3)
}
```
- **해금**: 모든 승리(자유 플레이·일일·이벤트·컬렉션·주간·퍼즐)에서 `unlockNext()` 1장.
  이미 52장이면 아무 일도 하지 않는다.
- **순서**: `album-order|v1` 시드로 섞은 고정 목록. 같은 실행·다른 기기에서도 동일한 순서.
- **보상**: 한 무늬 13장을 모두 모으면 별 1(무늬당 1회), 52장 전체면 별 3.
  보상은 `rewardedSuits`로 한 번만 지급하고, 전체 완성은 `complete`에서 파생한다.
- **UI**: 무늬별 13장 그리드. 모은 카드는 앞면(랭크·무늬), 못 모은 카드는 어두운 뒷면 + 자물쇠.
  무늬 완성 시 `무늬 완성` 칩. 상단에 `n/52장`·앨범 별.

### 3.2 퍼즐 랩
```swift
struct PuzzleDef: Identifiable {
    let id: String            // "puzzle.<kind>#<n>"
    let kind: GameKind
    let seed: UInt64, options: GameOptions
    let parMoves: Int, tier: Int, number: Int
    var goals: [DailyGoal]    // 승리 + 기준 이동 수 + 힌트 없이
}

enum PuzzleCatalog {
    static let perGame = 3    // 총 15
    static let all: [PuzzleDef]
}

struct PuzzleState: Codable {
    var results: [String: DailyResult]
    mutating func record(puzzleID:result:)   // 별 → 승리 → 이동 수 → 점수
}
```
- **판**: 게임마다 컬렉션 감사의 검증 시드 `game.<kind>#0~2`를 그대로 쓴다. 풀 수 없는 판이 나오지 않는다.
- **기준 이동 수**: 클론다이크 100·95·90, 프리셀 90·85·80, 스파이더 190·200·180,
  피라미드 30·28·26, 트라이픽스 80·74·68.
- **별**: 승리 1 + 기준 이동 수 달성 1 + 힌트 없이 1 = 최대 3.
  두 번째 목표(`met[1]`)가 기준 달성이며, 퍼즐 탭의 `기준 달성 n`과 결과 칩에 쓴다.
- **기록**: 별 수 → 승리 → 더 적은 이동 수 → 높은 점수 순으로 최고만 유지. 재도전 자유.
- **시작**: `startPuzzle(id:)`는 기존 도전을 기권 처리하고 순위전으로 연다. 결과 패널에서 `퍼즐 랩으로` 복귀.

### 3.3 게임별 랭크
```swift
enum GameRank {
    static let thresholds = [0, 3, 8, 15, 30, 50]
    static func level(wins: Int) -> Int
    static func winsToNext(_ wins: Int) -> (remaining: Int, level: Int)?
}
```
- 게임별 **누적 승리 수**(`stats.stat(kind).won`)로 계산한다. 저장 필드를 추가하지 않는다.
- 6단계: 새내기·견습·숙련·전문가·달인·전설. 통계 시트의 `랭크` 열에 배지·아이콘·`다음까지 n승`을 표시한다.

## 4. 화면

### 4.1 모험 시트
- **앨범 탭**(높이 610): `n/52장`·앨범 별·완성 무늬 수, 4무늬 × 13장 그리드(모은 카드는 앞면).
- **퍼즐 탭**(높이 720): 게임별 5섹션, 각 3개 타일. 타일 전체가 시작 버튼이고
  `퍼즐 n`·난이도·별·`기준 n`·`최고 n`·기준 달성 인장을 보여 준다.
  진행 중인 퍼즐은 `진행 중`으로 표시한다.

### 4.2 결과·통계
- 결과 패널: 앨범에서 새로 연 카드 칩(`앨범 · J♥`), 퍼즐이면 `기준` 달성 칩과 `퍼즐 랩으로`.
- 통계 시트: 게임 행마다 `랭크` 열. 폭 700으로 넓히고 닫기 버튼을 캡슐형으로 통일.

## 5. 검증

- `swift test` 29/29 유지.
- `--selftest` 신규:
  - 앨범: 52장·무늬 13장, 고정 순서, 해금 1장·중복 없음, 무늬 완성 별 1·전체 별 3, id 해석.
  - 퍼즐: 게임당 3개·검증 시드, 목표 3개(승리·기준·힌트 없이), 기준 달성 기록, 최고 기록 유지.
  - 랭크: 임계값 6단계·다음까지 승리 수·최고 랭크.
  - 흐름: 퍼즐 시작 → 승리 → 기록 → `totalStars` 합산 → `restoreProgress` 왕복.
- `--shots`: 앨범(31장 수집)·퍼즐(2개 기록) 표본, 통계 랭크 열.
- `--bench`: 보드 렌더 경로 변화 없음.
- DoD: PLAN/DESIGN/TODO/CHANGELOG/README, `build.sh` 0.7.0(13), 패키징.

## 6. 리스크·롤백

| 리스크 | 대응 |
|---|---|
| 앨범이 승리만 요구해 단조로움 | 승리 종류를 가리지 않고 1장, 무늬 완성·전체 완성에 별 보상 |
| 기준 이동 수가 과도 | 게임별 실제 승리 이동 수를 기준으로 잡고, 별은 승리만으로도 1개 |
| 풀 수 없는 퍼즐 | 컬렉션 검증 시드 재사용 |
| 랭크 인플레이션 | 임계값 최대 50승, 저장 필드 없이 전적에서 파생 |
| 기존 저장 호환 | 신규 파일 없음/필드 누락 시 기본값 |
| 롤백 | v0.6 커밋으로 revert. `album.json`·`puzzles.json`은 구버전이 읽지 않는다 |

## 7. 작업 목록

- [x] **T-041 앨범 모델** — 52장·고정 순서·해금·무늬/전체 보상
- [x] **T-042 퍼즐 모델** — 15개·검증 시드·기준 이동 수·목표·최고 기록
- [x] **T-043 랭크** — 임계값·표시·통계 열
- [x] **T-044 컨트롤러·저장** — `.puzzle` 분기, `album.json`/`puzzles.json`, 승리 해금, 복원
- [x] **T-045 UI** — 앨범 그리드·퍼즐 타일, 결과 칩, 통계 랭크
- [x] **T-046 검증·문서** — selftest·shots·bench, PLAN/DESIGN/TODO/CHANGELOG/README, 패키징
