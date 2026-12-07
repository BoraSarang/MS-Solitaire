# MS-Solitaire

[한국어](README.ko.md)

A native macOS solitaire app with seven Microsoft Solitaire Collection games and the same core rules.
Built with Swift 6, SwiftUI `Canvas`, and SwiftPM. No third-party runtime.
All deals, challenges, and collections are generated locally — no Microsoft assets, accounts, or online services.

## Games

| Game | Difficulty | Rules |
|---|---|---|
| Klondike | Normal (draw 1) · Hard (draw 3) | Draw one or three, unlimited redeals, standard scoring |
| FreeCell | Normal | Four free cells, supermove, eight columns |
| Spider | Normal (1 suit) · Hard (2) · Expert (4) | One, two, or four suits, five stock deals, K→A runs |
| Pyramid | Normal | Pairs sum to 13, kings alone, three stock passes |
| TriPeaks | Easy | Three peaks, one stock pass, king–ace wrap, streak scoring |
| Golf | Normal | Seven columns, one-card stock pass, rank ±1 onto the waste, no suit |
| Yukon | Hard | Seven columns, move face-up runs onto rank +1 opposite color, no stock |

The same difficulty badge appears in the top bar, the game-switch menu, Settings, Statistics, and How to Play.

## Daily Challenges & Star Club

Each day every game gets a fixed deal with three goals and three stars. One ranked attempt
per game is recorded; replays are practice. A separate **Today's Event** rotates the game,
rules, and title each day. Stars feed the **Star Club**, which unlocks three more tables,
three more card backs, and 18 badges across 20 levels. Past level 20, every 50 stars raises
an **Honor rank I–X**, adding royal/ember tables, laurel/aurora card backs, and a Hall of Fame badge.

**Today's extras** sit on top of the daily deal:

- **Treasure** — three gold-framed cards per game (seeded by date and options). Get all three
  to a foundation or off the table for one star. Five per day at most.
- **Missions** — three action goals for today (win two games, clear without undo, score 2,000, …).
  Clear all three for one star.
- **Twist** — one restriction on today's daily challenges: no undo, no hints, a 12-minute limit,
  or a clean sheet. Win under it for one star.

A day now holds up to **25 stars**: 15 daily + 3 event + 5 treasure + 1 mission + 1 twist.
Treasure, missions, and twists only count for today's date.

## Collections

**Collections** are fixed challenge sets inside the Star Club: five game collections (eight
deals each) and eight mixed collections (five deals each), for **80 challenges** in total.
Every challenge has three goals — beat the deal for its **crown**, and each goal you meet
adds a **star**. Challenges are replayable and keep your best result. Mixed collections
unlock as your Star Club level rises.

## Adventure: weekly, season, album, puzzles

**Adventure** (⌘J) adds longer-term goals on top of the daily loop:

- **Weekly expedition** — a Monday–Sunday relay across the five games with two lives. Win a stage
  for a star; clear all five to open a chest worth 1–3 stars. Every stage reuses a verified
  collection deal, so no week is unwinnable.
- **Season track** — daily, event, and weekly stars in the month earn XP. Six tiers (40–550 XP)
  grant 2–6 bonus stars once each, and a new month lets you claim again.
- **Card album** — every win unlocks one of 52 cards. Complete a suit for a star, and all 52 for
  three more.
- **Puzzle lab** — three fixed deals per game with a par move count. Win within par without hints
  for all three stars; the best result is kept.
- **Game rank** — 0/3/8/15/30/50 wins for six ranks from Rookie to Legend, shown in Statistics.

Weekly, season, album, and puzzle stars all count toward the Star Club.

## Quality of Life

Restart the same deal without reshuffling (⌘R), return straight to the collection or daily list you
came from, auto-move safe cards to the foundations, and auto-clear a winnable endgame. Yukon also
rearranges tableau cards to finish; Golf collects forced cards when the stock is empty and chains the
waste when the remaining columns can all be cleared. Both auto options are on by default and can be
turned off in **Settings > Play**.

## Build

```sh
./build.sh test        # rules tests (headless)
./build.sh selftest    # UI/state self-test (headless)
./build.sh bench       # layout/render/encode timings (headless)
./build.sh build       # debug build
./build.sh package     # release bundle → ~/Applications/MS-Solitaire.app
./build.sh run         # launch the installed app
```

Requires macOS 14+ and Xcode command line tools.

## Status

v0.8.2 — the top bar now shows the adventure you are playing (weekly, puzzle, climb, daily, event, or collection)
as a compact chip. Clicking it returns to that list, and a paused climb resumes its next stage; the bottom
Adventure button and ⌘J do the same. Yukon hints outline the whole run being moved and draw a dotted arrow
to its destination, and the daily screen fits its header, date chips, and seven game rows into a 720pt window.

v0.7.9 — sheets now fit small windows: their height follows the window (or screen) and long content scrolls, so the
daily, collections, adventure, and help sheets are no longer cut off. Spades and clubs are filled as one path with
multiple subpaths instead of a boolean union, and the club stem is slightly flared, removing the hairline seam and
the 1px white hole that appeared at some display scales.

v0.7.8 — the clock now starts with your first move, not when the deal appears. Merely looking at the board no
longer costs time, timers with a time-limit twist also count from that first move, and undo does not pause the
clock. A restored game keeps running only if it already had a move.

v0.7.7 — the retry list now keeps only today's daily/event practice (ranked records are locked) and counts only
challenges that can still improve: collections, puzzles, and the weekly expedition. Clearing one (win with all goals,
or restart the weekly run) removes it from the list, so it no longer grows without bound. The list reads only today's
records (374 → 59 items in real data) and scrolls lazily. On the daily screen, the top bar is today's seven games and
each row's seven bars are that game's last seven days.

The difficulty badge in the top bar opens a picker (Klondike draw 1 / draw 3, Spider 1 / 2 / 4 suits)
with the current difficulty checked and a confirmation before replacing a deal in progress; the Game menu has the
same choices. Statistics break Klondike and Spider into difficulty rows,
with a summary by Easy / Normal / Hard / Expert, recorded from the options of the game you actually played.
A card that was only covered (the next card under the waste top, or under a pyramid card) now
appears exactly where it sits, with no fake slide from the stock; cards that are merely hidden in a pile no
longer fade out. Revealed cards in Klondike and Pyramid no longer look like a card being dealt or turned over.
Diamonds are drawn as real rhombi (they used to collapse into circles) and every suit shape is
pre-flattened into fine polylines, so no hairline gap can appear along a curved pip edge in the live window,
with a retry list that keeps today's practice only and clears collections, puzzles, and the weekly run when resolved,
plus failed/partial status on the calendar, today's header, collection rows, and puzzle tiles,
all seven games playable with base difficulty badges in the top bar, game menu, settings, stats, and help,
plus difficulty badges (Easy/Normal/Hard/Expert) across collections, daily challenges, and events,
daily challenges with a date picker (the 1st of the month two months ago through today) that keeps the date you are playing,
a rotating daily event,
**today's treasure** (three gold-framed cards per game, one star per completed set),
**today's missions** (three action goals, one star for all three),
**today's twist** (no undo, no hints, a 12-minute limit, or a clean sheet on daily challenges),
**adventure** (weekly expedition with two lives and a 1–3 star chest, a six-tier monthly season track,
a 52-card album, a 15-puzzle par lab, and six game ranks),
the Star Club (20 levels, honor I–X, 8 tables, 8 card backs, 19 badges),
collections (5 game + 8 mixed, 80 challenges with every seed verified winnable),
restart-the-same-deal, return-to-challenge-list, auto-move/auto-clear, an active-adventure chip that returns to the run in progress, card animations, and synthesized sound effects.
Card art draws spades/clubs as one filled path (no light seam inside a pip) and keeps the corner index suit clear of the first pip.
Rules tests 47/47, headless UI/state self-test 998/998, 45 reference screenshots.
The app is installed at `~/Applications/MS-Solitaire.app` (v0.8.2, build 38).

## Install

```sh
./build.sh package
open ~/Applications/MS-Solitaire.app
```

## Data

- Settings, stats, daily/event results, collection results, weekly/season/album/puzzle progress, badges, and the current game: `~/Library/Application Support/MS-Solitaire/`
- Log: `~/Library/Logs/MS-Solitaire.log`

## Docs

- [Design](docs/DESIGN.md)
- [Plan v0.7](docs/plans/PLAN_v0.7_macos.md) · [v0.6](docs/plans/PLAN_v0.6_macos.md)
- [TODO](docs/TODO.md)
