extends SceneTree
## Where a man's point steps, and what stepped it.
##
##   godot --headless --script res://tools/_station_probe.gd -- [--seeds 1,2]
##       [--minutes 10] [--exp Class.var=v,...] [--list N]
##
## Three reads of one match, each printed as `CNT key value` lines to add up
## over seeds (`tools/station_steps.sh` runs the seeds side by side and adds).
##
## `base`: the formation's own point (`SimShape.shape_position`) between two
## trace samples, as `diagnose`'s "a station outruns a sprinter" counts it
## (over `ClipFinder.STATION_SPEED`, ball live at both samples), by what moved
## it: the shape's ball let out on its leash (`SimContext.SHAPE_BALL_LEASH`),
## the shape's ball at its own pace, the man's phase, or neither. The worst
## man of the sample, as the moment is counted, with the keeper apart: his
## entry in the trace is an outfielder's shape he never takes.
##
## `jump`: the point a man is sent to (`SimPlayer.move_target`) between two
## recomputes, a tenth of a second apart, by the errand before and after;
## `JUMP` metres or more is a step no man can follow. `jumpby` gives the part
## that moved furthest, for a man holding his shape with the ball: the base,
## the shoulder run, the link station, the support step, or what is left
## (drift, ascent, rest defence); without it, the base or what is left (the
## line, the mark, the trap).
##
## `gate`: the three adjustments made to a station with the ball, each as the
## engine's own function returns it (`SimMovement._run_in_behind`,
## `SimShape.link_station`, `SimMovement._support_adjust`), between two
## recomputes: a change of `GATE_STEP` or more in what one adds is a gate
## opening or shutting, labelled by the condition that changed. `adds` is
## how much each adds over all those recomputes, and on how many it adds
## anything: an eased gate should add what the line added.
##
## `press`: a support presser's point between two recomputes on that errand,
## 4 m or more, by where it was set: in a lane to one of their outlets
## (`SimDefending._press_lane_point`) or on the point goal-side of the ball he
## falls back on.
##
## `mark`: a man without the ball holding his shape or marking. How far the
## point he was last sent to is from his station (`centres`), and how often
## a zone centred on the one gives him another man than a zone centred on
## the other, on the same state (`differs`). How far his man is from his
## station and he is himself (`man_off`, `he_off`). And his point from one
## recompute to the next, 4 m or more, by what became of his man: the same
## one, another, one picked up, one dropped (`jump`).
##
## `--list N` prints the first N steps of each kind.
##
## `--bookmarks N` writes the N moments of each match, nearest the ball,
## where a marker lets a man go who has left his zone, as
## `bookmarks/reel/seedS-tT.md`, and saves the match's states on the way
## (`ToolCheckpoints`), for `view3d --from-bookmark` and `tools/reel.sh`.

const JUMP := 4.0
const GATE_STEP := 1.5
const E := SimMovement.Errand
const MARK_NEAR := 30.0
const MARK_APART := 6.0
const HOLDING := [E.STATION, E.SHOULDER, E.SUPPORT, E.DRIFT, E.ASCENT]
const DEFENDING := [E.STATION, E.MARK]

var _cnt := {}
var _left := 0
var _marks := 0


func _add(key: String, by: float = 1.0) -> void:
	_cnt[key] = float(_cnt.get(key, 0.0)) + by


func _size(m: float) -> String:
	if m < 4.0:
		return "1.5-4"
	if m < 9.0:
		return "4-9"
	return "9+"


func _initialize() -> void:
	var seeds := [1]
	var minutes := 10.0
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds": seeds = Array(v.split(",")).map(func(x): return int(x))
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
			"--list": _left = int(v)
			"--bookmarks": _marks = int(v)
	for s in seeds:
		_cnt = {}
		_one(int(s), minutes)
		var keys := _cnt.keys()
		keys.sort()
		for k in keys:
			print("CNT %s %s" % [k, str(snappedf(float(_cnt[k]), 0.01))])
	quit()


func _one(seed_value: int, minutes: float) -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = seed_value
	opts.minutes = minutes
	opts.trace = false
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var n := ctx.players.size()
	# Base, at the trace's cadence.
	var base_was := PackedVector3Array()
	base_was.resize(n)
	var phase_was := PackedFloat32Array()
	phase_was.resize(n)
	var ball_was := Vector3.ZERO
	var sampled := false
	var base_rows := []
	# The sent point, at each man's own recompute.
	var seen_tick := PackedInt32Array()
	seen_tick.resize(n)
	seen_tick.fill(-1)
	var had := PackedByteArray()
	had.resize(n)
	var live_was := PackedByteArray()
	live_was.resize(n)
	var target_was := PackedVector3Array()
	target_was.resize(n)
	var errand_was := PackedInt32Array()
	errand_was.resize(n)
	var poss_was := PackedInt32Array()
	poss_was.resize(n)
	var parts_had := PackedByteArray()
	parts_had.resize(n)
	var mark_was := PackedInt32Array()
	mark_was.resize(n)
	mark_was.fill(-1)
	# A marker gone on another errand: the tick he left his man on.
	var left_tick := PackedInt32Array()
	left_tick.resize(n)
	left_tick.fill(-1)
	var station_was := PackedVector3Array()
	station_was.resize(n)
	var station_tick := PackedInt32Array()
	station_tick.resize(n)
	station_tick.fill(-100000)
	# The man he had before the one he has, and when that changed.
	var mark_before := PackedInt32Array()
	mark_before.resize(n)
	mark_before.fill(-1)
	var mark_tick := PackedInt32Array()
	mark_tick.resize(n)
	mark_tick.fill(-100000)
	var parts_was := []
	var conds_was := []
	var press_was := []
	for i in n:
		parts_was.append([])
		conds_was.append([])
		press_was.append("")
	var marked := []
	while not m.finished:
		if _marks > 0:
			ToolCheckpoints.step(m, opts)
		else:
			m.tick()
		var tick := ctx.tick_index
		if tick % SimConsts.TRACE_TICKS == 0:
			var dt := float(SimConsts.TRACE_TICKS) * SimConsts.DT
			var ball := ctx.shape_ball
			ball.y = 0.0
			var let_out := SimConsts.horizontal_length(ball - ball_was) / dt > SimContext.SHAPE_BALL_SPEED * 1.1
			for p in ctx.players:
				if not p.on_pitch:
					continue
				var now := SimShape.shape_position(ctx, p)
				var phase := ctx.man_phase_of(p)
				if sampled:
					var speed := SimConsts.horizontal_length(now - base_was[p.id]) / dt
					if speed > ClipFinder.STATION_SPEED:
						var by_ball := SimConsts.horizontal_length(now - SimShape.shape_position(ctx, p, ball_was, phase))
						var by_phase := SimConsts.horizontal_length(now - SimShape.shape_position(ctx, p, ball, phase_was[p.id]))
						var cause := "other"
						if p.is_keeper:
							cause = "keeper"
						elif by_ball >= by_phase and by_ball > 0.5 * speed * dt:
							cause = "leash" if let_out else "ball"
						elif by_phase > 0.5 * speed * dt:
							cause = "phase"
						base_rows.append([tick, speed, cause, p.id])
						if _left > 0 and not p.is_keeper:
							_left -= 1
							print("BASE seed=%d t=%d #%d %s %.1f m/s %s by_ball=%.2f by_phase=%.2f phase=%.2f>%.2f span=%.1f poss=%d team=%d" % [
								seed_value, tick, p.shirt, SimRole.name_of(p.role),
								speed, cause, by_ball, by_phase, phase_was[p.id], phase,
								ctx.man_span[p.id] if p.id < ctx.man_span.size() else -1.0, ctx.possession_team, p.team])
				base_was[p.id] = now
				phase_was[p.id] = phase
			ball_was = ball
			sampled = true
		for p in ctx.players:
			if not p.on_pitch or p.is_keeper or p.move_target_tick == seen_tick[p.id]:
				continue
			seen_tick[p.id] = p.move_target_tick
			var live := ctx.in_play
			var both := live and live_was[p.id] == 1 and had[p.id] == 1
			var ours := ctx.possession_team == p.team
			var errand := p.errand
			var base := SimShape.shape_position(ctx, p)
			var parts := []
			var conds := []
			if ours and errand in HOLDING:
				parts = _with_ball(ctx, p, base)
				conds = _conds(ctx, p, base, parts)
			elif not ours and errand in DEFENDING:
				parts = [base]
			# A support presser: in a lane to one of their outlets, or on the
			# point goal-side of the ball he falls back on with nobody on it.
			var press := ""
			if errand == E.PRESS and p.id < ctx.press_lane.size():
				var lane_was := ctx.press_lane[p.id]
				var lane := SimDefending._press_lane_point(ctx, p, ctx.ball.ground_pos())
				press = "back" if lane == Vector3.INF else "lane%d" % ctx.press_lane[p.id]
				ctx.press_lane[p.id] = lane_was
			# A marker: where his zone is centred, the man it gives him, and how
			# far marking has the two of them from his station.
			var marks := errand == E.MARK and p.marking_target >= 0
			if not ours and live and errand in DEFENDING:
				var station := SimMovement._hold_the_line(ctx, p, base)
				_add("mark.asked")
				# Why the man he had is not his now: out of his zone, a
				# teammate's, or another man preferred; and whether his station
				# was itself on the move, a side changing shape.
				if errand_was[p.id] == E.MARK and mark_was[p.id] >= 0 and had[p.id] == 1 \
						and (not marks or p.marking_target != mark_was[p.id]):
					var former := ctx.players[mark_was[p.id]]
					var centre := station if SimMovement.mark_zone_station else target_was[p.id]
					var reach := SimMovement.MARK_ZONE + (SimMovement.MARK_KEEP if SimMovement.mark_zone_station else 0.0)
					var why := "preferred"
					if SimConsts.horizontal_length(former.pos - centre) > reach:
						why = "zone"
					elif SimMovement._claimed_from(ctx, p, former):
						why = "claimed"
					var since := float(tick - station_tick[p.id]) * SimConsts.DT
					var pace := SimConsts.horizontal_length(station - station_was[p.id]) / maxf(since, 0.01)
					_add("mark.why.%s.%s" % ["other" if marks else "dropped", why])
					if _marks > 0 and why == "zone" and p.dist_to(ctx.ball.ground_pos()) <= MARK_NEAR:
						marked.append([p.dist_to(ctx.ball.ground_pos()), tick, "%s #%d lets #%d go, %.0f m from his station" % [
							ctx.teams[p.team].short_name, p.shirt, former.shirt,
							SimConsts.horizontal_length(former.pos - station)]])
					if since < 0.5 and pace > 3.0:
						_add("mark.why.%s.%s.moving" % ["other" if marks else "dropped", why])
				# A man taken on: whether the teammate who last had him is only
				# away on another errand, and nearer him than this man is.
				if marks and had[p.id] == 1 and (errand_was[p.id] != E.MARK or p.marking_target != mark_was[p.id]):
					var taken := ctx.players[p.marking_target]
					var away := ""
					var nearer := false
					for q in ctx.players:
						if q == p or q.team != p.team or not q.on_pitch or q.marking_target != taken.id or q.errand == E.MARK:
							continue
						away = SimMovement.ERRAND_NAMES[q.errand]
						nearer = q.dist_to(taken.pos) < p.dist_to(taken.pos)
					_add("mark.take.n")
					if away != "":
						_add("mark.take.away.%s" % away)
						if nearer:
							_add("mark.take.away_nearer")
				station_was[p.id] = station
				station_tick[p.id] = tick
				if marks:
					var man := ctx.players[p.marking_target]
					var man_off := SimConsts.horizontal_length(man.pos - station)
					var he_off := SimConsts.horizontal_length(p.pos - station)
					_add("mark.n")
					_add("mark.man_off", man_off)
					_add("mark.he_off", he_off)
					if man_off > SimMovement.MARK_ZONE:
						_add("mark.man_out")
					if he_off > 10.0:
						_add("mark.he_off10")
				if had[p.id] == 1 and live_was[p.id] == 1:
					var apart := SimConsts.horizontal_length(target_was[p.id] - station)
					_add("mark.centres.n")
					_add("mark.centres.apart", apart)
					if apart > 5.0:
						_add("mark.centres.5")
					if apart > 10.0:
						_add("mark.centres.10")
					# What each centre gives him, on this one state.
					var keep_target := p.move_target
					var keep_man := p.marking_target
					var keep_switch := SimMovement.mark_zone_station
					p.move_target = target_was[p.id]
					p.marking_target = mark_was[p.id]
					SimMovement.mark_zone_station = true
					var by_station := SimMovement._assign_mark(ctx, p, station)
					SimMovement.mark_zone_station = false
					var by_target := SimMovement._assign_mark(ctx, p, station)
					SimMovement.mark_zone_station = keep_switch
					p.move_target = keep_target
					p.marking_target = keep_man
					if by_station != by_target:
						_add("mark.differs")
						if by_station < 0:
							_add("mark.differs.station_none")
						elif by_target < 0:
							_add("mark.differs.target_none")
						else:
							_add("mark.differs.other_man")
			# How long a marker is away on another errand before he has the
			# same man again.
			if had[p.id] == 1 and not ours:
				if errand_was[p.id] == E.MARK and errand != E.MARK and errand != E.STATION:
					left_tick[p.id] = tick
					_add("mark.left.%s" % SimMovement.ERRAND_NAMES[errand])
				elif marks and errand_was[p.id] != E.MARK and left_tick[p.id] >= 0:
					var gone := float(tick - left_tick[p.id]) * SimConsts.DT
					var same_man := p.marking_target == mark_was[p.id]
					var bucket := "over4"
					for edge: float in [0.3, 0.6, 1.0, 2.0, 4.0]:
						if gone <= edge:
							bucket = "%.1f" % edge
							break
					_add("mark.back.%s.%s" % ["same" if same_man else "other", bucket])
					left_tick[p.id] = -1
			if both and poss_was[p.id] == ctx.possession_team and not ours:
				var change := ""
				if marks and errand_was[p.id] == E.MARK:
					change = "same" if p.marking_target == mark_was[p.id] else "other"
				elif marks and errand_was[p.id] == E.STATION:
					change = "picked"
				elif errand == E.STATION and errand_was[p.id] == E.MARK:
					change = "dropped"
				if change != "":
					var moved := SimConsts.horizontal_length(p.move_target - target_was[p.id])
					_add("mark.change.%s" % change)
					# Sent to another and back: the man he has now is the one
					# he had before the last change, and that was not long ago.
					if change != "same":
						var now_man := p.marking_target if marks else -1
						var since := float(tick - mark_tick[p.id]) * SimConsts.DT
						if now_man == mark_before[p.id]:
							if since <= 2.0:
								_add("mark.back2.%s" % change)
							if since <= 4.0:
								_add("mark.back4.%s" % change)
						mark_before[p.id] = mark_was[p.id] if errand_was[p.id] == E.MARK else -1
						mark_tick[p.id] = tick
					if moved >= JUMP:
						_add("mark.jump.%s" % change)
						_add("mark.jump.%s.metres" % change, moved)
						if _left > 0:
							_left -= 1
							print("MARK seed=%d t=%d #%d %s %s %.1f m" % [seed_value, tick, p.shirt, SimRole.name_of(p.role), change, moved])
			if both:
				var jump := SimConsts.horizontal_length(p.move_target - target_was[p.id])
				var pair := "%s>%s" % [SimMovement.ERRAND_NAMES[errand_was[p.id]], SimMovement.ERRAND_NAMES[errand]]
				_add("jump.n")
				if jump >= JUMP:
					_add("jump.over")
					_add("jump.pair.%s" % pair)
					_add("jump.metres", jump)
					var by := ""
					if parts_had[p.id] == 1 and poss_was[p.id] == ctx.possession_team \
							and parts.size() == (parts_was[p.id] as Array).size() and not parts.is_empty():
						by = _furthest(p, parts, parts_was[p.id], target_was[p.id])
						_add("jumpby.%s.%s" % ["with" if ours else "without", by])
					if press != "" and press_was[p.id] != "":
						var kind := "back>back"
						if press != "back" and press_was[p.id] != "back":
							kind = "lane>lane" if press == press_was[p.id] else "lane>other"
						elif press != "back":
							kind = "back>lane"
						elif press_was[p.id] != "back":
							kind = "lane>back"
						_add("press.%s" % kind)
						_add("press.%s.metres" % kind, jump)
					if _left > 0:
						_left -= 1
						print("JUMP seed=%d t=%d #%d %s %.1f m %s" % [seed_value, tick, p.shirt, pair, jump, by])
				if press != "" and press_was[p.id] != "":
					_add("press.n")
				if parts.size() == 4:
					# How much each adds, whoever it is asked of: its men are
					# the forwards, the link players, and everyone.
					_add("adds.n")
					for k in 3:
						var adds := SimConsts.horizontal_length(parts[k + 1] - parts[k])
						_add("adds.%s.metres" % ["shoulder", "link", "support"][k], adds)
						if adds > 0.25:
							_add("adds.%s.on" % ["shoulder", "link", "support"][k])
				if parts.size() == 4 and parts_had[p.id] == 1 and (parts_was[p.id] as Array).size() == 4:
					_add("gate.n")
					var names := ["shoulder", "link", "support"]
					for k in 3:
						var step := SimConsts.horizontal_length(
							(parts[k + 1] - parts[k]) - (parts_was[p.id][k + 1] - parts_was[p.id][k]))
						if step < GATE_STEP:
							continue
						var why := _why(k, conds, conds_was[p.id])
						_add("gate.%s.%s.%s" % [names[k], why, _size(step)])
						_add("gate.%s.metres" % names[k], step)
						if _left > 0:
							_left -= 1
							print("GATE seed=%d t=%d #%d %s %s %.1f m" % [seed_value, tick, p.shirt, names[k], why, step])
			had[p.id] = 1
			live_was[p.id] = 1 if live else 0
			target_was[p.id] = p.move_target
			errand_was[p.id] = errand
			mark_was[p.id] = p.marking_target
			poss_was[p.id] = ctx.possession_team
			press_was[p.id] = press
			parts_had[p.id] = 0 if parts.is_empty() else 1
			parts_was[p.id] = parts
			conds_was[p.id] = conds
	# The moments nearest the ball, each one of its own.
	marked.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var kept := []
	for row in marked:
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
		f.store_string("# seed %d, tick %d: %s\n\n    ./run.sh view3d --from-bookmark res://bookmarks/reel/seed%d-t%d\n    ./run.sh replay --seed %d --tick %d --around 6 --clock-rate %s --home %s --away %s --minutes %s\n" % [
			seed_value, int(row[1]), row[2], seed_value, int(row[1]), seed_value, int(row[1]),
			str(opts.clock_rate), str(opts.home_quality), str(opts.away_quality), str(opts.minutes)])
		print("MARK seed%d-t%d %s" % [seed_value, int(row[1]), row[2]])
	# The base rows, as the moment counts them: ball live at both samples, the
	# worst man of the sample.
	var dead := ClipFinder._dead_ticks(ctx)
	var worst := {}
	for row in base_rows:
		var t := int(row[0])
		if ClipFinder._is_dead(dead, t) or ClipFinder._is_dead(dead, t - SimConsts.TRACE_TICKS):
			continue
		_add("base.men.%s" % row[2])
		if not worst.has(t) or float(row[1]) > float(worst[t][1]):
			worst[t] = row
	for t in worst:
		_add("base.samples")
		_add("base.worst.%s" % worst[t][2])
	_add("minutes", float(ctx.tick_index) * SimConsts.DT / 60.0)


## The station with the ball, stage by stage, as the engine builds it:
## [base, after the shoulder run, after the link, after the support step].
func _with_ball(ctx: SimContext, p: SimPlayer, base: Vector3) -> Array:
	var run := p.making_run
	var errand := p.errand
	var t := ctx.tallies.movement
	var kept := [t.link_asked, t.link_no_gap, t.link_no_ahead, t.link_applied, t.link_moved, t.link_stood]
	var on := p.gate_on.duplicate()
	var asked := p.gate_tick.duplicate()
	var s1 := SimMovement._run_in_behind(ctx, p, base)
	var s2 := SimShape.link_station(ctx, p, s1)
	var s3 := SimMovement._support_adjust(ctx, p, s2)
	p.making_run = run
	p.errand = errand
	p.gate_on = on
	p.gate_tick = asked
	t.link_asked = kept[0]
	t.link_no_gap = kept[1]
	t.link_no_ahead = kept[2]
	t.link_applied = kept[3]
	t.link_moved = kept[4]
	t.link_stood = kept[5]
	return [base, s1, s2, s3]


## The conditions each of the three gates on, for the label only: the step is
## measured off the engine's own functions.
func _conds(ctx: SimContext, p: SimPlayer, base: Vector3, parts: Array) -> Array:
	var dir := ctx.pitch.attack_dir(p.team)
	var shoulder := [
		ctx.ball.pos.x * dir < -ctx.pitch.half_length * 0.1,
		p.dist_to(ctx.ball.ground_pos()) > 38.0,
	]
	var line: float = SimReferee.offside_line(ctx, p.team) * dir
	var mid_sum := 0.0
	var mids := 0
	for oid in ctx.opponent_ids(p.team):
		var o := ctx.players[oid]
		if o.on_pitch and not o.is_keeper and (o.role == SimRole.DM or o.role == SimRole.CM or o.role == SimRole.AM):
			mid_sum += o.pos.x * dir
			mids += 1
	var mid_line := mid_sum / float(maxi(mids, 1))
	var pocket: float = minf((line + mid_line) * 0.5, line - SimShape.LINK_ONSIDE)
	var ahead := pocket - ctx.shape_ball.x * dir
	var link := [
		line - mid_line < SimOfferPoints.POCKET_GAP,
		ahead < SimShape.LINK_AHEAD_MIN,
		ahead > SimShape.LINK_AHEAD_MAX,
	]
	var from: Vector3 = parts[2]
	var away := SimConsts.horizontal(from - ctx.shape_ball)
	var support := [
		ctx.possession_player == p.id,
		away.length() > SimMovement.SUPPORT_REACH,
		(from.x - ctx.shape_ball.x) * dir > 6.0,
		away.length() <= SimMovement.SUPPORT_RADIUS,
	]
	return [shoulder, link, support]


func _why(k: int, now: Array, was: Array) -> String:
	var names := [["ball_x", "38m"], ["no_gap", "ahead_min", "ahead_max"], ["on_ball", "reach_34", "ahead_6", "radius_12"]]
	if now.size() != 3 or was.size() != 3:
		return "other"
	for i in (now[k] as Array).size():
		if now[k][i] != was[k][i]:
			return names[k][i]
	return "other"


## Which part of the point moved furthest between two recomputes.
func _furthest(p: SimPlayer, parts: Array, was: Array, target_was: Vector3) -> String:
	var names := ["base", "shoulder", "link", "support"]
	var best := "base"
	var most := SimConsts.horizontal_length(parts[0] - was[0])
	var last: Vector3 = parts[0]
	var last_was: Vector3 = was[0]
	for k in range(1, parts.size()):
		var step := SimConsts.horizontal_length((parts[k] - parts[k - 1]) - (was[k] - was[k - 1]))
		if step > most:
			most = step
			best = names[k]
		last = parts[k]
		last_was = was[k]
	var rest := SimConsts.horizontal_length((p.move_target - last) - (target_was - last_was))
	if rest > most:
		best = "rest"
	return best
