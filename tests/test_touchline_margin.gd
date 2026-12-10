class_name TestTouchlineMargin
extends SimTestCase
## How near the touchline a man stands who is not on a run is the plan's to
## say (`SimTactics.touchline_margin`, `SimShape.in_from_touchline`): his
## station and the outlet he holds wide stay that far in, a wide plan nearer
## the line than a narrow one, and a full-back building out of his own half
## still takes the line.


func run() -> void:
	_the_plan_sets_the_margin()
	_a_station_stays_inside_it()
	_the_back_line_building_out_takes_the_line()
	_the_outlet_wide_is_on_it()


func _match() -> SimContext:
	var ctx := TestByline._settled_match().ctx
	ctx.belief_ticks.fill(-1)
	ctx.possession_team = SimConsts.TEAM_HOME
	ctx.possession_player = -1
	ctx.shape_phase[SimConsts.TEAM_HOME] = 1.0
	ctx.shape_phase[SimConsts.TEAM_AWAY] = 0.0
	return ctx


func _home(ctx: SimContext, role: int) -> SimPlayer:
	for id in ctx.teammate_ids(SimConsts.TEAM_HOME):
		var p := ctx.players[id]
		if p.on_pitch and not p.is_keeper and p.role == role:
			return p
	return null


func _the_plan_sets_the_margin() -> void:
	var wide := SimTactics.new()
	wide.width = 1.0
	var neutral := SimTactics.new()
	var narrow := SimTactics.new()
	narrow.width = 0.0
	check_less(wide.touchline_margin(), neutral.touchline_margin(), "a wide plan stands its men nearer the line than a neutral one")
	check_less(neutral.touchline_margin(), narrow.touchline_margin(), "and a narrow plan further in")
	check_greater(neutral.touchline_margin(), 3.0, "a neutral plan's widest man is not on the line")


func _a_station_stays_inside_it() -> void:
	var ctx := _match()
	var p := _home(ctx, SimRole.WIDE)
	check(p != null, "the side has a wide man")
	if p == null:
		return
	var tactics := ctx.tactics(p.team)
	# The ball on the touchline of his flank, up the pitch: the slide with the
	# ball and the formation's width together are past the line.
	var flank := signf(ctx.pitch.orient(p.team, SimShape.shape_position(ctx, p)).z)
	var ball := ctx.pitch.orient(p.team, Vector3(20.0, 0.0, flank * (ctx.pitch.half_width - 0.5)))
	var station := ctx.pitch.orient(p.team, SimShape.shape_position(ctx, p, ball, 1.0))
	var margin := SimShape.margin_at(ctx.pitch, tactics, 0.0)
	check_near(ctx.pitch.half_width - station.z * flank, margin, 0.01, "with the ball on his touchline his station is the plan's margin in from it")
	# A wide plan lets him out to the line.
	tactics.width = 1.0
	var out := ctx.pitch.orient(p.team, SimShape.shape_position(ctx, p, ball, 1.0))
	check_greater(out.z * flank, station.z * flank + 2.0, "a wide plan stands him some metres nearer it")
	tactics.width = 0.5


func _the_back_line_building_out_takes_the_line() -> void:
	var ctx := _match()
	var back := _home(ctx, SimRole.FB)
	var winger := _home(ctx, SimRole.WIDE)
	check(back != null and winger != null, "the side has a full-back and a wide man")
	if back == null or winger == null:
		return
	var tactics := ctx.tactics(back.team)
	var deep := -ctx.pitch.half_length * 0.8
	check_near(SimShape.build_out(ctx, back, deep, 1.0), 1.0, 1e-6, "a full-back with the ball deep in his own half is building out")
	check_near(SimShape.build_out(ctx, back, 10.0, 1.0), 0.0, 1e-6, "not with it in theirs")
	check_near(SimShape.build_out(ctx, back, deep, 0.0), 0.0, 1e-6, "nor with the ball theirs")
	check_near(SimShape.build_out(ctx, winger, deep, 1.0), 0.0, 1e-6, "and a wide man never is")
	check_near(SimShape.margin_at(ctx.pitch, tactics, 1.0), SimShape.BUILD_OUT_MARGIN, 0.01, "building out, the margin is the touchline's own")
	check_less(SimShape.margin_at(ctx.pitch, tactics, 1.0), SimShape.margin_at(ctx.pitch, tactics, 0.0), "which is nearer the line than the plan's")


func _the_outlet_wide_is_on_it() -> void:
	var ctx := _match()
	var p := _home(ctx, SimRole.WIDE)
	if p == null:
		return
	var dir := ctx.pitch.attack_dir(p.team)
	TestByline._clear_pitch(ctx, p.team, [p.id])
	var flank := signf(SimShape.shape_position(ctx, p).z)
	# The ball in the middle a little behind him, and he twenty metres off it.
	var ball := Vector3(-5.0 * dir, 0.0, 0.0)
	ctx.shape_ball = ball
	p.pos = Vector3(0.0, 0.0, flank * 20.0)
	var point := SimOfferPoints.wide_point(ctx, p, p.team, ball)
	check(point != Vector3.INF, "a wide man with the ball in the middle has an outlet to hold")
	if point == Vector3.INF:
		return
	check_near(ctx.pitch.half_width - point.z * flank, SimShape.margin_of(ctx, p), 0.01, "and it is the plan's margin in from the line")
	ctx.tactics(p.team).width = 1.0
	var out := SimOfferPoints.wide_point(ctx, p, p.team, ball)
	check(out != Vector3.INF and out.z * flank > point.z * flank + 2.0, "a wide plan holds it some metres nearer the line")
	ctx.tactics(p.team).width = 0.5
