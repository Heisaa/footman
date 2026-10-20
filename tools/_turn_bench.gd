extends SceneTree
## The turn, set: one man running at a pace along +x, asked at the turning
## point for a spot five metres away at an angle off his run. No match, only
## `SimPlayer.locomote` and `steer_to`, as the match drives them. For each pace
## and angle: how far past the turning point he carries on (the overrun, along
## his old run), how far sideways the turn swings him, the slowest he goes, and
## how long until he is back level with the turning point going his new way,
## and until he reaches the spot: steered onto it, and driven through it.
##
##   godot --headless --script res://tools/_turn_bench.gd -- [--exp Class.var=v,...]
##       [--agility 0.6] [--trace PACE,ANGLE]
##
## Reference: the 5-0-5 agility test (a run in, a 180 and five metres back) is
## about 2.2-2.5 s for footballers, the turn itself 0.6-0.8 s from about 5 m/s.

const PACES := [3.0, 5.0, 7.0]
const ANGLES := [0.0, 45.0, 90.0, 135.0, 180.0]
const AWAY := 5.0

var _agility := 0.6
var _trace := Vector2(-1.0, -1.0)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--exp": ToolExperiments.apply(v)
			"--agility": _agility = float(v)
			"--trace":
				var pa := v.split(",")
				_trace = Vector2(float(pa[0]), float(pa[1]))
	print("turn bench, agility %.2f, a spot %.0f m off at the angle" % [_agility, AWAY])
	print("   pace  angle | overrun  swing  slowest | level with the turn  at the spot  through it  predicted")
	for v in PACES:
		for a in ANGLES:
			var r := _turn(v, a)
			var thru := _turn(v, a, true)
			# Level with the turning point means nothing until the spot is behind him.
			var level := "%4.2f s" % r["level"] if a > 90.0 else "   -  "
			print("  %4.1f   %4.0f  |  %4.2f m  %4.2f m  %4.1f m/s |       %s          %4.2f s     %4.2f s     %4.2f s" % [
				v, a, r["over"], r["swing"], r["slowest"], level, r["spot"], thru["spot"], r["said"]])
	quit()


## `through`: driven at the spot flat out every tick, as a man racing to a
## point he runs through, rather than steered onto it (`steer_to` brakes him
## onto it, which is a stop and not a turn).
func _turn(pace: float, angle_deg: float, through := false) -> Dictionary:
	var attrs := SimAttributes.new()
	attrs.pace = 0.7
	attrs.acceleration = 0.7
	attrs.agility = _agility
	var p := SimPlayer.new()
	p.configure(0, SimConsts.TEAM_HOME, SimRole.CM, attrs, "Bench")
	p.refresh_caps()
	p.pos = Vector3.ZERO
	p.vel = Vector3(pace, 0.0, 0.0)
	p.facing = 0.0
	var ang := deg_to_rad(angle_deg)
	var dir := Vector3(cos(ang), 0.0, sin(ang))
	var spot := dir * AWAY
	# The race predictor's time to the spot, from the same start (to within
	# the 0.4 m the arrival is counted at).
	var said := SimValueField.time_to_arrive(p, spot - dir * 0.4)
	var over := 0.0
	var swing := 0.0
	var slowest := pace
	var level := -1.0
	var came_round := false
	var at_spot := -1.0
	var trace := is_equal_approx(_trace.x, pace) and is_equal_approx(_trace.y, angle_deg) and not through
	for i in 300:
		if through:
			p.desired_vel = SimConsts.horizontal(spot - p.pos).normalized() * p.max_speed()
		else:
			p.steer_to(spot, INF, 0.25)
		p.locomote(SimConsts.DT)
		var t := float(i + 1) * SimConsts.DT
		var along := p.pos.x
		# Past the turning point along his old run, and off the straight line
		# from the turning point to the spot: the room the turn took.
		if angle_deg >= 90.0:
			over = maxf(over, along)
		swing = maxf(swing, absf(p.pos.x * dir.z - p.pos.z * dir.x) if p.pos.dot(dir) < AWAY - 0.5 else 0.0)
		# The slowest he goes in the turn: until his run points at the spot.
		if not came_round:
			slowest = minf(slowest, p.vel.length())
			came_round = p.vel.length() > 0.1 and SimConsts.horizontal(p.vel).angle_to(spot - p.pos) < deg_to_rad(20.0)
		if level < 0.0 and p.pos.dot(dir) > 0.0 and p.vel.dot(dir) > 0.5 and t > 0.05:
			level = t
		if at_spot < 0.0 and SimConsts.horizontal_length(p.pos - spot) < 0.4:
			at_spot = t
		if trace and i % 3 == 0:
			print("    %.2f s  (%.2f, %.2f)  %.2f m/s  facing %.0f" % [t, p.pos.x, p.pos.z, p.vel.length(), rad_to_deg(p.facing)])
		if at_spot >= 0.0:
			break
	return {"over": over, "swing": swing, "slowest": slowest, "level": level, "spot": at_spot, "said": said}
