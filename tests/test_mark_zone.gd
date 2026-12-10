class_name TestMarkZone
extends SimTestCase
## Whose man an opponent is (`SimMovement._assign_mark`, `_claimed_from`).
## A marker's zone is round his station and not round the point he was last
## sent to; the man he has he keeps a little beyond its edge and then lets
## go; and a man whose marker has stepped away on another errand is still
## that marker's for a moment.


func run() -> void:
	_the_zone_is_round_his_station()
	_he_keeps_his_man_a_little_beyond_its_edge()
	_a_man_is_his_markers_for_a_moment_after_he_leaves()


## A settled match with everybody away but one home midfielder and two of
## theirs, nobody a threat and nobody marking: [ctx, marker, a, b].
func _stage() -> Array:
	var ctx := TestByline._settled_match().ctx
	ctx.belief_ticks.fill(-1)
	var marker: SimPlayer = null
	var theirs: Array[SimPlayer] = []
	for p in ctx.players:
		if not p.on_pitch or p.is_keeper:
			continue
		p.marking_target = -1
		p.errand = SimMovement.Errand.STATION
		if p.team == SimConsts.TEAM_HOME and marker == null and p.role == SimRole.CM:
			marker = p
		elif p.team == SimConsts.TEAM_AWAY and theirs.size() < 2:
			theirs.append(p)
	if marker == null or theirs.size() < 2:
		return []
	TestByline._clear_pitch(ctx, SimConsts.TEAM_HOME, [marker.id, theirs[0].id, theirs[1].id])
	ctx.player_threat.resize(ctx.players.size())
	ctx.player_threat.fill(0.0)
	return [ctx, marker, theirs[0], theirs[1]]


func _the_zone_is_round_his_station() -> void:
	var stage := _stage()
	check(not stage.is_empty(), "the side has a midfielder and they have two men")
	if stage.is_empty():
		return
	var ctx: SimContext = stage[0]
	var p: SimPlayer = stage[1]
	var a: SimPlayer = stage[2]
	var b: SimPlayer = stage[3]
	var dir := ctx.pitch.attack_dir(p.team)
	# His station, and the point he was last sent to fifteen metres up the
	# pitch from it: one of theirs ten metres from each, on the far sides.
	var station := Vector3(10.0 * dir, 0.0, 0.0)
	p.pos = station
	p.move_target = station + Vector3(15.0 * dir, 0.0, 0.0)
	a.pos = station - Vector3(10.0 * dir, 0.0, 0.0)
	b.pos = p.move_target + Vector3(10.0 * dir, 0.0, 0.0)
	check_equal(SimMovement._assign_mark(ctx, p, station), a.id, "his man is the one in his station's zone")
	# With nobody in it he has nobody, whoever stands by where he was sent.
	a.pos = station - Vector3(40.0 * dir, 0.0, 0.0)
	check_equal(SimMovement._assign_mark(ctx, p, station), -1, "and with that man gone, nobody: the other is out of it")


func _he_keeps_his_man_a_little_beyond_its_edge() -> void:
	var stage := _stage()
	if stage.is_empty():
		return
	var ctx: SimContext = stage[0]
	var p: SimPlayer = stage[1]
	var a: SimPlayer = stage[2]
	var b: SimPlayer = stage[3]
	var dir := ctx.pitch.attack_dir(p.team)
	var station := Vector3(10.0 * dir, 0.0, 0.0)
	p.pos = station
	p.move_target = station
	b.pos = station + Vector3(60.0 * dir, 0.0, 0.0)
	# A stride past the edge of the zone.
	var past := SimMovement.MARK_ZONE + SimMovement.MARK_KEEP * 0.5
	a.pos = station + Vector3(0.0, 0.0, past)
	check_equal(SimMovement._assign_mark(ctx, p, station), -1, "a man a stride past the edge is not picked up")
	p.marking_target = a.id
	check_equal(SimMovement._assign_mark(ctx, p, station), a.id, "the man he has is kept there")
	a.pos = station + Vector3(0.0, 0.0, SimMovement.MARK_ZONE + SimMovement.MARK_KEEP + 1.0)
	check_equal(SimMovement._assign_mark(ctx, p, station), -1, "and let go further out")
	# Let go, he is nobody's: back a stride past the edge he is not picked up.
	ctx.possession_team = SimConsts.TEAM_AWAY
	SimMovement._defensive_adjust(ctx, p, station)
	check_equal(p.marking_target, -1, "a marker with no man has no man to keep")
	a.pos = station + Vector3(0.0, 0.0, past)
	check_equal(SimMovement._assign_mark(ctx, p, station), -1, "so the man he let go has to come back inside it")


func _a_man_is_his_markers_for_a_moment_after_he_leaves() -> void:
	var stage := _stage()
	if stage.is_empty():
		return
	var ctx: SimContext = stage[0]
	var p: SimPlayer = stage[1]
	var a: SimPlayer = stage[2]
	var dir := ctx.pitch.attack_dir(p.team)
	var q: SimPlayer = null
	for id in ctx.teammate_ids(p.team):
		var other := ctx.players[id]
		if other != p and other.on_pitch and not other.is_keeper:
			q = other
			break
	check(q != null, "he has a teammate")
	if q == null:
		return
	# The teammate two metres from his man, this man ten.
	a.pos = Vector3(10.0 * dir, 0.0, 0.0)
	q.pos = a.pos + Vector3(2.0, 0.0, 0.0)
	p.pos = a.pos - Vector3(10.0, 0.0, 0.0)
	q.marking_target = a.id
	q.errand = SimMovement.Errand.MARK
	q.mark_tick = ctx.tick_index
	check(SimMovement._claimed_from(ctx, p, a), "a man a teammate marks is that teammate's")
	# The teammate steps toward a loose ball.
	q.errand = SimMovement.Errand.CHASE
	ctx.tick_index += 6
	check(SimMovement._claimed_from(ctx, p, a), "and still his the moment he steps away")
	# Unless this man is plainly the nearer, as with a marker who had stayed.
	q.pos = a.pos + Vector3(20.0, 0.0, 0.0)
	check(not SimMovement._claimed_from(ctx, p, a), "a marker gone far from him has not kept him")
	q.pos = a.pos + Vector3(2.0, 0.0, 0.0)
	ctx.tick_index += int(SimMovement.MARK_HOLD * SimConsts.TICK_HZ)
	check(not SimMovement._claimed_from(ctx, p, a), "nor one gone longer than a moment")
	# Back marking him, he has him again.
	q.errand = SimMovement.Errand.MARK
	check(SimMovement._claimed_from(ctx, p, a), "back on him, he is his")
