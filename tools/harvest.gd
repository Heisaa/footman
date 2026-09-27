class_name Harvest
extends RefCounted
## `./run.sh harvest` — the moments before the engine's own crosses and shots,
## saved to be replayed as scenarios (`./run.sh scenario --harvest FILE`).
##
## A hand-built scenario is a guess at the situation, and a wrong guess reads
## like a missing mechanism: `jockey` put a lone centre-back where the
## step-in cannot fire, and the check read 0% for a day. A harvested one is
## the situation the engine actually reaches, `LEAD` seconds before an act it
## actually played, with everyone where they stood. Replayed on fresh seeds,
## how often the act comes again says whether the act is robust there or was
## a coin that came up once, and set beside the hand-built rows it says
## whether those are the situations the match produces.
##
## Saved in the attacking side's frame (`SimPitch.orient`), each side's men by
## slot, so a moment from either half replays with the home side attacking.
## What is not saved: runs in progress, marking, cooldowns, the clock and the
## score. The men re-plan from the positions within a second; a situation that
## hangs on a run already made is replayed without it.

## How long before the act the moment is taken.
const LEAD := 1.5
## Snapshots are kept this often, in ticks.
const EVERY := 15
## Two harvests of one kind closer than this are one situation.
const APART := 3.0


static func collect(m: SimMatch, seed_value: int, out: Array) -> void:
	var ctx := m.ctx
	var ring: Array = []
	var keep := int(ceil(LEAD * float(SimConsts.TICK_HZ) / float(EVERY))) + 1
	var seen := ctx.telemetry.events.size()
	var last := {}
	var limit := ctx.config.total_ticks() + SimConsts.TICK_HZ * 600
	var ticks := 0
	while not m.finished and ticks < limit:
		if ctx.tick_index % EVERY == 0:
			ring.append(_snapshot(ctx))
			if ring.size() > keep:
				ring.pop_front()
		m.tick()
		ticks += 1
		while seen < ctx.telemetry.events.size():
			var e: Dictionary = ctx.telemetry.events[seen]
			seen += 1
			var kind := ""
			if int(e["ev"]) == SimTelemetry.Ev.TOUCH and int(e["kind"]) == SimTelemetry.Touch.CROSS:
				kind = "cross"
			elif int(e["ev"]) == SimTelemetry.Ev.SHOT:
				kind = "shot"
			if kind == "" or ring.size() < keep:
				continue
			var team := int(e["team"])
			var now := float(ctx.tick_index) / float(SimConsts.TICK_HZ)
			if now - float(last.get(kind, -INF)) < APART:
				continue
			var snap: Dictionary = ring[0]
			# The moment has to be the same attack: the side on the ball then
			# is the side that played the act, and the ball was in play.
			if not snap["in_play"] or int(snap["last_team"]) != team:
				continue
			last[kind] = now
			out.append(_framed(ctx, snap, team, kind, seed_value))


static func _snapshot(ctx: SimContext) -> Dictionary:
	var men := []
	for p in ctx.players:
		men.append([p.pos, p.vel, p.facing, p.on_pitch])
	return {
		"tick": ctx.tick_index,
		"in_play": ctx.in_play,
		"ball": [ctx.ball.pos, ctx.ball.vel],
		"last_player": ctx.ball.last_touch_player,
		"last_team": ctx.ball.last_touch_team,
		"men": men,
	}


## The snapshot in `team`'s frame, each side's men by slot: side 0 attacks.
static func _framed(ctx: SimContext, snap: Dictionary, team: int, kind: String, seed_value: int) -> Dictionary:
	var d := ctx.pitch.attack_dir(team)
	var turn := 0.0 if d > 0.0 else PI
	var sides := []
	var holder := [-1, -1]
	for side in 2:
		var t := team if side == 0 else SimConsts.other_team(team)
		var rows := []
		var ids := ctx.teammate_ids(t)
		for slot in ids.size():
			var id := ids[slot]
			var man: Array = snap["men"][id]
			rows.append([_v(ctx.pitch.orient(team, man[0])), _v(ctx.pitch.orient(team, man[1])),
				wrapf(float(man[2]) + turn, -PI, PI), bool(man[3])])
			if id == int(snap["last_player"]):
				holder = [side, slot]
		sides.append(rows)
	var ball: Array = snap["ball"]
	return {
		"kind": kind,
		"seed": seed_value,
		"tick": int(snap["tick"]),
		"ball": [_v(ctx.pitch.orient(team, ball[0])), _v(ctx.pitch.orient(team, ball[1]))],
		"holder": holder,
		"sides": sides,
	}


static func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


static func vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## A saved moment as a scenario: everyone placed as they stood, the home
## side attacking, and the act it led to as the check.
static func scenario(entry: Dictionary) -> SimScenario:
	var s := SimScenario.new()
	var kind: String = entry["kind"]
	s.name = "h-%s-s%d-t%d" % [kind, int(entry["seed"]), int(entry["tick"])]
	s.title = "harvested: %.1f s before a %s" % [LEAD, kind]
	s.expect = "The %s comes again." % kind
	s.seconds = LEAD + 3.0
	s.attacking_team = SimConsts.TEAM_HOME
	s.place = func(sc: SimScenario, ctx: SimContext) -> void:
		var team := sc.attacking_team
		var sides: Array = entry["sides"]
		var ball: Array = entry["ball"]
		var h: Array = entry["holder"]
		var holder: SimPlayer = null
		if int(h[0]) >= 0:
			var ids := ctx.teammate_ids(team if int(h[0]) == 0 else SimConsts.other_team(team))
			if int(h[1]) < ids.size():
				holder = ctx.players[ids[int(h[1])]]
		var at := ctx.pitch.orient(team, vec(ball[0]))
		if holder == null:
			holder = ctx.players[ctx.teammate_ids(team)[0]]
		sc.settle(ctx, at, holder)
		var turn := 0.0 if ctx.pitch.attack_dir(team) > 0.0 else PI
		for side in 2:
			var t := team if side == 0 else SimConsts.other_team(team)
			var ids := ctx.teammate_ids(t)
			var rows: Array = sides[side]
			for slot in mini(ids.size(), rows.size()):
				var p: SimPlayer = ctx.players[ids[slot]]
				var row: Array = rows[slot]
				p.pos = ctx.pitch.orient(team, vec(row[0]))
				p.vel = ctx.pitch.orient(team, vec(row[1]))
				p.facing = wrapf(float(row[2]) + turn, -PI, PI)
				p.on_pitch = bool(row[3])
		ctx.ball.pos = ctx.pitch.orient(team, vec(ball[0]))
		ctx.ball.vel = ctx.pitch.orient(team, vec(ball[1]))
		ctx.shape_ball = ctx.ball.ground_pos()
		ctx.update_possession()
	var act := SimTelemetry.Touch.CROSS if kind == "cross" else SimTelemetry.Touch.SHOT
	s.checks = [SimScenario.touched("the %s comes again" % kind, [act], true, true)]
	return s


## Every saved moment in `path` as a scenario.
static func load_scenarios(path: String) -> Array[SimScenario]:
	var out: Array[SimScenario] = []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		printerr("could not read %s" % path)
		return out
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_ARRAY:
		printerr("%s is not a harvest" % path)
		return out
	for entry in parsed:
		out.append(scenario(entry))
	return out
