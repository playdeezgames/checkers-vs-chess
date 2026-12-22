// Browser layer: hands the board to the page and takes clicks. The page draws, plays sounds and paces the computer.
#+build js
package main

import "base:runtime"
import "versus:game"

foreign import page "page"
@(default_calling_convention = "contextless")
foreign page {
	present :: proc(board, marks: [^]u8, info: [^]i32) ---
}

// The page reads these by position; keep web/index.html in step.
Info :: enum { Side, Outcome, Mode, Moves, Last_From, Last_To, Last_Captured, Promoting_To, Computer_To_Move, Must_Jump, Checkers_Left, King_In_Danger, Chain, Second_Move, Can_Take_Back }

ctx: runtime.Context
state: game.Game

main :: proc() {
	ctx = context
	game.new_game(&state, .Two_Players, .Normal)
}

@(export)
step :: proc(dt: f64, c: runtime.Context) -> bool { return true }

@(export)
start_game :: proc "c" (mode, level: i32, seed: f64) {
	context = ctx
	state.rng = u64(seed)
	game.new_game(&state, game.Mode(clamp(mode, 0, 2)), game.Level(clamp(level, 0, 2)))
	show()
}

@(export)
click_square :: proc "c" (square: i32) {
	context = ctx
	game.click(&state, int(square))
	show()
}

@(export)
promote_to :: proc "c" (kind: i32) {
	context = ctx
	if kind < i32(game.Kind.Knight) || kind > i32(game.Kind.Queen) do return
	game.promote(&state, game.Kind(kind))
	show()
}

@(export)
cancel_promotion :: proc "c" () {
	context = ctx
	game.cancel_promotion(&state)
	show()
}

@(export)
computer_move :: proc "c" () {
	context = ctx
	game.computer_move(&state)
	show()
}

@(export)
take_back :: proc "c" () {
	context = ctx
	game.take_back(&state)
	show()
}

show :: proc() {
	pos := &state.pos
	info := [Info]i32{
		.Side = i32(pos.side),
		.Outcome = i32(pos.outcome),
		.Mode = i32(state.mode),
		.Moves = i32(len(state.past)),
		.Last_From = i32(pos.last_from),
		.Last_To = i32(pos.last_to),
		.Last_Captured = i32(pos.last_captured),
		.Promoting_To = i32(state.promoting_to),
		.Computer_To_Move = i32(game.computer_to_move(&state)),
		.Must_Jump = i32(game.must_jump(&state)),
		.Checkers_Left = i32(pos.checkers),
		.King_In_Danger = i32(game.king_in_danger(pos)),
		.Chain = i32(pos.chain),
		.Second_Move = i32(pos.second),
		.Can_Take_Back = i32(game.last_own_move(&state) >= 0),
	}
	marks := game.board_marks(&state)
	present(cast([^]u8)&pos.board, cast([^]u8)&marks, cast([^]i32)&info)
}
