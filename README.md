# Checkers vs Chess

Working title. One side plays the chess pieces, the other sixteen checkers. Two players at one screen, or against the computer. Odin, `js_wasm32`, 2D canvas.

Play it: https://playdeezgames.github.io/checkers-vs-chess/

- Chess pieces move as in chess. There is no check: the game is over the second the king is jumped.
- Checkers move as in checkers: diagonally forward, jumps are forced and chain, crowned on the far row. They fill both rows, eight on each colour of square.
- The checkers move twice a turn, with the same checker or two. A run of jumps is one move.
- A checker may leap over a piece on the edge of the board and off it; both are removed. It is never forced, an ordinary jump comes first, and the last checker may only do it to the king.
- Chess wins by taking every checker or leaving them no move. Stalemate of the chess side, a position three times, and fifty turns each without a capture, pawn move or uncrowned checker move are draws.

```bash
tools/test.sh                    # native tests, wasm type check
tools/build.sh [--size]          # build/web
tools/selfplay.sh [games] [chess level] [checkers level]   # the computer against itself (0 Easy, 1 Normal, 2 Hard)
tools/pages.sh                   # shipping build to docs/; never commits or pushes
```

Chess pieces by Skoll, game-icons.net, CC BY 3.0. See `assets/README.md`.
