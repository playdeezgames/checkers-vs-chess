// The computer player: alpha-beta search, deepening until a depth or a node budget runs out. Both sides use it.
package game

Level :: enum u8 { Easy, Normal, Hard }

@(rodata)
MAX_DEPTH := [Level]int{ .Easy = 1, .Normal = 3, .Hard = 7 }
@(rodata)
NODE_BUDGET := [Level]int{ .Easy = 5_000, .Normal = 60_000, .Hard = 150_000 }
EASY_NOISE :: 150 // how far Easy may misjudge a move, in hundredths of a pawn

WIN :: 30_000
MAX_PLY :: 60

@(rodata)
VALUE := [Kind]int{ .None = 0, .Pawn = 100, .Knight = 320, .Bishop = 330, .Rook = 500, .Queen = 900, .King = 5000, .Man = 130, .Crown = 300 }

Searcher :: struct {
	lists:   [MAX_PLY + 1]Move_List,
	nodes:   int,
	budget:  int,
	stopped: bool,
}

random :: proc(state: ^u64) -> u64 { // xorshift64*
	if state^ == 0 do state^ = 0x9E3779B97F4A7C15
	x := state^
	x ~= x >> 12
	x ~= x << 25
	x ~= x >> 27
	state^ = x
	return x * 0x2545F4914F6CDD1D
}

// Material plus a little for the middle of the board and for getting on with it, for the side to move.
evaluate :: proc(pos: ^Position) -> int {
	total := 0
	for k, s in pos.board {
		if k == .None do continue
		f, r := s % 8, s / 8
		centre := min(f, 7 - f) + min(r, 7 - r)
		v := VALUE[k]
		#partial switch k {
		case .Pawn: v += 4 * r + 2 * min(f, 7 - f)
		case .Man: v += 5 * (7 - r) + 2 * min(f, 7 - f)
		case .King: v -= 4 * centre
		case .Knight, .Bishop, .Crown: v += 4 * centre
		case: v += centre
		}
		total += v if is_chess(k) else -v
	}
	return total if pos.side == .Chess else -total
}

order :: proc(pos: ^Position, list: ^Move_List) {
	for &m in list.items[:list.count] {
		m.score = 0
		if m.captured >= 0 do m.score = i16(1000 + VALUE[pos.board[m.captured]] - VALUE[pos.board[m.from]] / 10)
		if m.promote != .None do m.score += i16(VALUE[m.promote])
	}
}

pick_next :: proc(list: ^Move_List, i: int) -> Move {
	best := i
	for j in i + 1 ..< list.count do if list.items[j].score > list.items[best].score do best = j
	list.items[i], list.items[best] = list.items[best], list.items[i]
	return list.items[i]
}

// The value of `child` for the side to move in `parent` (a run of jumps keeps the same side to move).
follow :: proc(search: ^Searcher, parent, child: ^Position, depth, ply, alpha, beta: int) -> int {
	if child.outcome != .Playing do return WIN - ply // only the side that just moved can have won
	if child.side == parent.side do return look(search, child, depth, ply + 1, alpha, beta)
	return -look(search, child, depth - 1, ply + 1, -beta, -alpha)
}

look :: proc(search: ^Searcher, pos: ^Position, depth, ply: int, alpha_in, beta: int) -> int {
	alpha := alpha_in
	search.nodes += 1
	if search.nodes > search.budget {
		search.stopped = true
		return 0
	}
	if ply >= MAX_PLY do return evaluate(pos)
	list := &search.lists[ply]
	generate(pos, list)
	if list.count == 0 do return -(WIN - ply) if pos.side == .Checkers else 0
	if pos.quiet >= 100 do return 0
	// At the end of the depth, keep going through captures only. Checkers have to jump, so they cannot stand pat.
	forced := pos.side == .Checkers && list.items[0].captured >= 0
	captures_only := depth <= 0 && !forced
	best := -WIN
	if captures_only {
		best = evaluate(pos)
		if best >= beta || pos.side == .Checkers do return best
		alpha = max(alpha, best)
	}
	order(pos, list)
	for i in 0 ..< list.count {
		m := pick_next(list, i)
		if captures_only && m.score == 0 do break
		child := pos^
		make_move(&child, m)
		score := follow(search, pos, &child, depth, ply, alpha, beta)
		if search.stopped do return 0
		best = max(best, score)
		alpha = max(alpha, score)
		if alpha >= beta do break
	}
	return best
}

// Chooses a move for the side to move. `past` is the game so far, so the computer can avoid repeating itself.
choose_move :: proc(search: ^Searcher, pos: ^Position, past: []Position, level: Level, rng: ^u64) -> (choice: Move, ok: bool) {
	root := &search.lists[0]
	generate(pos, root)
	if root.count == 0 do return
	for i := root.count - 1; i > 0; i -= 1 { // so equal moves are not always played in the same order
		j := int(random(rng) % u64(i + 1))
		root.items[i], root.items[j] = root.items[j], root.items[i]
	}
	choice, ok = root.items[0], true
	if root.count == 1 do return
	order(pos, root)
	for i in 0 ..< root.count do pick_next(root, i)
	search.nodes, search.budget, search.stopped = 0, NODE_BUDGET[level], false

	for depth in 1 ..= MAX_DEPTH[level] {
		best, best_index := -2 * WIN, 0
		for i in 0 ..< root.count {
			child := pos^
			make_move(&child, root.items[i])
			alpha := max(best, -WIN)
			if level == .Easy do alpha = -WIN // the noise needs every move's real value
			score := follow(search, pos, &child, depth, 0, alpha, WIN)
			if search.stopped do break
			if child.outcome == .Playing && child.chain < 0 {
				key := position_key(&child)
				for &old in past do if position_key(&old) == key {
					score = 0
					break
				}
			}
			if level == .Easy && abs(score) < WIN - 100 do score += int(random(rng) % (2 * EASY_NOISE)) - EASY_NOISE
			if score > best do best, best_index = score, i
		}
		if search.stopped do break
		choice = root.items[best_index]
		copy(root.items[1:best_index + 1], root.items[:best_index]) // the best goes first next time
		root.items[0] = choice
		if abs(best) > WIN - 100 do break
	}
	return
}
