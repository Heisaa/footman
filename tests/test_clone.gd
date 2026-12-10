class_name TestClone
extends SimTestCase
## A cloned match plays on exactly as the original would have (`SimClone`).
##
## Three runs of one seed. A baseline played straight through; a second played
## to the tick and cloned there; the clone played on first, then the original.
## The clone's whole state must equal the original's when it is taken
## (`SimClone.fingerprint`), and all three must agree tick by tick and in their
## whole state at the end. The clone differing says the
## copy missed a field; the original differing after the clone has run says the
## two share something, or a static carried state from one to the other -- the
## rule `SimClone` rests on.
##
## Taken twice: in open play, and at the first dead ball after it, where the
## restart's pending state and the fetcher are live.

const SEED := 4242
const AT := 1500
const ON := 900


func run() -> void:
	_plays_on_identically(AT, false)
	_plays_on_identically(AT, true)
	_a_dictionary_held_twice_stays_one()


## The open shot is its own event in the log (`SimTouch._log_shot`): the
## referee's verdict is written on the one and read off the other. Copied as
## two, a clone taken with a shot in the air logs that shot without its fate.
func _a_dictionary_held_twice_stays_one() -> void:
	var m := _build()
	for _i in 30:
		m.tick()
	var record := {"p": 3, "note": "a shot in the air"}
	m.ctx.telemetry.events.append(record)
	m.ctx.active_shot = record
	var c := SimClone.of_match(m)
	check(is_same(c.ctx.active_shot, c.ctx.telemetry.events[-1]), "a dictionary held twice in the match is one dictionary in the clone")
	check(not is_same(c.ctx.active_shot, record), "and not the original's")
	check_equal(SimClone.fingerprint(c), SimClone.fingerprint(m), "the clone's fingerprint is the match's")
	var read := SimClone.from_bytes(SimClone.to_bytes(m))
	check(is_same(read.ctx.active_shot, read.ctx.telemetry.events[-1]), "and one dictionary in the match read back from bytes")
	check_equal(SimClone.fingerprint(read), SimClone.fingerprint(m), "with the match's fingerprint")
	c.ctx.active_shot = c.ctx.active_shot.duplicate()
	check(SimClone.fingerprint(c) != SimClone.fingerprint(m), "the fingerprint tells one dictionary held twice from two that read alike")


func _plays_on_identically(at: int, dead_ball: bool) -> void:
	var where := "at a dead ball" if dead_ball else "in open play"
	var a := _build()
	var b := _build()
	_play_to(a, at, dead_ball)
	_play_to(b, at, dead_ball)
	var from := a.ctx.tick_index
	check_equal(b.ctx.tick_index, from, "both runs reach the same tick %s" % where)
	check(dead_ball == not a.ctx.in_play, "the clone is taken %s" % where)
	var c := SimClone.of_match(b)
	check_equal(SimClone.fingerprint(c), SimClone.fingerprint(b), "the clone is the match to the bit %s" % where)
	var read := SimClone.from_bytes(SimClone.to_bytes(b))
	check_equal(SimClone.fingerprint(read), SimClone.fingerprint(b), "the match read back from bytes is the match %s" % where)
	check(c != b and c.ctx != b.ctx and c.ctx.ball != b.ctx.ball and c.ctx.players[0] != b.ctx.players[0],
		"the clone shares no object with the original")
	check(c.ctx.players[0].team == b.ctx.players[0].team and c.ctx.teams[0].players.has(c.ctx.players[0]) \
		== b.ctx.teams[0].players.has(b.ctx.players[0]), "what was shared within the match is shared within the clone")
	var baseline := _record(a)
	var cloned := _record(c)
	var reread := _record(read)
	var original := _record(b)
	check_equal(_first_difference(reread, baseline), -1, "the match read back plays on as the match does %s" % where)
	check_equal(_first_difference(cloned, baseline), -1,
		"the clone plays on as the match does %s (first differing tick from t%d)" % [where, from])
	check_equal(_first_difference(original, baseline), -1,
		"the original is untouched by its clone having played %s" % where)
	var played := SimClone.fingerprint(a)
	check_equal(SimClone.fingerprint(c), played, "the clone played on is the match played on, to the bit, %s" % where)
	check_equal(SimClone.fingerprint(b), played, "so is the original %s" % where)
	check_equal(SimClone.fingerprint(read), played, "and the match read back %s" % where)
	check_equal(c.ctx.telemetry.digest(), a.ctx.telemetry.digest(), "the clone's event log %s" % where)
	check_equal(b.ctx.telemetry.digest(), a.ctx.telemetry.digest(), "the original's event log %s" % where)


func _build() -> SimMatch:
	var opts := SimRunner.Options.new()
	opts.seed_value = SEED
	opts.minutes = 90.0
	return SimRunner.build(opts)


func _play_to(m: SimMatch, at: int, dead_ball: bool) -> void:
	while m.ctx.tick_index < at:
		m.tick()
	if dead_ball:
		while m.ctx.in_play and not m.finished:
			m.tick()
	else:
		while not m.ctx.in_play and not m.finished:
			m.tick()


## Every tick's bodies and ball, exactly, and the generator's state at the end.
func _record(m: SimMatch) -> Array:
	var out := []
	var snap := SimSnapshot.new()
	for _i in ON:
		m.tick()
		m.write_snapshot(snap)
		out.append([snap.tick, snap.player_pos.duplicate(), snap.player_vel.duplicate(),
			snap.player_facing.duplicate(), snap.ball_pos, snap.ball_vel, snap.ball_spin, snap.player_anim.duplicate()])
	out.append([m.ctx.rng.unit_float(), m.ctx.rng.unit_float()])
	return out


func _first_difference(x: Array, y: Array) -> int:
	for i in mini(x.size(), y.size()):
		if x[i] != y[i]:
			return int(x[i][0]) if x[i].size() > 2 else i
	return -1 if x.size() == y.size() else mini(x.size(), y.size())
