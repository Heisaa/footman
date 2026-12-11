extends SceneTree
## Whether a side's shows (`SimOffBall.SHOW`) are for the man on the ball,
## and as many as he needs. A show is a man coming to the carrier for a short ball, and
## its point is fixed where he was sent (`offer_point`); every tick a side
## has a man on the ball, this reads whether the side's show was made for him
## (`offer_for`), for a man who has since passed it (stale), or there is none;
## and every tick in play, any side with two shows out at once. By how many
## ways out the man on the ball has (`SimOffBall.ways_out`), how many shows
## his side has out; and the runs made of each kind, a match.
##
##     godot --headless --script res://tools/_show_slot_probe.gd [-- --seeds 1,2 --minutes 30 --exp Class.var=v] [--list]
##
## `--list`: the new men on the ball 15 m or more from the last, with a show
## for the last one out as the ball came, and whose half a second later
## the side's show was -- moments to watch. `--list-need`: the first tick of
## each spell a side has two shows or more out, and of each spell of a
## second or more a man on the ball has three ways out and nobody showing.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	var minutes := 30.0
	var listing := false
	var need_list := false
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
			"--list-need": need_list = true
	var t := {"ticks": 0, "fresh": 0, "stale": 0, "none": 0, "stale_far": 0.0, "stale_n": 0,
		"shows": 0, "received": 0, "received_stale": 0, "new_carriers": 0, "new_with_stale": 0, "in_flight": 0, "to_mate": 0, "play_ticks": 0, "two": 0}
	var stale_spells := []
	var by_ways := []
	for w in 4:
		by_ways.append([0, 0, 0, 0, 0])
	var tight_why := {}
	var made := PackedInt32Array()
	made.resize(SimOffBall.KIND_NAMES.size())
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(sd)
		opts.minutes = minutes
		var m := SimRunner.build(opts)
		var for_whom := {}
		var since := {}
		var stale_since := {}
		var last_carrier := -1
		var watch := []
		var two_on := false
		var open_since := -1
		while not m.finished:
			m.tick()
			var ctx := m.ctx
			var n := ctx.players.size()
			if ctx.offer_intent.size() != n:
				continue
			# Whom each show was sent for: the carrier at the tick it began.
			for pid in n:
				if ctx.offer_intent[pid] == SimOffBall.SHOW:
					if int(since.get(pid, -1)) != ctx.offer_since[pid]:
						since[pid] = ctx.offer_since[pid]
						# The man it was made for, as the engine recorded it.
						for_whom[pid] = ctx.offer_for[pid]
						t["shows"] += 1
						if ctx.possession_player < 0:
							t["in_flight"] += 1
							var r := ctx.ball.intended_target
							if r >= 0 and r < n and ctx.players[r].team == ctx.players[pid].team:
								t["to_mate"] += 1
				elif since.has(pid):
					# Ended: did the ball come to him, and was it stale by then.
					if ctx.ball.last_touch_player == pid and ctx.ball.last_touch_tick >= int(since[pid]):
						t["received"] += 1
						if stale_since.has(pid):
							t["received_stale"] += 1
					if stale_since.has(pid):
						stale_spells.append(ctx.tick_index - int(stale_since[pid]))
						stale_since.erase(pid)
					since.erase(pid)
					for_whom.erase(pid)
			if ctx.in_play:
				t["play_ticks"] += 1
				for tm in 2:
					var out := []
					for pid in ctx.team_players[tm]:
						if ctx.offer_intent[pid] == SimOffBall.SHOW:
							out.append(pid)
					if out.size() >= 2:
						t["two"] += 1
						if t["two"] <= 5:
							print("  two shows, seed %d tick %d: %s, for %s" % [sd, ctx.tick_index, out,
								out.map(func(q): return ctx.offer_for[q])])
			if not ctx.in_play or ctx.possession_player < 0:
				continue
			var carrier := ctx.possession_player
			var team := ctx.players[carrier].team
			var new_carrier := carrier != last_carrier
			if listing and new_carrier and last_carrier >= 0 and ctx.players[last_carrier].team == team \
					and ctx.players[last_carrier].dist_to(ctx.players[carrier].pos) >= 15.0:
				watch.append([ctx.tick_index + 30, ctx.tick_index, last_carrier, carrier])
			for k in range(watch.size() - 1, -1, -1):
				var w: Array = watch[k]
				if ctx.tick_index < w[0]:
					continue
				var shows := []
				for pid in ctx.team_players[ctx.players[w[3]].team]:
					if ctx.offer_intent[pid] == SimOffBall.SHOW:
						shows.append("#%d for #%d" % [pid, ctx.offer_for[pid]])
				print("  seed %d tick %d: #%d -> #%d; half a second on, shows: %s" % [sd, w[1], w[2], w[3],
					", ".join(shows) if not shows.is_empty() else "none"])
				watch.remove_at(k)
			last_carrier = carrier
			var ways := mini(SimOffBall.ways_out(ctx, ctx.players[carrier], ctx.players[carrier].pos), 3)
			var out_n := 0
			for pid in ctx.team_players[team]:
				if ctx.offer_intent[pid] == SimOffBall.SHOW:
					out_n += 1
			by_ways[ways][mini(out_n, 3)] += 1
			# Tight and nobody coming: why, for the men a show is open to
			# (`SimOfferPoints.SHOW_MIN` to `SHOW_MAX` from the ball).
			if ways == 0 and out_n == 0:
				var why := "nobody 13-22 m from the ball"
				var seen := {}
				for pid in ctx.team_players[team]:
					var q := ctx.players[pid]
					if pid == carrier or q.is_keeper or not q.on_pitch:
						continue
					var d := q.dist_to(ctx.players[carrier].pos)
					if d < SimOfferPoints.SHOW_MIN or d > SimOfferPoints.SHOW_MAX:
						continue
					if ctx.offer_intent[pid] != SimOffBall.NONE and ctx.offer_intent[pid] != SimOffBall.SPACE:
						seen["on another run"] = true
					elif ctx.tick_index < ctx.offer_ready[pid]:
						seen["resting"] = true
					else:
						seen["free, chose otherwise"] = true
				for k in ["free, chose otherwise", "resting", "on another run"]:
					if seen.has(k):
						why = k
						break
				tight_why[why] = int(tight_why.get(why, 0)) + 1
			if need_list:
				if out_n >= 2 and not two_on:
					print("  seed %d tick %d: %d shows out, %d ways out" % [sd, ctx.tick_index, out_n, ways])
				two_on = out_n >= 2
				if ways >= 3 and out_n == 0:
					open_since = ctx.tick_index if open_since < 0 else open_since
					if ctx.tick_index - open_since == SimConsts.TICK_HZ:
						print("  seed %d tick %d: open a second, %d ways out, nobody showing" % [sd, open_since, ways])
				else:
					open_since = -1
			by_ways[ways][4] += 1
			if new_carrier:
				t["new_carriers"] += 1
			t["ticks"] += 1
			var state := "none"
			for pid in ctx.team_players[team]:
				if pid == carrier or ctx.offer_intent[pid] != SimOffBall.SHOW or not for_whom.has(pid):
					continue
				if int(for_whom[pid]) == carrier:
					state = "fresh"
				else:
					if state != "fresh":
						state = "stale"
					if not stale_since.has(pid):
						stale_since[pid] = ctx.tick_index
					t["stale_far"] += SimConsts.horizontal_length(ctx.offer_point[pid] - ctx.players[carrier].pos)
					t["stale_n"] += 1
			t[state] += 1
			if new_carrier and state == "stale":
				t["new_with_stale"] += 1
		for k in made.size():
			made[k] += m.ctx.tallies.off_ball.made[k]
	var ticks := maxf(t["ticks"], 1)
	print("ticks with a man on the ball: %d" % t["ticks"])
	print("  his side's show is for him        %5.1f%%" % (100.0 * t["fresh"] / ticks))
	print("  for a man who has passed it on    %5.1f%%   its point %.1f m from the man on the ball now" % [
		100.0 * t["stale"] / ticks, t["stale_far"] / maxf(t["stale_n"], 1)])
	print("  no show                           %5.1f%%" % (100.0 * t["none"] / ticks))
	print("new men on the ball: %d, %d of them (%.0f%%) with the show still out for the last one" % [
		t["new_carriers"], t["new_with_stale"], 100.0 * t["new_with_stale"] / maxf(t["new_carriers"], 1)])
	print("shows: %d, the ball came to %d (%.0f%%), %d of those after it had gone stale" % [
		t["shows"], t["received"], 100.0 * t["received"] / maxf(t["shows"], 1), t["received_stale"]])
	print("  begun with nobody on the ball: %d, %d of them with a pass in flight to a teammate" % [t["in_flight"], t["to_mate"]])
	print("ticks in play with a side showing twice: %d of %d" % [t["two"], t["play_ticks"]])
	print("ways out    share   shows out: 0     1     2     3")
	for w in 4:
		var row: Array = by_ways[w]
		var all := maxf(row[4], 1)
		print("  %s       %5.1f%%           %5.1f %5.1f %5.1f %5.1f" % ["3+" if w == 3 else str(w) + " ",
			100.0 * row[4] / ticks, 100.0 * row[0] / all, 100.0 * row[1] / all, 100.0 * row[2] / all, 100.0 * row[3] / all])
	print("tight and nobody showing, the best placed man: ", tight_why)
	var runs := PackedStringArray()
	for k in range(1, made.size()):
		runs.append("%s %.0f" % [SimOffBall.KIND_NAMES[k], made[k] / float(seeds.size())])
	print("runs made a match: " + ", ".join(runs))
	stale_spells.sort()
	if not stale_spells.is_empty():
		var k := stale_spells.size()
		print("stale spells: %d, median %.1f s, 90th %.1f s" % [k, stale_spells[k / 2] * SimConsts.DT, stale_spells[k * 9 / 10] * SimConsts.DT])
	quit()
