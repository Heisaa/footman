class_name TestStationGates
extends SimTestCase
## The three adjustments made to a station with the ball come on and go off
## with the point moving at `SimShape.GATE_PACE` and not in one recompute:
## the shoulder run, the link and the support step (`SimShape.gate`). Held,
## each takes him the metres it is for; its condition changing between two
## recomputes moves his point what a sprint covers in a tenth of a second,
## where as a line it moved it the whole way; and a man who has not been
## asked for a while gets what the conditions say at once.

## The ticks between two recomputes of one man.
const RECOMPUTE := SimConsts.OFF_BALL_DECISION_TICKS
## What each is worth to him held on, at the least, in metres.
const STEP := 2.5


func run() -> void:
	_the_gate_moves_at_its_pace()
	_support_goes_off_in_time()
	_the_shoulder_comes_on_in_time()
	_the_link_comes_on_in_time()


## How far a gate's point goes between two recomputes, and that with a
## little over for a station that has itself moved a stride.
func _stride() -> float:
	return SimShape.GATE_PACE * float(RECOMPUTE) * SimConsts.DT


func _small() -> float:
	return _stride() + 0.1


## A settled match with every believed position the real one, the home side's
## ball, and its phase fully the side in possession.
func _match() -> SimContext:
	var ctx := TestByline._settled_match().ctx
	ctx.belief_ticks.fill(-1)
	ctx.possession_team = SimConsts.TEAM_HOME
	ctx.possession_player = -1
	ctx.shape_phase[SimConsts.TEAM_HOME] = 1.0
	ctx.shape_phase[SimConsts.TEAM_AWAY] = 0.0
	return ctx


func _home(ctx: SimContext, roles: Array) -> SimPlayer:
	for id in ctx.teammate_ids(SimConsts.TEAM_HOME):
		var p := ctx.players[id]
		if p.on_pitch and not p.is_keeper and p.role in roles:
			return p
	return null


func _the_gate_moves_at_its_pace() -> void:
	var ctx := _match()
	var p := _home(ctx, [SimRole.CM, SimRole.DM, SimRole.CB])
	var which := SimShape.Gate.SUPPORT
	# An adjustment of four metres: a recompute's share of it is a stride.
	var length := 4.0
	var share := _stride() / length
	# Not asked before: what the conditions say.
	check_near(SimShape.gate(ctx, p, which, true, length), 1.0, 1e-6, "a man not asked before is on at once")
	# Shut, it goes off a recompute's share at a time.
	ctx.tick_index += RECOMPUTE
	check_near(SimShape.gate(ctx, p, which, false, length), 1.0 - share, 1e-5, "shut, the point goes back a stride")
	# Asked twice on one tick, it does not move twice.
	check_near(SimShape.gate(ctx, p, which, false, length), 1.0 - share, 1e-5, "asked again on the same tick it has not moved")
	var asked := 1
	while SimShape.gate(ctx, p, which, false, length) > 0.0 and asked < 1000:
		ctx.tick_index += RECOMPUTE
		asked += 1
	check_near(float(asked - 1) * float(RECOMPUTE) * SimConsts.DT, length / SimShape.GATE_PACE, 0.11,
		"and is off in the time the pace takes over its length")
	# Back on the same way.
	ctx.tick_index += RECOMPUTE
	check_near(SimShape.gate(ctx, p, which, true, length), share, 1e-5, "open again, it comes on a stride")
	# Twice as long takes twice the time: the point's pace is the same.
	ctx.tick_index += RECOMPUTE
	var after := SimShape.gate(ctx, p, which, false, length * 2.0)
	check_near((share - after) * length * 2.0, _stride(), 1e-4, "an adjustment twice as long moves its point the same stride")
	# Left alone past `GATE_STALE`, it is what the conditions say.
	ctx.tick_index += int(SimShape.GATE_STALE * SimConsts.TICK_HZ) + RECOMPUTE
	check_near(SimShape.gate(ctx, p, which, true, length), 1.0, 1e-6, "not asked for a while, he is on at once")
	# One gate is not another's.
	check_near(SimShape.gate(ctx, p, SimShape.Gate.LINK, false, length), 0.0, 1e-6, "and each gate is its own")


## The point `call` names once it has been asked with nothing changing for
## longer than a gate takes: four seconds, thirty metres at its pace.
func _held(ctx: SimContext, call: Callable) -> Vector3:
	var out: Vector3 = call.call()
	for i in int(4.0 * SimConsts.TICK_HZ / RECOMPUTE):
		ctx.tick_index += RECOMPUTE
		out = call.call()
	return out


func _support_goes_off_in_time() -> void:
	var ctx := _match()
	var dir := ctx.pitch.attack_dir(SimConsts.TEAM_HOME)
	var p := _home(ctx, [SimRole.CM, SimRole.DM, SimRole.FB, SimRole.CB])
	ctx.shape_ball = Vector3.ZERO
	# A station level with the ball and twenty metres across from it, and the
	# same station a stride past the line ahead of it.
	var level := Vector3(5.9 * dir, 0.0, 20.0)
	var past := Vector3(6.1 * dir, 0.0, 20.0)
	var held := _held(ctx, func() -> Vector3: return SimMovement._support_adjust(ctx, p, level))
	check_greater(SimConsts.horizontal_length(held - level), STEP, "held short of the line he comes some metres")
	check_less(SimConsts.horizontal_length(held), SimConsts.horizontal_length(level), "toward the ball")
	check(p.errand == SimMovement.Errand.SUPPORT, "and the errand is named")
	# The station a stride further on at the next recompute.
	ctx.tick_index += RECOMPUTE
	var next := SimMovement._support_adjust(ctx, p, past)
	var moved := SimConsts.horizontal_length((next - past) - (held - level))
	check_less(moved, _small(), "a stride past the line takes a sprinter's stride off the step, not the step")
	check_greater(moved, 0.01, "which is something")
	check_greater(SimConsts.horizontal_length(next - past), STEP, "and he is still coming short")
	# And off in time.
	var gone := _held(ctx, func() -> Vector3: return SimMovement._support_adjust(ctx, p, past))
	check_near(SimConsts.horizontal_length(gone - past), 0.0, 1e-5, "held past the line, he is on his station")
	# The ball coming to him is the same: it goes off in time.
	held = _held(ctx, func() -> Vector3: return SimMovement._support_adjust(ctx, p, level))
	ctx.tick_index += RECOMPUTE
	ctx.possession_player = p.id
	var his := SimMovement._support_adjust(ctx, p, level)
	check_less(SimConsts.horizontal_length(his - held), _small(), "nor does the ball at his feet move his point at once")
	ctx.possession_player = -1


## The forward's station eight metres short of halfway, their side back in
## our half so the line is the halfway line, and the ball `ball_x` up the
## pitch, the live one and the shape's.
func _shoulder(ctx: SimContext, p: SimPlayer, ball_x: float) -> Vector3:
	var dir := ctx.pitch.attack_dir(p.team)
	ctx.shape_ball = Vector3(ball_x * dir, 0.0, 0.0)
	ctx.ball.reset(Vector3(ball_x * dir, SimConsts.BALL_RADIUS, 0.0))
	return SimMovement._run_in_behind(ctx, p, Vector3(-8.0 * dir, 0.0, 0.0))


func _the_shoulder_comes_on_in_time() -> void:
	var ctx := _match()
	var dir := ctx.pitch.attack_dir(SimConsts.TEAM_HOME)
	var p := _home(ctx, [SimRole.ST, SimRole.WIDE])
	check(p != null, "the side has a forward")
	if p == null:
		return
	TestByline._clear_pitch(ctx, SimConsts.TEAM_HOME, [p.id])
	var shape := Vector3(-8.0 * dir, 0.0, 0.0)
	var line := -ctx.pitch.half_length * 0.1
	p.pos = Vector3((line - 5.0) * dir, 0.0, 0.0)
	# Play short of the line for a while: his station, no run.
	var off := _held(ctx, func() -> Vector3: return _shoulder(ctx, p, line - 0.1))
	check_near(SimConsts.horizontal_length(off - shape), 0.0, 1e-6, "held short of the line he is on his station")
	check(not p.making_run, "and on no run")
	# The ball a stride over it at the next recompute.
	ctx.tick_index += RECOMPUTE
	var next := _shoulder(ctx, p, line + 0.1)
	check_near(SimConsts.horizontal_length(next - shape), _stride(), 0.01, "the ball over the line moves his point a sprinter's stride, not the run")
	check(p.making_run and p.errand == SimMovement.Errand.SHOULDER, "and he is on the run from that recompute")
	var on := _held(ctx, func() -> Vector3: return _shoulder(ctx, p, line + 0.1))
	check_greater((on.x - shape.x) * dir, STEP, "held over the line, the run is some metres up the pitch")
	# And back.
	ctx.tick_index += RECOMPUTE
	var back := _shoulder(ctx, p, line - 0.1)
	check_near(SimConsts.horizontal_length(back - on), _stride(), 0.01, "the ball back over it takes a stride of the run away")
	check(not p.making_run, "and he is off the run at once")


## Their midfield and their back line set `gap` metres apart, and the shape's
## ball `ahead` metres short of the pocket between them.
func _link(ctx: SimContext, p: SimPlayer, shape: Vector3, gap: float, ahead: float) -> Vector3:
	var dir := ctx.pitch.attack_dir(SimConsts.TEAM_HOME)
	var back := 30.0
	for id in ctx.opponent_ids(SimConsts.TEAM_HOME):
		var o := ctx.players[id]
		if not o.on_pitch or o.is_keeper:
			continue
		if o.role == SimRole.CB or o.role == SimRole.FB:
			o.pos = Vector3(back * dir, 0.0, o.pos.z)
		elif o.role == SimRole.DM or o.role == SimRole.CM or o.role == SimRole.AM:
			o.pos = Vector3((back - gap) * dir, 0.0, o.pos.z)
		else:
			o.pos = Vector3(0.0, 0.0, o.pos.z)
	var pocket: float = minf(back - gap * 0.5, back - SimShape.LINK_ONSIDE)
	ctx.shape_ball = Vector3((pocket - ahead) * dir, 0.0, 0.0)
	return SimShape.link_station(ctx, p, shape)


func _the_link_comes_on_in_time() -> void:
	var ctx := _match()
	var dir := ctx.pitch.attack_dir(SimConsts.TEAM_HOME)
	var p := _home(ctx, [SimRole.AM, SimRole.CM])
	check(p != null, "the side has a link player")
	if p == null:
		return
	var shape := Vector3(-5.0 * dir, 0.0, 0.0)
	var gap := SimOfferPoints.POCKET_GAP
	var off := _held(ctx, func() -> Vector3: return _link(ctx, p, shape, gap - 0.1, 12.0))
	check_near(SimConsts.horizontal_length(off - shape), 0.0, 1e-6, "held with the gap between their lines shut he is on his station")
	ctx.tick_index += RECOMPUTE
	var next := _link(ctx, p, shape, gap + 0.1, 12.0)
	check_near(SimConsts.horizontal_length(next - shape), _stride(), 0.01,
		"the gap opening moves his point a sprinter's stride, not into the pocket")
	var on := _held(ctx, func() -> Vector3: return _link(ctx, p, shape, gap + 0.1, 12.0))
	check_greater((on.x - shape.x) * dir, STEP, "held open, he stands some metres up into it")
	# The pocket a stride too far ahead of the ball to be a pass.
	var far := SimShape.LINK_AHEAD_MAX
	on = _held(ctx, func() -> Vector3: return _link(ctx, p, shape, gap + 4.0, far - 0.1))
	ctx.tick_index += RECOMPUTE
	next = _link(ctx, p, shape, gap + 4.0, far + 0.1)
	check_near(SimConsts.horizontal_length(next - on), _stride(), 0.01,
		"nor does the pocket a stride too far ahead send him back at once")
	var gone := _held(ctx, func() -> Vector3: return _link(ctx, p, shape, gap + 4.0, far + 0.1))
	check_near(SimConsts.horizontal_length(gone - shape), 0.0, 1e-5, "held too far ahead, he is on his station")
