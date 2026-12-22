// The rules of both games on one board. No drawing, no browser.
//
// Squares are rank * 8 + file: 0 is a1, 63 is h8. The chess side starts on ranks 1 and 2 and moves up; the
// checkers start on ranks 7 and 8 and move down. A checkers turn with several jumps is several moves: `chain`
// holds the square of the checker that must keep jumping, and the side does not change until it is done.
//
// Two rules are not from either game (the author's choice after playtesting): the checkers move twice a turn, a
// run of jumps counting as one move, and a checker may leap over an edge piece off the board, removing both.
package game

Kind :: enum u8 { None, Pawn, Knight, Bishop, Rook, Queen, King, Man, Crown }
Side :: enum u8 { Chess, Checkers }
Outcome :: enum u8 {
	Playing,
	King_Jumped, // checkers win
	All_Captured, // chess wins
	No_Moves, // chess wins: the checkers cannot move
	Stalemate, // draw: the chess side cannot move
	Repetition, // draw
	Fifty_Moves, // draw
}

CASTLE_SHORT :: u8(1)
CASTLE_LONG :: u8(2)

Position :: struct {
	board:              [64]Kind,
	side:               Side,
	castle:             u8,
	chain:              i8, // -1, or the checker that must keep jumping
	second:             bool, // the checkers have made the first of their two moves
	outcome:            Outcome,
	checkers:           u8, // how many are left
	quiet:              u8, // turns since a capture, or a move by a pawn or an uncrowned checker
	last_from, last_to: i8,
	last_captured:      Kind,
}

Move :: struct {
	from, to: i8, // to is -1 for a leap off the board
	captured: i8, // the square of the piece taken, or -1
	promote:  Kind,
	castle:   bool,
	score:    i16, // move ordering in the search
}

Move_List :: struct {
	count: int,
	items: [256]Move,
}

@(rodata)
KNIGHT_STEPS := [8][2]int{{1, 2}, {2, 1}, {2, -1}, {1, -2}, {-1, -2}, {-2, -1}, {-2, 1}, {-1, 2}}
@(rodata)
LINES := [8][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}, {1, -1}, {-1, -1}, {1, 1}, {-1, 1}} // rook's, then bishop's
@(rodata)
BACK_RANK := [8]Kind{.Rook, .Knight, .Bishop, .Queen, .King, .Bishop, .Knight, .Rook}
@(rodata)
PROMOTIONS := [4]Kind{.Queen, .Rook, .Bishop, .Knight}

is_checker :: proc(k: Kind) -> bool { return k >= .Man }
is_chess :: proc(k: Kind) -> bool { return k != .None && k < .Man }
belongs_to :: proc(k: Kind, side: Side) -> bool { return is_chess(k) if side == .Chess else is_checker(k) }
on_board :: proc(file, rank: int) -> bool { return file >= 0 && file < 8 && rank >= 0 && rank < 8 }

start_position :: proc() -> (pos: Position) {
	for file in 0 ..< 8 {
		pos.board[file] = BACK_RANK[file]
		pos.board[8 + file] = .Pawn
		pos.board[48 + file] = .Man
		pos.board[56 + file] = .Man
	}
	pos.castle = CASTLE_SHORT | CASTLE_LONG
	pos.checkers = 16
	pos.chain = -1
	pos.last_from, pos.last_to = -1, -1
	return
}

add :: proc(list: ^Move_List, from, to, captured: int, promote := Kind.None, castle := false) {
	if list.count == len(list.items) do return
	list.items[list.count] = {from = i8(from), to = i8(to), captured = i8(captured), promote = promote, castle = castle}
	list.count += 1
}

// Every legal move of the side to move.
generate :: proc(pos: ^Position, list: ^Move_List) {
	list.count = 0
	if pos.outcome != .Playing do return
	if pos.side == .Chess {
		for s in 0 ..< 64 do if is_chess(pos.board[s]) do chess_moves(pos, s, list)
		return
	}
	if pos.chain >= 0 {
		jumps_from(pos, int(pos.chain), list)
		return
	}
	for s in 0 ..< 64 do if is_checker(pos.board[s]) do jumps_from(pos, s, list)
	if list.count > 0 do return // a jump must be taken
	for s in 0 ..< 64 do if is_checker(pos.board[s]) do steps_from(pos, s, list)
	for s in 0 ..< 64 do if is_checker(pos.board[s]) do leaps_from(pos, s, list)
}

// The diagonals a checker may use: LINES 4 and 5 go down the board; a crowned one also has 6 and 7.
checker_lines :: proc(k: Kind) -> [][2]int { return LINES[4:8] if k == .Crown else LINES[4:6] }

steps_from :: proc(pos: ^Position, s: int, list: ^Move_List) {
	for d in checker_lines(pos.board[s]) {
		f, r := s % 8 + d.x, s / 8 + d.y
		if on_board(f, r) && pos.board[r * 8 + f] == .None do add(list, s, r * 8 + f, -1)
	}
}

// Leaps over an edge piece and off the board. Never forced: an ordinary jump comes first, and a step will do.
// The last checker cannot leap, unless it is over the king.
leaps_from :: proc(pos: ^Position, s: int, list: ^Move_List) {
	for d in checker_lines(pos.board[s]) {
		f, r := s % 8 + d.x, s / 8 + d.y
		if !on_board(f, r) || on_board(f + d.x, r + d.y) do continue
		k := pos.board[r * 8 + f]
		if is_chess(k) && (k == .King || pos.checkers > 1) do add(list, s, -1, r * 8 + f)
	}
}

// The landing square past an adjacent enemy, or -1. Edge pieces have no square beyond them; see leaps_from.
jump :: proc(pos: ^Position, s: int, d: [2]int) -> (over, landing: int) {
	f, r := s % 8, s / 8
	if !on_board(f + 2 * d.x, r + 2 * d.y) do return -1, -1
	over = (r + d.y) * 8 + f + d.x
	landing = (r + 2 * d.y) * 8 + f + 2 * d.x
	if !is_chess(pos.board[over]) || pos.board[landing] != .None do return -1, -1
	return
}

jumps_from :: proc(pos: ^Position, s: int, list: ^Move_List) {
	for d in checker_lines(pos.board[s]) {
		over, landing := jump(pos, s, d)
		if landing >= 0 do add(list, s, landing, over)
	}
}

// Whether the checkers have any move at all.
can_move :: proc(pos: ^Position) -> bool {
	for k, s in pos.board {
		if !is_checker(k) do continue
		for d in checker_lines(k) {
			f, r := s % 8 + d.x, s / 8 + d.y
			if !on_board(f, r) do continue
			over := pos.board[r * 8 + f]
			if over == .None do return true
			if !is_chess(over) do continue
			if on_board(f + d.x, r + d.y) {
				if pos.board[(r + d.y) * 8 + f + d.x] == .None do return true
			} else if over == .King || pos.checkers > 1 do return true
		}
	}
	return false
}

can_jump_from :: proc(pos: ^Position, s: int) -> bool {
	for d in checker_lines(pos.board[s]) {
		if _, landing := jump(pos, s, d); landing >= 0 do return true
	}
	return false
}

chess_moves :: proc(pos: ^Position, s: int, list: ^Move_List) {
	f, r := s % 8, s / 8
	b := &pos.board
	kind := b[s]
	#partial switch kind {
	case .Pawn:
		if r == 7 do return
		if b[s + 8] == .None {
			pawn_move(list, s, s + 8, -1)
			if r == 1 && b[s + 16] == .None do add(list, s, s + 16, -1)
		}
		for df := -1; df <= 1; df += 2 {
			if on_board(f + df, r + 1) && is_checker(b[s + 8 + df]) do pawn_move(list, s, s + 8 + df, s + 8 + df)
		}
	case .Knight, .King:
		steps := KNIGHT_STEPS[:] if kind == .Knight else LINES[:]
		for d in steps {
			if !on_board(f + d.x, r + d.y) do continue
			to := (r + d.y) * 8 + f + d.x
			if is_chess(b[to]) do continue
			add(list, s, to, to if b[to] != .None else -1)
		}
		// Castling. There is no check in this game, so only the empty squares matter.
		if kind == .King && s == 4 {
			if pos.castle & CASTLE_SHORT != 0 && b[5] == .None && b[6] == .None do add(list, 4, 6, -1, castle = true)
			if pos.castle & CASTLE_LONG != 0 && b[3] == .None && b[2] == .None && b[1] == .None do add(list, 4, 2, -1, castle = true)
		}
	case .Bishop, .Rook, .Queen:
		first := 4 if kind == .Bishop else 0
		last := 4 if kind == .Rook else 8
		for d in LINES[first:last] {
			tf, tr := f + d.x, r + d.y
			for on_board(tf, tr) {
				to := tr * 8 + tf
				if is_chess(b[to]) do break
				add(list, s, to, to if b[to] != .None else -1)
				if b[to] != .None do break
				tf += d.x
				tr += d.y
			}
		}
	}
}

pawn_move :: proc(list: ^Move_List, from, to, captured: int) {
	if to < 56 {
		add(list, from, to, captured)
		return
	}
	for k in PROMOTIONS do add(list, from, to, captured, k)
}

// Plays a move from `generate`. Sets the outcomes that need no move list (the king jumped, no checkers left).
make_move :: proc(pos: ^Position, m: Move) {
	kind := pos.board[m.from]
	pos.last_from, pos.last_to = m.from, m.to if m.to >= 0 else m.captured
	pos.last_captured = .None
	if m.captured >= 0 {
		pos.last_captured = pos.board[m.captured]
		pos.board[m.captured] = .None
	}
	pos.board[m.from] = .None
	if m.to >= 0 do pos.board[m.to] = kind if m.promote == .None else m.promote
	else do pos.checkers -= 1
	quiet := m.captured < 0 && kind != .Pawn && kind != .Man
	if !quiet do pos.quiet = 0

	if pos.side == .Chess {
		if quiet do pos.quiet += 1
		if m.castle {
			if m.to == 6 do pos.board[5], pos.board[7] = .Rook, .None
			else do pos.board[3], pos.board[0] = .Rook, .None
		}
		if kind == .King do pos.castle = 0
		if m.from == 7 do pos.castle &~= CASTLE_SHORT
		if m.from == 0 do pos.castle &~= CASTLE_LONG
		if m.captured >= 0 do pos.checkers -= 1
		if pos.checkers == 0 do pos.outcome = .All_Captured
		pos.side = .Checkers
		return
	}

	pos.chain = -1
	crowned := kind == .Man && m.to >= 0 && m.to < 8
	if crowned do pos.board[m.to] = .Crown // and that move ends there, even in the middle of a run of jumps
	if pos.last_captured == .King {
		pos.outcome = .King_Jumped
		return
	}
	if m.captured >= 0 && m.to >= 0 && !crowned && can_jump_from(pos, int(m.to)) {
		pos.chain = m.to
		return
	}
	if !pos.second {
		pos.second = true
		if can_move(pos) do return // otherwise the second move is lost
	}
	pos.second = false
	if quiet do pos.quiet += 1
	pos.side = .Chess
}

// Could the checkers take the king if it were their turn now (or in what is left of it)? Plays the turn out.
king_in_danger :: proc(pos: ^Position) -> bool {
	if pos.outcome != .Playing do return false
	turn := pos^
	if turn.side == .Chess do turn.side, turn.second, turn.chain = .Checkers, false, -1
	return can_take_king(&turn, 0)
}

@(private)
danger_lists: [24]Move_List // two moves, each perhaps a run of jumps; not on the small wasm stack

can_take_king :: proc(pos: ^Position, depth: int) -> bool {
	if depth == len(danger_lists) do return false
	list := &danger_lists[depth]
	generate(pos, list)
	for m in list.items[:list.count] {
		if m.captured >= 0 && pos.board[m.captured] == .King do return true
		next := pos^
		make_move(&next, m)
		if next.side == .Checkers && can_take_king(&next, depth + 1) do return true
	}
	return false
}

// Identifies a position for the repetition rule (FNV-1a).
position_key :: proc(pos: ^Position) -> u64 {
	h := u64(0xcbf29ce484222325)
	for k in pos.board do h = (h ~ u64(k)) * 0x100000001b3
	h = (h ~ u64(pos.side)) * 0x100000001b3
	h = (h ~ u64(pos.second)) * 0x100000001b3
	h = (h ~ u64(pos.castle)) * 0x100000001b3
	return (h ~ u64(u8(pos.chain))) * 0x100000001b3
}
