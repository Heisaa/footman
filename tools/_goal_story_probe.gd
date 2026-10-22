extends SceneTree
## How each goal was made. For every goal of every match: where the move began
## and how (a set piece, a ball won, a loose ball), the passes and men in it,
## the ball that set the scorer up, what he did with it, and whether an opponent
## had touched the ball in the two seconds before the strike -- the line between
## a goal that was made and one that fell to somebody.
##
## One `GOAL {json}` line per goal; `tools/_goal_story_report.py` reads them.
##
##   godot --headless --script res://tools/_goal_story_probe.gd -- \
##       --seeds 1-10 [--home Q] [--away Q] [--minutes M] [--context N] [--exp Class.var=v,...]
##
## `--context N` prints the N events before each goal, raw. `--bookmarks` writes
## each goal for `./run.sh view3d --from-bookmark seedN-tT`.

const SCRAMBLE_TICKS := 120


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var first := 1
	var last := 4
	var home_q := 0.6
	var away_q := 0.6
	var minutes := 90.0
	var context := 0
	var bookmarks := args.has("--bookmarks")
	for i in args.size() - 1:
		match args[i]:
			"--seeds":
				var r: PackedStringArray = args[i + 1].split("-")
				first = int(r[0])
				last = int(r[r.size() - 1])
			"--home": home_q = float(args[i + 1])
			"--away": away_q = float(args[i + 1])
			"--minutes": minutes = float(args[i + 1])
			"--context": context = int(args[i + 1])
			"--exp": ToolExperiments.apply(args[i + 1])
	for sd in range(first, last + 1):
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		opts.home_quality = home_q
		opts.away_quality = away_q
		opts.minutes = minutes
		opts.trace = false
		var m := SimRunner.build(opts)
		var ev: Array[Dictionary] = m.ctx.telemetry.events
		while not m.finished:
			var before := ev.size()
			m.tick()
			# Which way each side attacks, stamped as it happens: the ends change
			# at half time and the log does not carry them.
			for k in range(before, ev.size()):
				ev[k]["_d0"] = m.ctx.pitch.attack_x[0]
				ev[k]["_d1"] = m.ctx.pitch.attack_x[1]
		var q := [home_q, away_q]
		for gi in ev.size():
			var g: Dictionary = ev[gi]
			if int(g["ev"]) != SimTelemetry.Ev.GOAL or bool(g.get("own_goal", false)):
				continue
			var story := _story(ev, gi, int(g["team"]), int(g["p"]))
			story["seed"] = sd
			story["q_for"] = q[int(g["team"])]
			story["q_against"] = q[1 - int(g["team"])]
			story["minute"] = g.get("minute", 0.0)
			# For `view3d --seed N --from-bookmark seedN-tT`.
			story["tick"] = int(ev[gi]["t"])
			print("GOAL " + JSON.stringify(story))
			if bookmarks:
				var why := "goal, %s, assist %s, %d passes" % [story.get("origin", "?"), story.get("assist", "?"), int(story.get("passes", 0))]
				ClipBookmark.write(sd, story["tick"], why, "--home %s --away %s" % [home_q, away_q])
			# The events before it, raw, for reading one goal by hand.
			for k in range(maxi(gi - context, 0), gi):
				var e: Dictionary = ev[k].duplicate()
				e.erase("_d0")
				e.erase("_d1")
				var name := SimTelemetry.ev_name(int(e["ev"]))
				if int(e["ev"]) == SimTelemetry.Ev.TOUCH:
					name += ":" + SimTelemetry.touch_name(int(e["kind"]))
				print("    %d %s %s" % [int(e["t"]), name, JSON.stringify(e)])
	quit()


static func _x(e: Dictionary, team: int, p: Vector3) -> float:
	# Logged before the first tick (the opening kick-off): the ends as they start.
	return p.x * float(e.get("_d0", 1.0) if team == 0 else e.get("_d1", -1.0))


static func _story(ev: Array[Dictionary], gi: int, team: int, scorer: int) -> Dictionary:
	var s := {}
	# The attempt the goal closes: the last shot of the side before it.
	var si := -1
	for k in range(gi - 1, -1, -1):
		if int(ev[k]["ev"]) == SimTelemetry.Ev.SHOT and int(ev[k]["team"]) == team:
			si = k
			break
	if si < 0:
		s["kind"] = "no shot"
		return s
	var shot: Dictionary = ev[si]
	var st := int(shot["t"])
	s["dist"] = snappedf(float(shot.get("dist", 0.0)), 0.1)
	s["xg"] = snappedf(float(shot.get("quality", 0.0)), 0.001)
	s["first_time"] = bool(shot.get("first_time", false))
	s["attempt"] = float(shot.get("quality", 0.0)) > 0.0
	# The strike itself, and anything that touched the ball on its way in.
	s["strike"] = "none"
	var after := 0
	for k in range(si - 3, gi):
		var e: Dictionary = ev[k]
		if int(e["ev"]) != SimTelemetry.Ev.TOUCH:
			continue
		if int(e["t"]) == st and int(e["p"]) == int(shot["p"]):
			s["strike"] = SimTelemetry.touch_name(int(e["kind"]))
		elif int(e["t"]) > st:
			after += 1
	s["touched_on_way"] = after
	# The move: the unbroken run of our touches before the strike, back to the
	# restart that began it or the opponent's touch that ended theirs. Not the
	# possession id: that flips to whoever is nearest a ball in the air, so a
	# cross reads as a new spell.
	var start := si
	s["origin"] = "?"
	for k in range(si - 1, -1, -1):
		var e: Dictionary = ev[k]
		var kind := int(e["ev"])
		if kind == SimTelemetry.Ev.SET_PIECE:
			s["origin"] = SimSetPiece.kind_name(int(e["kind"])) + ("" if int(e["team"]) == team else " (theirs)")
			start = k
			break
		if kind == SimTelemetry.Ev.TOUCH and int(e["team"]) != team:
			var tk := int(e["kind"])
			# They had it and lost it, or it came off one of them.
			if tk in [SimTelemetry.Touch.DRIBBLE, SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.LOFTED_PASS,
					SimTelemetry.Touch.THROUGH_BALL, SimTelemetry.Touch.CROSS, SimTelemetry.Touch.FIRST_TOUCH,
					SimTelemetry.Touch.CHEST, SimTelemetry.Touch.KEEPER_THROW, SimTelemetry.Touch.THROW_IN]:
				s["origin"] = "won"
			else:
				s["origin"] = "off theirs: " + SimTelemetry.touch_name(tk)
			start = k + 1
			break
		start = k
	var from_x := 0.0
	var found_from := false
	var passes := 0
	var men := {}
	for k in range(start, si + 1):
		var e: Dictionary = ev[k]
		match int(e["ev"]):
			SimTelemetry.Ev.PASS_ATTEMPT:
				if int(e["team"]) == team:
					passes += 1
			SimTelemetry.Ev.TOUCH:
				if int(e["team"]) == team:
					men[int(e["p"])] = true
					if not found_from:
						from_x = _x(e, team, e["from"])
						found_from = true
			SimTelemetry.Ev.SET_PIECE:
				if not found_from:
					from_x = _x(e, team, e["pos"])
					found_from = true
	s["passes"] = passes
	s["men"] = men.size()
	s["secs"] = snappedf(float(st - int(ev[start]["t"])) / 60.0, 0.1)
	s["from_x"] = snappedf(from_x, 0.1)
	# The ball that set him up: the last touch of a teammate before the strike,
	# with only the scorer's own touches between.
	s["assist"] = "none"
	var own := 0
	var carry_from := Vector3.INF
	var shot_from: Vector3 = shot["from"]
	for k in range(si - 1, -1, -1):
		var e: Dictionary = ev[k]
		if int(e["ev"]) != SimTelemetry.Ev.TOUCH or int(e["t"]) >= st:
			continue
		if int(e["team"]) != team:
			s["assist"] = "theirs: " + SimTelemetry.touch_name(int(e["kind"]))
			break
		if int(e["p"]) == scorer:
			own += 1
			carry_from = e["from"]
			continue
		s["assist"] = SimTelemetry.touch_name(int(e["kind"]))
		s["assist_aimed"] = int(e.get("target", -1)) == scorer
		break
	s["own_touches"] = own
	s["carry"] = 0.0 if carry_from == Vector3.INF else snappedf(SimConsts.horizontal_length(shot_from - carry_from), 0.1)
	# Who else had the ball just before: any opponent touch, the keeper's
	# included, in the two seconds before the strike.
	var opp := 0
	var rebound := false
	for k in range(si - 1, -1, -1):
		var e: Dictionary = ev[k]
		if st - int(e["t"]) > SCRAMBLE_TICKS:
			break
		if int(e["ev"]) == SimTelemetry.Ev.TOUCH and int(e["team"]) != team:
			opp += 1
		if int(e["ev"]) == SimTelemetry.Ev.SHOT and int(e["team"]) == team:
			rebound = true
	s["opp_touches_2s"] = opp
	s["rebound"] = rebound
	return s
