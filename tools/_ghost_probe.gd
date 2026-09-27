extends SceneTree
## Balls that pass through a body. Over full matches: every tick a moving ball
## below head height is inside a man's body (horizontal distance under
## `BODY`) and nobody touches it that tick, counted once per ball flight per
## man. A ball running into a body he did not choose to play is a deflection
## in football; if the engine only resolves chosen contacts, it goes through.
##
##   godot --headless --script res://tools/_ghost_probe.gd -- [--seeds 3,7]
const BODY := 0.3
const HEAD := 1.9
const MOVING := 3.0


func _initialize() -> void:
	var seeds := [3, 7]
	var args := OS.get_cmdline_user_args()
	var i := args.find("--seeds")
	if i >= 0:
		seeds = Array(args[i + 1].split(",")).map(func(x: String) -> int: return int(x))
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var seen := {}
		var flights := 0
		var through := {"a man of the side that struck it": 0, "a man of the other side": 0}
		var by_kind := {}
		var keeper_through := 0
		var last_touch_tick := -1
		var passes := 0
		while not m.finished:
			m.tick()
			if ctx.ball.last_touch_tick != last_touch_tick:
				last_touch_tick = ctx.ball.last_touch_tick
				seen.clear()
				flights += 1
			if not ctx.in_play:
				continue
			var b := ctx.ball
			if b.pos.y > HEAD or SimConsts.horizontal(b.vel).length() < MOVING:
				continue
			for p in ctx.players:
				if not p.on_pitch or p.id == b.last_touch_player or seen.has(p.id):
					continue
				if p.is_keeper:
					if SimConsts.horizontal_length(p.pos - b.pos) < BODY:
						seen[p.id] = true
						keeper_through += 1
					continue
				if SimConsts.horizontal_length(p.pos - b.pos) < BODY:
					seen[p.id] = true
					var key := "a man of the side that struck it" if p.team == b.last_touch_team else "a man of the other side"
					through[key] += 1
					var k := SimTelemetry.touch_name(b.last_touch_kind) if b.last_touch_kind >= 0 else "loose"
					by_kind[k] = int(by_kind.get(k, 0)) + 1
		var touches := 0
		for e in ctx.telemetry.events:
			if int(e["ev"]) == SimTelemetry.Ev.TOUCH:
				touches += 1
		print("seed %d: %d touches; through an outfield body %s; by what was travelling: %s; through a keeper %d" % [
			sd, touches, str(through), str(by_kind), keeper_through])
	quit()
