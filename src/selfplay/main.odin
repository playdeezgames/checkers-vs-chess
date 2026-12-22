// The computer against itself, to measure the balance: selfplay [first seed] [games] [chess level] [checkers level]
// (0 to 2). Prints one line a game: outcome, moves, checkers left. tools/selfplay.sh runs it in parallel and adds up.
// Each game starts with four random moves so the games differ.
#+build !js
package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "versus:game"

main :: proc() {
	args := [4]int{1, 10, 1, 1}
	for &a, i in args do if len(os.args) > i + 1 do a, _ = strconv.parse_int(os.args[i + 1])
	levels := [game.Side]game.Level{ .Chess = game.Level(clamp(args[2], 0, 2)), .Checkers = game.Level(clamp(args[3], 0, 2)) }
	g := new(game.Game)
	for n in args[0] ..< args[0] + args[1] {
		game.new_game(g, .Two_Players, .Normal)
		g.rng = u64(n) * 7919
		for g.pos.outcome == .Playing {
			if len(g.past) < 4 {
				list: game.Move_List
				game.generate(&g.pos, &list)
				game.play(g, list.items[game.random(&g.rng) % u64(list.count)])
				continue
			}
			m, _ := game.choose_move(&g.searcher, &g.pos, g.past[:], levels[g.pos.side], &g.rng)
			game.play(g, m)
		}
		fmt.println(g.pos.outcome, len(g.past), g.pos.checkers)
	}
}
