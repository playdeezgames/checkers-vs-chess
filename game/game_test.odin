#+build !js
package game

import "core:testing"

// Rank 8 first, as on a diagram. Chess PNBRQK, checkers m (man) and c (crowned).
setup :: proc(rows: [8]string, side: Side) -> (pos: Position) {
	pos.chain, pos.last_from, pos.last_to = -1, -1, -1
	pos.side = side
	for row, i in rows do for ch, f in row {
		k := Kind.None
		switch ch {
		case 'P': k = .Pawn
		case 'N': k = .Knight
		case 'B': k = .Bishop
		case 'R': k = .Rook
		case 'Q': k = .Queen
		case 'K': k = .King
		case 'm': k = .Man
		case 'c': k = .Crown
		}
		pos.board[(7 - i) * 8 + f] = k
		if is_checker(k) do pos.checkers += 1
	}
	return
}

moves_of :: proc(pos: ^Position) -> (list: Move_List) {
	generate(pos, &list)
	return
}

find :: proc(pos: ^Position, from, to: int) -> (Move, bool) {
	list := moves_of(pos)
	for m in list.items[:list.count] do if int(m.from) == from && int(m.to) == to do return m, true
	return {}, false
}

@(test)
the_start :: proc(t: ^testing.T) {
	pos := start_position()
	testing.expect_value(t, moves_of(&pos).count, 20) // the same as in chess
	light, dark := 0, 0
	for k, s in pos.board do if is_checker(k) {
		if (s % 8 + s / 8) % 2 == 0 do dark += 1
		else do light += 1
	}
	testing.expect_value(t, light, 8)
	testing.expect_value(t, dark, 8)
	pos.side = .Checkers
	testing.expect_value(t, moves_of(&pos).count, 14) // only the front row can move
}

@(test)
jumps_are_forced_and_chain :: proc(t: ^testing.T) {
	pos := setup({"........", "........", "..m....m", "...P....", "........", "...N....", "........", "....K..."}, .Checkers)
	list := moves_of(&pos)
	testing.expect_value(t, list.count, 1)
	m, ok := find(&pos, 42, 28) // c6 over d5 to e4
	testing.expect(t, ok)
	make_move(&pos, m)
	testing.expect_value(t, pos.board[35], Kind.None)
	testing.expect_value(t, pos.side, Side.Checkers)
	testing.expect_value(t, pos.chain, 28)
	m, ok = find(&pos, 28, 10) // over d3 to c2
	testing.expect(t, ok)
	make_move(&pos, m)
	testing.expect_value(t, pos.chain, -1)
	testing.expect(t, pos.side == .Checkers && pos.second) // the run was one move; one more to go
	m, ok = find(&pos, 47, 38)
	testing.expect(t, ok)
	make_move(&pos, m)
	testing.expect(t, pos.side == .Chess && !pos.second)
}

@(test)
a_blocked_landing_square_stops_a_jump :: proc(t: ^testing.T) {
	pos := setup({"........", "........", "..m.....", "...P....", "....P...", "........", "........", "....K..."}, .Checkers)
	list := moves_of(&pos)
	testing.expect_value(t, list.count, 1) // only the step to b5
	testing.expect_value(t, list.items[0].captured, -1)
}

@(test)
leaps_off_the_board :: proc(t: ^testing.T) {
	// d2 can step to c1 or leap over e1; a leap is not forced.
	pos := setup({"m.......", "........", "........", "........", "........", "........", "...m....", "....R..K"}, .Checkers)
	testing.expect_value(t, moves_of(&pos).count, 3)
	m, ok := find(&pos, 11, -1)
	testing.expect(t, ok)
	make_move(&pos, m)
	testing.expect_value(t, pos.checkers, 1)
	testing.expect_value(t, pos.board[4], Kind.None)
	testing.expect_value(t, pos.board[11], Kind.None)
	testing.expect_value(t, pos.outcome, Outcome.Playing)

	// The last checker may not leap, unless it is over the king.
	pos = setup({"........", "........", "........", "........", "........", "........", "...m....", "....R..K"}, .Checkers)
	testing.expect_value(t, moves_of(&pos).count, 1)
	pos = setup({"........", "........", "........", "........", "........", "........", "...m....", "....K..."}, .Checkers)
	m, ok = find(&pos, 11, -1)
	testing.expect(t, ok)
	make_move(&pos, m)
	testing.expect_value(t, pos.outcome, Outcome.King_Jumped)

	// An ordinary jump comes first.
	pos = setup({"........", "........", "........", "........", "...m....", "..N.....", "...m....", "....K..."}, .Checkers)
	_, ok = find(&pos, 11, -1)
	testing.expect(t, !ok)
}

@(test)
danger_counts_both_moves :: proc(t: ^testing.T) {
	pos := setup({"........", "........", "........", "........", "........", "..m.....", "........", "....K..."}, .Chess)
	testing.expect(t, king_in_danger(&pos)) // c3 to d2, then over e1
	pos = setup({"........", "........", "........", "........", "...m....", "........", "........", "....K..."}, .Chess)
	testing.expect(t, !king_in_danger(&pos))
	pos.side, pos.second = .Checkers, true
	pos.board[27], pos.board[18] = .None, .Man
	testing.expect(t, !king_in_danger(&pos)) // only one move left
}

@(test)
a_lost_second_move_passes_the_turn :: proc(t: ^testing.T) {
	pos := setup({"........", "........", "........", "........", "........", ".m......", "........", ".N.....K"}, .Checkers)
	m, ok := find(&pos, 17, 8) // to a2, blocked by b1
	testing.expect(t, ok)
	make_move(&pos, m)
	testing.expect(t, pos.side == .Chess && !pos.second)
}

@(test)
the_king_jumped_ends_it :: proc(t: ^testing.T) {
	pos := setup({"........", "........", "........", "...m....", "....K...", "........", "......P.", "........"}, .Checkers)
	testing.expect(t, king_in_danger(&pos))
	m, ok := find(&pos, 35, 21)
	testing.expect(t, ok)
	make_move(&pos, m)
	testing.expect_value(t, pos.outcome, Outcome.King_Jumped)
}

@(test)
danger_counts_runs_of_jumps :: proc(t: ^testing.T) {
	pos := setup({"........", "........", ".m......", "..P.....", "........", "....K...", "........", "........"}, .Chess)
	testing.expect(t, king_in_danger(&pos))
	// The chess side may leave the king there: there is no check to answer.
	_, ok := find(&pos, 34, 42)
	testing.expect(t, ok)
}

@(test)
crowning_ends_the_turn :: proc(t: ^testing.T) {
	pos := setup({"........", "........", "........", "........", "........", ".m......", "..P.P...", "......K."}, .Checkers)
	m, ok := find(&pos, 17, 3)
	testing.expect(t, ok)
	make_move(&pos, m)
	testing.expect_value(t, pos.board[3], Kind.Crown)
	testing.expect_value(t, pos.chain, -1) // e2 can be jumped, but as the second move
	testing.expect(t, pos.second)
	_, ok = find(&pos, 3, 21)
	testing.expect(t, ok) // crowned checkers go backward
}

@(test)
castling_and_promotion :: proc(t: ^testing.T) {
	pos := setup({"m.......", ".P......", "........", "........", "........", "........", "........", "R...K..R"}, .Chess)
	pos.castle = CASTLE_SHORT | CASTLE_LONG
	short, ok := find(&pos, 4, 6)
	testing.expect(t, ok && short.castle)
	_, ok = find(&pos, 4, 2)
	testing.expect(t, ok)
	list := moves_of(&pos)
	promotions := 0
	for m in list.items[:list.count] do if m.promote != .None do promotions += 1
	testing.expect_value(t, promotions, 8) // b8 and a8, four pieces each
	make_move(&pos, short)
	testing.expect_value(t, pos.board[5], Kind.Rook)
	testing.expect_value(t, pos.board[7], Kind.None)
	testing.expect_value(t, pos.castle, 0)
}

@(test)
endings :: proc(t: ^testing.T) {
	g := new(Game)
	defer { delete(g.past); free(g) }
	new_game(g, .Two_Players, .Easy)
	g.pos = setup({"........", "........", "........", "........", "........", "........", "m.......", "R...K..."}, .Chess)
	click(g, 0)
	click(g, 8)
	testing.expect_value(t, g.pos.outcome, Outcome.All_Captured)
	take_back(g)
	testing.expect_value(t, g.pos.outcome, Outcome.Playing)
	testing.expect_value(t, g.pos.checkers, 1)
	testing.expect_value(t, last_own_move(g), -1)
	g.mode = .Human_Checkers
	append(&g.past, g.pos) // only the computer has moved: nothing to take back
	testing.expect_value(t, last_own_move(g), -1)
	clear(&g.past)
	g.mode = .Two_Players

	// a2 is blocked by the knight on b1 once the king steps away.
	g.pos = setup({"........", "........", "........", "........", "........", "........", "m.......", ".N..K..."}, .Chess)
	click(g, 4)
	click(g, 5)
	testing.expect_value(t, g.pos.outcome, Outcome.No_Moves)

	new_game(g, .Two_Players, .Easy)
	g.pos = setup({"........", "........", "........", "........", "........", "...c....", "........", "R......K"}, .Chess)
	for _ in 0 ..< 2 {
		for pair in ([6][2]int{{0, 1}, {19, 28}, {28, 19}, {1, 0}, {19, 28}, {28, 19}}) {
			click(g, pair[0])
			click(g, pair[1])
		}
	}
	testing.expect_value(t, g.pos.outcome, Outcome.Repetition)
}

@(test)
the_computer_takes_the_king :: proc(t: ^testing.T) {
	for level in Level {
		g := new(Game)
		defer { delete(g.past); free(g) }
		new_game(g, .Human_Chess, level)
		g.pos = setup({"........", "........", "m......m", "...m....", "....K...", "........", "......P.", "........"}, .Checkers)
		computer_move(g)
		testing.expect_value(t, g.pos.outcome, Outcome.King_Jumped)
	}
}

@(test)
whole_games_stay_sound :: proc(t: ^testing.T) {
	g := new(Game)
	defer { delete(g.past); free(g) }
	for seed in 1 ..= 300 {
		new_game(g, .Two_Players, .Easy)
		g.rng = u64(seed)
		danger := false
		for g.pos.outcome == .Playing {
			list := moves_of(&g.pos)
			if g.pos.side == .Checkers {
				testing.expect_value(t, can_move(&g.pos), list.count > 0)
				if !g.pos.second && g.pos.chain < 0 do danger = king_in_danger(&g.pos)
				taken := false
				for m in list.items[:list.count] do if m.captured >= 0 && g.pos.board[m.captured] == .King do taken = true
				if taken do testing.expect(t, danger) // the warning never misses
			}
			play(g, list.items[random(&g.rng) % u64(list.count)])
			checkers, kings := 0, 0
			for k, s in g.pos.board {
				if is_checker(k) do checkers += 1
				if k == .King do kings += 1
				if k == .Man do testing.expect(t, s >= 8)
				if k == .Pawn do testing.expect(t, s >= 8 && s < 56)
			}
			testing.expect_value(t, checkers, int(g.pos.checkers))
			testing.expect_value(t, kings, 0 if g.pos.outcome == .King_Jumped else 1)
			if len(g.past) > 5000 do break
		}
		testing.expect(t, g.pos.outcome != .Playing)
	}
}
