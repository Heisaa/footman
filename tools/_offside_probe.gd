extends SceneTree
## Who stands offside with his side on the ball, doing what, and for how long.
## Every tick in play, every outfield man of the side on the ball but the man
## on it, in an offside position by the true line (`SimReferee.would_be_offside`):
## by what he is doing -- his off-ball offer (`SimOffBall`), on the shoulder
## (`SimPlayer.making_run`), or holding his place in the shape -- the share of
## ticks, how far past the line, how often still going forward, how long a
## spell offside lasts, how far he misreads the line (the line he believes,
## `SimReferee.believed_offside_line`, past the true one), and how far his
## target is past the true line.
##
##     godot --headless --script res://tools/_offside_probe.gd [-- --seeds 1,2 --minutes 30 --exp Class.var=v] [--list]
##
## `--list`: each spell of two seconds or more, by its first tick, and what
## the man was doing.

const FORWARD := 1.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	var minutes := 30.0
	var listing := false
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds":
				seeds = []
				for s in v.split(","):
					seeds.append(int(s))
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
			"--list": listing = true
	var by := {}
	var man_ticks := 0
	var spells := {}
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(sd)
		opts.minutes = minutes
		var m := SimRunner.build(opts)
		var since := {}
		var doing_at := {}
		while not m.finished:
			m.tick()
			var ctx := m.ctx
			if ctx.offer_intent.size() != ctx.players.size():
				continue
			var team := ctx.possession_team
			var off_now := {}
			if ctx.in_play and team >= 0:
				var dir := ctx.pitch.attack_dir(team)
				var line := SimReferee.offside_line(ctx, team) * dir
				for pid in ctx.team_players[team]:
					var p := ctx.players[pid]
					if pid == ctx.possession_player or p.is_keeper or not p.on_pitch:
						continue
					man_ticks += 1
					if not SimReferee.would_be_offside(ctx, team, p.pos):
						continue
					off_now[pid] = true
					var what := _doing(ctx, p)
					var row: Array = by.get(what, [0, 0.0, 0, 0.0, 0.0])
					row[0] += 1
					row[1] += p.pos.x * dir - line
					if p.vel.x * dir > FORWARD:
						row[2] += 1
					row[3] += SimReferee.believed_offside_line(ctx, p) * dir - line
					row[4] += p.move_target.x * dir - line
					by[what] = row
					if not since.has(pid):
						since[pid] = ctx.tick_index
						doing_at[pid] = what
			for pid in since.keys():
				if off_now.has(pid):
					continue
				var len := (ctx.tick_index - int(since[pid])) * SimConsts.DT
				var what: String = doing_at[pid]
				var arr: Array = spells.get(what, [])
				arr.append(len)
				spells[what] = arr
				if listing and len >= 2.0:
					print("  seed %d tick %d: %s offside %.1f s, %s" % [sd, int(since[pid]),
						_who(ctx, pid), len, what])
				since.erase(pid)
				doing_at.erase(pid)
	var all := 0
	for k in by:
		all += int(by[k][0])
	print("men off the ball, his side on it: %d man-ticks, %.1f%% of them offside" % [
		man_ticks, 100.0 * all / maxf(man_ticks, 1)])
	print("  doing              share   past the line  still going forward  spells  median  90th   misread  target past")
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a][0] > by[b][0])
	for k in keys:
		var row: Array = by[k]
		var arr: Array = spells.get(k, [])
		arr.sort()
		var med: float = arr[arr.size() / 2] if not arr.is_empty() else 0.0
		var p90: float = arr[arr.size() * 9 / 10] if not arr.is_empty() else 0.0
		print("  %-16s %5.1f%%     %4.1f m          %5.1f%%           %5d  %4.1f s %4.1f s  %+5.1f m  %+5.1f m" % [k,
			100.0 * row[0] / maxf(all, 1), row[1] / maxf(row[0], 1), 100.0 * row[2] / maxf(row[0], 1),
			arr.size(), med, p90, row[3] / maxf(row[0], 1), row[4] / maxf(row[0], 1)])
	quit()


static func _doing(ctx: SimContext, p: SimPlayer) -> String:
	var kind: int = ctx.offer_intent[p.id]
	if kind != SimOffBall.NONE:
		return SimOffBall.KIND_NAMES[kind]
	if p.making_run:
		return "shoulder"
	return "holding his place"


static func _who(ctx: SimContext, id: int) -> String:
	var p := ctx.players[id]
	return "%s#%d" % ["H" if p.team == SimConsts.TEAM_HOME else "A", p.shirt]
