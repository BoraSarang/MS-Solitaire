# PLAN — 유콘·골프 자동 이동/자동 완성

- **아는 것**: `GameController.autoFoundationSources()`가 클론다이크·프리셀만 반환해 유콘·골프는 자동 이동/완성이 no-op. 유콘 `autoMoveTarget`은 파운데이션 단일 카드만 지원.
- **할 것**: (1) 유콘 안전 카드 자동 이동 + 전 카드 앞면일 때 DFS 자동 완성(Kit 신설) (2) 골프 더블클릭/자동 이동(웨이스트 인접) + 남은 열 클리어 탐색 자동 완성 (3) 문구·테스트 갱신.
- **검증**: `./build.sh test` + `./build.sh selftest`, 실제 창 판정은 사용자.
