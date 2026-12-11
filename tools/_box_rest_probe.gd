extends SceneTree
## Who is barred from the box as the cross comes: at each moment a side gets
## the ball wide in the final third (`SimOfferPoints._wide_on_the_ball`, or a
## pass agreed out there, `wide_pass_target`), its attacking men near the box
## and whether each was sitting out the rest after an earlier run
## (`SimOffBall._retire`, `offer_ready`), by the run he was resting from; and
## two seconds on, how many of them were in the box.
##
##     godot --headless --script res://tools/_box_rest_probe.gd [-- --seeds 1,2 --minutes 30 --exp Class.var=v] [--list]
##
## `--list` prints every moment: how many near, on a box run, resting, and
## how many were in the box two seconds on.

const NEAR := 32.0
const LATER := 2.0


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
	var kinds: Array = SimOffBall.KIND_NAMES
	var t := {"moments": 0, "near": 0, "resting": 0, "left": 0.0, "in_box_later": 0, "resting_in_box_later": 0,
		"box_runs": 0, "resting_box_later": 0}
	var by_kind := {}
	var shown := []
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(sd)
		opts.minutes = minutes
		var m := SimRunner.build(opts)
		var was_wide := [false, false]
		var pending := []
		while not m.finished:
			m.tick()
			var ctx := m.ctx
			for k in range(pending.size() - 1, -1, -1):
				var pe: Array = pending[k]
				if ctx.tick_index < pe[0]:
					continue
				var got := 0
				for pid in pe[2]:
					var p := ctx.players[pid]
					if p.on_pitch and ctx.pitch.in_opponent_penalty_area(pe[1], p.pos):
						got += 1
						t["in_box_later"] += 1
						if pe[3].has(pid):
							t["resting_in_box_later"] += 1
				if listing:
					print("  seed %d tick %d: %d near, %d on a box run, %d resting; %d in the box %.0f s on" % [
						sd, pe[4], pe[2].size(), pe[5], pe[3].size(), got, LATER])
				pending.remove_at(k)
			if not ctx.in_play:
				was_wide = [false, false]
				continue
			for team in 2:
				var wide := ctx.possession_team == team and (SimOfferPoints._wide_on_the_ball(ctx, team)
					or not is_inf((SimOfferPoints.wide_pass_target(ctx, team)[0] as Vector3).x))
				if wide and not was_wide[team]:
					t["moments"] += 1
					var near := []
					var resting := {}
					var goal := ctx.pitch.target_goal(team)
					for pid in ctx.team_players[team]:
						var p := ctx.players[pid]
						if p.is_keeper or not p.on_pitch or pid == ctx.ball.last_touch_player:
							continue
						if SimConsts.horizontal_length(p.pos - goal) > NEAR:
							continue
						near.append(pid)
						t["near"] += 1
						if ctx.offer_intent[pid] == SimOffBall.BOX:
							t["box_runs"] += 1
						if ctx.tick_index < ctx.offer_ready[pid]:
							resting[pid] = true
							t["resting"] += 1
							var left := float(ctx.offer_ready[pid] - ctx.tick_index) * SimConsts.DT
							t["left"] += left
							var kname: String = kinds[ctx.tallies.off_ball.rest_kind[pid]]
							by_kind[kname] = int(by_kind.get(kname, 0)) + 1
							if shown.size() < 8 and kname == "box":
								shown.append("seed %d tick %d: #%d %s resting %.1f s more after a box run" % [
									sd, ctx.tick_index, pid, SimRole.NAMES[p.role] if p.role < SimRole.NAMES.size() else str(p.role), left])
					var running := 0
					for pid in near:
						if ctx.offer_intent[pid] == SimOffBall.BOX:
							running += 1
					pending.append([ctx.tick_index + int(LATER * SimConsts.TICK_HZ), team, near, resting, ctx.tick_index, running])
				was_wide[team] = wide
	var n := maxf(t["near"], 1)
	print("%d moments a side got the ball wide in the final third" % t["moments"])
	print("  attacking men within %.0f m of goal: %d (%.1f a moment)" % [NEAR, t["near"], t["near"] / maxf(t["moments"], 1)])
	print("  already on a box run: %d (%.0f%%)" % [t["box_runs"], 100.0 * t["box_runs"] / n])
	print("  resting after a run: %d (%.0f%%), %.1f s of rest left on average" % [t["resting"], 100.0 * t["resting"] / n,
		t["left"] / maxf(t["resting"], 1)])
	for k in by_kind:
		print("    after a %s run: %d" % [k, by_kind[k]])
	print("  in the box %.0f s later: %d of %d (%.0f%%); of the resting, %d of %d" % [LATER, t["in_box_later"], t["near"],
		100.0 * t["in_box_later"] / n, t["resting_in_box_later"], t["resting"]])
	for s in shown:
		print("  " + s)
	quit()
