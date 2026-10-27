extends SceneTree
## What pulls men onto the spot a pass is received on, while it travels. Each
## pass of ours to a teammate is followed from the strike to the touch that
## ends it: if the man it was for takes it, every man of either side within
## `NEAR` of the spot at that touch is read -- how far off the spot he was at
## the strike, and at mid-flight his errand and how far from the spot the
## point he was running to was.
##
##   godot --headless --script res://tools/_flight_probe.gd -- [--seeds 1,2]
##       [--exp Class.var=v,...]

const NEAR := 5.0
const TIMEOUT := 4.0

## The pass being followed: {tick, receiver, team, start: {id: pos}, mid: {id: [errand, target]}, mid_tick}
var _f := {}
var _passes := 0
var _received := 0
## Per side ("ours", "theirs"): key -> [n, sum target-to-spot]
var _rows := {"ours": {}, "theirs": {}}
var _from := {"ours": [0, 0, 0], "theirs": [0, 0, 0]}
var _recv_came := 0.0
var _flight := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds":
				seeds = []
				for s in v.split(","):
					seeds.append(int(s))
			"--exp": ToolExperiments.apply(v)
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(sd)
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var ev := ctx.telemetry.events
		var seen := ev.size()
		_f = {}
		while not m.finished:
			m.tick()
			if not _f.is_empty() and not _f.has("mid"):
				var half := int(_f["half"])
				if ctx.tick_index >= half:
					var mid := {}
					for q in ctx.players:
						mid[q.id] = [q.errand, SimConsts.horizontal(q.move_target), q.is_keeper]
					_f["mid"] = mid
			while seen < ev.size():
				var e: Dictionary = ev[seen]
				seen += 1
				if int(e["ev"]) != SimTelemetry.Ev.TOUCH:
					continue
				var by := ctx.players[int(e["p"])]
				var kind := int(e.get("kind", -1))
				if not _f.is_empty():
					_end(ctx, by)
				if SimTelemetry.is_pass_kind(kind) and ctx.ball.intended_target >= 0 \
						and ctx.ball.intended_target != by.id \
						and ctx.players[ctx.ball.intended_target].team == by.team:
					_start(ctx, by, ctx.ball.intended_target)
			if not _f.is_empty() and float(ctx.tick_index - int(_f["tick"])) * SimConsts.DT > TIMEOUT:
				_f = {}
	_report()
	quit()


func _start(ctx: SimContext, passer: SimPlayer, receiver: int) -> void:
	_passes += 1
	var start := {}
	for q in ctx.players:
		start[q.id] = SimConsts.horizontal(q.pos)
	# Mid-flight by the ball's own forecast of reaching him: half the time the
	# priced travel says, at least a tick.
	var travel := SimConsts.horizontal_length(ctx.players[receiver].pos - ctx.ball.pos) \
		/ maxf(SimConsts.horizontal_length(ctx.ball.vel), 3.0)
	_f = {"tick": ctx.tick_index, "receiver": receiver, "passer": passer.id, "team": passer.team,
		"start": start, "half": ctx.tick_index + maxi(int(travel * 0.5 * SimConsts.TICK_HZ), 1)}


func _end(ctx: SimContext, by: SimPlayer) -> void:
	var f := _f
	_f = {}
	if by.id != int(f["receiver"]) or not f.has("mid"):
		return
	_received += 1
	var spot := SimConsts.horizontal(by.pos)
	var start: Dictionary = f["start"]
	var mid: Dictionary = f["mid"]
	_recv_came += ((start[by.id] as Vector3) - spot).length()
	_flight += float(ctx.tick_index - int(f["tick"])) * SimConsts.DT
	for q in ctx.players:
		if q.id == by.id or q.id == int(f["passer"]) or not q.on_pitch:
			continue
		if SimConsts.horizontal_length(q.pos - spot) >= NEAR:
			continue
		var side := "ours" if q.team == int(f["team"]) else "theirs"
		var was := ((start[q.id] as Vector3) - spot).length()
		_from[side][0 if was < NEAR else 1 if was < 10.0 else 2] += 1
		var m: Array = mid[q.id]
		var key: String = "keeper" if bool(m[2]) else SimMovement.ERRAND_NAMES[int(m[0])]
		var to_spot := ((m[1] as Vector3) - spot).length()
		if not _rows[side].has(key):
			_rows[side][key] = [0, 0.0, 0]
		_rows[side][key][0] += 1
		_rows[side][key][1] += to_spot
		_rows[side][key][2] += 1 if to_spot < NEAR else 0


func _report() -> void:
	var n := maxi(_received, 1)
	print("passes to a teammate %d; taken by him %d; flight %.2f s; the receiver came %.1f m" % [
		_passes, _received, _flight / n, _recv_came / n])
	for side in ["ours", "theirs"]:
		var fr: Array = _from[side]
		var tot: int = int(fr[0]) + int(fr[1]) + int(fr[2])
		print("%s within %.0f m of the spot at the reception: %.2f a pass; at the strike within 5 m %d, 5-10 m %d, further %d" % [
			side, NEAR, float(tot) / n, fr[0], fr[1], fr[2]])
		var by: Dictionary = _rows[side]
		var keys := by.keys()
		keys.sort_custom(func(a, b): return int(by[a][0]) > int(by[b][0]))
		for k in keys:
			var r: Array = by[k]
			print("    mid-flight %-10s %.2f a pass; his point %.1f m from the spot, within %.0f m %.0f%%" % [
				k, float(r[0]) / n, float(r[1]) / int(r[0]), NEAR, 100.0 * int(r[2]) / int(r[0])])
