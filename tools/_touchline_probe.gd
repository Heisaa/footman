extends SceneTree
## How near the touchline the men of a flank stand, once a second of play
## with a side on the ball: by role, by whether his side has the ball, and
## by where the ball is across the pitch (his flank, the middle, the other
## flank). For the man himself and for his station
## (`SimShape.shape_position`): metres in from the line, and the share of
## samples inside `NEAR` and `ON` of it. A man of a flank is one whose
## formation slot is `FLANK` or more off the middle.
##
##   godot --headless --script res://tools/_touchline_probe.gd -- [--seeds 1,2,3,4]
##       [--minutes 10] [--exp Class.var=v,...] [--bookmarks N]
##
## Prints `CNT key value` lines to add up over matches. `--bookmarks N`
## writes the N spells of each match in which the margin holds a wide man in
## the most (his station with the margin off is `HELD_BY` or more nearer the
## line, his side on the ball and the ball not his; metres by seconds) as
## `bookmarks/reel/seedS-tT.md`, the mark in the middle of the spell, and
## saves the match's states on the way (`ToolCheckpoints`), for `view3d
## --from-bookmark` and `tools/reel.sh`.

const FLANK := 12.0
## Neither is a plan's margin (`SimTactics.touchline_margin`): a man stood
## on his margin is not counted in or out by a hair.
const NEAR := 5.0
const ON := 2.5
const MIDDLE := 12.0
## Marked spells are at least this long, and this far apart, in seconds.
const SPELL_MIN := 3
const HELD_BY := 1.5
const MARK_APART := 30.0

var _cnt := {}
var _marks := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1, 2, 3, 4]
	var minutes := 10.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds": seeds = Array(v.split(",")).map(func(s: String) -> int: return int(s))
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
			"--bookmarks": _marks = int(v)
	for seed_value: int in seeds:
		_one(seed_value, minutes)
	var keys := _cnt.keys()
	keys.sort()
	for k: String in keys:
		print("CNT %s %s" % [k, str(snappedf(_cnt[k], 0.01))])
	quit()


func _add(key: String, by := 1.0) -> void:
	_cnt[key] = float(_cnt.get(key, 0.0)) + by


func _one(seed_value: int, minutes: float) -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = seed_value
	opts.minutes = minutes
	opts.trace = false
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var every := int(SimConsts.TICK_HZ)
	# Seconds running that the margin has held each man in, and the spells.
	var held := PackedInt32Array()
	held.resize(ctx.players.size())
	var held_m := PackedFloat32Array()
	held_m.resize(ctx.players.size())
	var spells := []
	while not m.finished:
		if _marks > 0:
			ToolCheckpoints.step(m, opts)
		else:
			m.tick()
		if ctx.tick_index % every != 0:
			continue
		var live := ctx.in_play and ctx.possession_team >= 0
		if _marks > 0:
			for p in ctx.players:
				var by := 0.0
				if live and p.on_pitch and p.role == SimRole.WIDE \
						and ctx.possession_team == p.team and ctx.possession_player != p.id:
					by = _held_in(ctx, p)
				if by >= HELD_BY:
					held[p.id] += 1
					held_m[p.id] += by
					continue
				if held[p.id] >= SPELL_MIN:
					spells.append([-held_m[p.id], ctx.tick_index - (held[p.id] * every) / 2,
						"the margin holds %s's wide man %d in for %d s, by %.1f m" % [
							"home" if p.team == 0 else "away", p.id, held[p.id], held_m[p.id] / held[p.id]]])
				held[p.id] = 0
				held_m[p.id] = 0.0
		if not live:
			continue
		for p in ctx.players:
			if not p.on_pitch or p.is_keeper:
				continue
			var team: SimTeam = ctx.teams[p.team]
			var home := ctx.pitch.scale_point(team.formation.homes[clampi(p.slot, 0, team.formation.size() - 1)])
			if absf(home.z) < FLANK:
				continue
			# Canonical frame: his own flank is the sign of his slot.
			var side := signf(home.z)
			var pos := ctx.pitch.orient(p.team, p.pos)
			var ball := ctx.pitch.orient(p.team, ctx.ball.ground_pos())
			var station := ctx.pitch.orient(p.team, SimShape.shape_position(ctx, p))
			var where := "middle"
			if ball.z * side > MIDDLE:
				where = "his flank"
			elif ball.z * side < -MIDDLE:
				where = "other flank"
			var key := "%s.%s.%s" % ["on" if ctx.possession_team == p.team else "off", SimRole.name_of(p.role), where]
			_add(key + ".n")
			for pair in [["he", pos], ["station", station]]:
				var inside: float = ctx.pitch.half_width - (pair[1] as Vector3).z * side
				_add("%s.%s.in" % [key, pair[0]], inside)
				if inside <= NEAR:
					_add("%s.%s.near" % [key, pair[0]])
					# What has him there: his errand, and whether the ball is his.
					if pair[0] == "he":
						_add("%s.near_by.%s" % [key, "the ball" if ctx.possession_player == p.id else SimMovement.ERRAND_NAMES[p.errand]])
				if inside <= ON:
					_add("%s.%s.on" % [key, pair[0]])
	# The longest spells, each one of its own.
	spells.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var kept := []
	for row in spells:
		if kept.size() >= _marks:
			break
		var apart := true
		for other in kept:
			if absi(int(other[1]) - int(row[1])) < int(MARK_APART * SimConsts.TICK_HZ):
				apart = false
		if not apart:
			continue
		kept.append(row)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://bookmarks/reel"))
		var f := FileAccess.open("res://bookmarks/reel/seed%d-t%d.md" % [seed_value, int(row[1])], FileAccess.WRITE)
		f.store_string("# seed %d, tick %d: %s\n\n    ./run.sh view3d --from-bookmark res://bookmarks/reel/seed%d-t%d\n    ./run.sh view3d --from-bookmark res://bookmarks/reel/seed%d-t%d --exp-late \"SimShape.touchline_margin=false\" --exp-lead 10\n" % [
			seed_value, int(row[1]), row[2], seed_value, int(row[1]), seed_value, int(row[1])])
		print("MARK seed%d-t%d %s" % [seed_value, int(row[1]), row[2]])


## How many metres the margin keeps him off the line: how much nearer it his
## station is with the margin off (a station past the line stands on it).
func _held_in(ctx: SimContext, p: SimPlayer) -> float:
	if not SimShape.touchline_margin:
		return 0.0
	var now := absf(SimShape.shape_position(ctx, p).z)
	SimShape.touchline_margin = false
	var raw := absf(SimShape.shape_position(ctx, p).z)
	SimShape.touchline_margin = true
	return minf(raw, ctx.pitch.half_width - 0.5) - now
