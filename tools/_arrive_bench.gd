extends SceneTree
## `SimValueField.time_to_arrive` against the body that has to make the run.
##
## Every chase, intercept and pass-reach question asks the predictor; the legs
## answer with `SimPlayer.locomote`. A man running at V0 is sent to a point D
## metres away at an angle off his run, and the time the predictor said is set
## beside the time the body took to get within half a metre -- with nothing to
## look at, and with his eyes held on a ball beside the point, as a receiver's
## are. No match is played; the man is one of seed 1's.
##
##   godot --headless --script res://tools/_arrive_bench.gd

const ANGLES := [0.0, 45.0, 90.0, 135.0, 180.0]
const SPEEDS := [0.0, 3.0, 6.0]
const DISTANCES := [3.0, 8.0]


func _initialize() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 1
	var m := SimRunner.build(opts)
	var p: SimPlayer = m.ctx.players[7]
	print("man %d: top %.1f m/s, accel %.1f, decel %.1f" % [p.id, p.max_speed(), p.max_accel(), p.max_decel()])
	print("%6s %6s %6s   %8s %8s %8s   %8s" % ["v0", "angle", "dist", "said", "body", "looking", "error"])
	for v0 in SPEEDS:
		for ang in ANGLES:
			for d in DISTANCES:
				var said := _said(p, v0, ang, d)
				var plain := _run(p, v0, ang, d, false)
				var look := _run(p, v0, ang, d, true)
				print("%6.1f %6.0f %6.1f   %8.2f %8.2f %8.2f   %+7.2f" % [v0, ang, d, said, plain, look, look - said])
	quit()


static func _setup(p: SimPlayer, v0: float) -> void:
	p.pos = Vector3.ZERO
	p.vel = Vector3(v0, 0.0, 0.0)
	p.facing = 0.0
	p.body_slaved = true
	p.look_target = Vector3.INF
	p.desired_vel = Vector3.ZERO
	p.recovery_ticks = 0


static func _point(ang: float, d: float) -> Vector3:
	var a := deg_to_rad(ang)
	return Vector3(cos(a) * d, 0.0, sin(a) * d)


static func _said(p: SimPlayer, v0: float, ang: float, d: float) -> float:
	_setup(p, v0)
	return SimValueField.time_to_arrive(p, _point(ang, d), 0.0)


static func _run(p: SimPlayer, v0: float, ang: float, d: float, looking: bool) -> float:
	_setup(p, v0)
	var target := _point(ang, d)
	for i in 600:
		if p.pos.distance_to(target) < 0.5:
			return float(i) * SimConsts.DT
		if looking:
			# A ball two metres beyond the point, coming in.
			p.look_target = target + (target - p.pos).normalized() * 2.0
		p.steer_to(target, INF, 0.2)
		p.locomote(SimConsts.DT)
	return INF
