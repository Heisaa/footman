extends SceneTree
## Carries at a man, in matches. At every decision of an outfield player
## moving with the ball: the carry on along his run -- how far its touch sends
## the ball (`landing`), how far off the first opponent in that lane stands
## (`SimMovement.carry_pace_for`'s lane), what its lane was priced
## (`SimPassModel.lane_survival`) -- and what he chose instead.
##
##   godot --headless --script res://tools/_run_at_probe.gd -- [--seeds 1,2]
##       [--minutes 10] [--exp Class.var=v,...] [--list]
##
## One `SUM` line a seed, to add up: decisions at pace; with a man in the lane
## inside `NEAR`; of those, the touch reaches him, its lane under a half, and
## what was picked (on along his run, across, back, pass, shot, hold); then
## the same picks with nobody in the lane. `--list` prints every decision
## where the touch reaches the man.

const PACE := 2.5
const NEAR := 12.0
const REACH := 1.5
const PICKS := ["on", "across", "back", "pass", "shot", "hold"]

var _deciding: SimPlayer = null


func _initialize() -> void:
	var seeds := [1]
	var minutes := 10.0
	var list := false
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds": seeds = Array(v.split(",")).map(func(x): return int(x))
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
			"--list": list = true
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: _deciding = p
	SimCarryOptions.debug_parts = true
	for s in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(s)
		opts.minutes = minutes
		opts.trace = false
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var at_pace := 0
		var manned := 0
		var reaches := 0
		var blocked := 0
		var picks_man := [0, 0, 0, 0, 0, 0]
		var picks_reach := [0, 0, 0, 0, 0, 0]
		var picks_free := [0, 0, 0, 0, 0, 0]
		var free := 0
		while not m.finished:
			_deciding = null
			m.tick()
			var p := _deciding
			if p == null or p.is_keeper or SimDecision._last_pick < 0 \
					or SimDecision._last_pick >= SimDecision.candidates.size():
				continue
			var vel := SimConsts.horizontal(p.vel)
			if vel.length() < PACE:
				continue
			var heading := vel.normalized()
			var ball := ctx.ball.ground_pos()
			# The carry on along his run: the ordinary probe nearest his heading.
			var on: Dictionary = {}
			var best := cos(deg_to_rad(30.0))
			for c in SimDecision.candidates:
				if int(c["action"]) != SimDecision.Action.DRIBBLE or not c.has("landing") or not c.has("parts"):
					continue
				var along: float = Vector3(c["dir"]).dot(heading)
				if along > best:
					best = along
					on = c
			if on.is_empty():
				continue
			at_pace += 1
			var man := INF
			for j in ctx.opponent_ids(p.team):
				var o: SimPlayer = ctx.players[j]
				if not o.on_pitch or o.is_keeper:
					continue
				var to := SimConsts.horizontal(o.pos - ball)
				var along := to.dot(heading)
				if along <= 0.0 or along >= man:
					continue
				if absf(to.x * -heading.z + to.z * heading.x) > SimMovement.CARRY_LANE:
					continue
				man = along
			var picked: Dictionary = SimDecision.candidates[SimDecision._last_pick]
			var pick := 5
			match int(picked["action"]):
				SimDecision.Action.DRIBBLE:
					var d: Vector3 = picked.get("dir", heading)
					var off := rad_to_deg(acos(clampf(d.dot(heading), -1.0, 1.0)))
					pick = 0 if off <= 30.0 else (1 if off <= 100.0 else 2)
				SimDecision.Action.SHOOT:
					pick = 4
				_:
					if SimDecision.is_pass(int(picked["action"])):
						pick = 3
			if man > NEAR:
				free += 1
				picks_free[pick] += 1
				continue
			manned += 1
			picks_man[pick] += 1
			var travel := SimConsts.horizontal_length(Vector3(on["landing"]) - ball)
			var lane: float = on["parts"]["lane"]
			if lane < 0.5:
				blocked += 1
			if travel >= man - REACH:
				reaches += 1
				picks_reach[pick] += 1
				if list:
					print("  seed %d t%d #%d at %.1f m/s: man %.1f m on, touch runs %.1f m, lane %.2f, success %.2f -> %s" % [
						int(s), ctx.tick_index, p.id, vel.length(), man, travel, lane, float(on["success"]), PICKS[pick]])
		print("SUM %d %.0f %d %d %d %d %s %s %d %s" % [int(s), minutes, at_pace, manned, reaches, blocked,
			",".join(picks_man.map(func(x): return str(x))), ",".join(picks_reach.map(func(x): return str(x))),
			free, ",".join(picks_free.map(func(x): return str(x)))])
	# The hook holds this script; left set, the engine frees it twice on the way out.
	SimDecision.probe = Callable()
	quit()
