# CLAUDE.md

Checkers vs Chess (working title). Read `README.md` for the rules and commands.

- `game/` (no browser): `rules.odin` (moves for both sides), `computer.odin` (the search), `game.odin` (picking, taking back, draws), `game_test.odin` (`#+build !js`).
- `src/web/main.odin` hands the board to `web/index.html`, which draws it and paces the computer. The `Info`, `Mark` and `Kind` orders are read by position in the page: keep both in step.
- `src/selfplay` measures the balance.

## Rules (from the vault, `/home/yermom/git/bok-of-splorr/splorr`, `Home.md` first; notes `Games/Checkers vs Chess.md` and `Concepts/Checkers vs Chess.md`)

- Keep each game's own rules, with two exceptions the author chose after playtesting (December 22, 2026): two checkers moves a turn, and leaps off the board. Do not change a rule for balance without the author's word.
- Never `git push`, publish or ship unless the author says so.
- The Skoll credit in the page footer must stay (CC BY 3.0).
