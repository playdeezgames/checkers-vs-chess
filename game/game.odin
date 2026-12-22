// One sitting at the board: who plays which side, the picked piece, the moves so far, taking back.
package game

Mode :: enum u8 { Two_Players, Human_Chess, Human_Checkers }

Mark :: enum u8 { Picked, Target, Last, Danger, Must_Jump }
Marks :: bit_set[Mark; u8]

Game :: struct {
	pos:          Position,
	past:         [dynamic]Position, // the position before each move, oldest first
	mode:         Mode,
	level:        Level,
	picked:       int, // -1 for none
	promoting_to: int, // -1, or the square waiting for a promotion choice
	rng:          u64,
	searcher:     Searcher,
}

new_game :: proc(g: ^Game, mode: Mode, level: Level) {
	g.pos = start_position()
	clear(&g.past)
	g.mode, g.level = mode, level
	g.picked, g.promoting_to = -1, -1
}

computer_to_move :: proc(g: ^Game) -> bool {
	if g.pos.outcome != .Playing do return false
	switch g.mode {
	case .Two_Players: return false
	case .Human_Chess: return g.pos.side == .Checkers
	case .Human_Checkers: return g.pos.side == .Chess
	}
	return false
}

play :: proc(g: ^Game, m: Move) {
	append(&g.past, g.pos)
	make_move(&g.pos, m)
	g.picked, g.promoting_to = -1, -1
	if g.pos.outcome == .Playing do settle(g)
	if g.pos.chain >= 0 && !computer_to_move(g) do g.picked = int(g.pos.chain)
}

// The outcomes that depend on the moves left or on the game so far.
settle :: proc(g: ^Game) {
	if g.pos.chain >= 0 do return
	list: Move_List = ---
	generate(&g.pos, &list)
	if list.count == 0 {
		g.pos.outcome = .Stalemate if g.pos.side == .Chess else .No_Moves
		return
	}
	if g.pos.quiet >= 100 {
		g.pos.outcome = .Fifty_Moves
		return
	}
	key, seen := position_key(&g.pos), 1
	for &old in g.past do if position_key(&old) == key do seen += 1
	if seen >= 3 do g.pos.outcome = .Repetition
}

// The square to pick for a move: a leap off the board is picked by the piece it leaps over.
target :: proc(m: Move) -> int { return int(m.to if m.to >= 0 else m.captured) }

click :: proc(g: ^Game, s: int) {
	if s < 0 || s > 63 || g.pos.outcome != .Playing || computer_to_move(g) do return
	g.promoting_to = -1
	list: Move_List = ---
	generate(&g.pos, &list)
	moves := list.items[:list.count]
	if g.picked >= 0 do for m in moves {
		if int(m.from) != g.picked || target(m) != s do continue
		if m.promote != .None do g.promoting_to = s
		else do play(g, m)
		return
	}
	if g.pos.chain >= 0 do return
	was := g.picked
	g.picked = -1
	if s == was do return
	for m in moves do if int(m.from) == s do g.picked = s
}

promote :: proc(g: ^Game, kind: Kind) {
	if g.promoting_to < 0 do return
	list: Move_List = ---
	generate(&g.pos, &list)
	for m in list.items[:list.count] {
		if int(m.from) == g.picked && int(m.to) == g.promoting_to && m.promote == kind {
			play(g, m)
			return
		}
	}
}

computer_move :: proc(g: ^Game) {
	if !computer_to_move(g) do return
	if m, ok := choose_move(&g.searcher, &g.pos, g.past[:], g.level, &g.rng); ok do play(g, m)
}

// Where in `past` a person's last move is (one move, not both, of a checkers turn), or -1.
last_own_move :: proc(g: ^Game) -> int {
	for i := len(g.past) - 1; i >= 0; i -= 1 {
		old := &g.past[i]
		if old.chain >= 0 do continue
		if g.mode == .Human_Chess && old.side != .Chess do continue
		if g.mode == .Human_Checkers && old.side != .Checkers do continue
		return i
	}
	return -1
}

take_back :: proc(g: ^Game) {
	i := last_own_move(g)
	if i < 0 do return
	g.pos = g.past[i]
	resize(&g.past, i)
	g.picked, g.promoting_to = -1, -1
}

cancel_promotion :: proc(g: ^Game) { g.promoting_to = -1 }

must_jump :: proc(g: ^Game) -> bool {
	if g.pos.side != .Checkers || g.pos.outcome != .Playing do return false
	for k, s in g.pos.board do if is_checker(k) && can_jump_from(&g.pos, s) do return true
	return false
}

board_marks :: proc(g: ^Game) -> (marks: [64]Marks) {
	if g.pos.last_from >= 0 {
		marks[g.pos.last_from] += {.Last}
		marks[g.pos.last_to] += {.Last}
	}
	if king_in_danger(&g.pos) do for k, s in g.pos.board do if k == .King do marks[s] += {.Danger}
	if g.pos.outcome != .Playing || computer_to_move(g) do return
	list: Move_List = ---
	generate(&g.pos, &list)
	for m in list.items[:list.count] {
		if g.pos.side == .Checkers && m.captured >= 0 && m.to >= 0 do marks[m.from] += {.Must_Jump}
		if int(m.from) == g.picked do marks[target(m)] += {.Target}
	}
	if g.picked >= 0 do marks[g.picked] += {.Picked}
	return
}
