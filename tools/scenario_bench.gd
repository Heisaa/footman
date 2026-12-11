class_name ScenarioBench
extends RefCounted
## `./run.sh scenario` — every named situation, run many times, as a table.
##
## The half of `SimScenario` that produces numbers. The other half is
## `./run.sh view3d --scenario NAME`, which puts the identical starting position
## on screen; read that file first for why the pair exists.
##
## **How to read a row.** The six outcome columns are shares of the trials and
## sum to 100%. `goal` and `saved` together are the shots that were worth
## taking, `off` is the finish, `blocked` belongs to the defence, `lost` is the
## situation ending before a shot at all, and `none` is the clock running out
## with the ball still ours and nothing struck -- which on a five-second
## one-on-one means he did not go for goal.
##
## **`touch`, `gap s` and `back` are the three that say whether the football was
## real**, which the outcome columns cannot: a goal scored off a keeper who
## handed the ball back is a goal in the `goal` column and nowhere else
## (owner, 2026-08-23, watching `1v1-clear`).
##
## - `touch` is touches by the attacking side per trial. A man carrying the ball
##   takes one about every three tenths of a second, so a one-on-one that runs
##   four seconds and shows two touches is a ball travelling on its own.
## - `gap s` is the longest stretch in a trial that the ball went untouched by
##   anybody with nothing struck -- so a hanging cross does not count, and a ball
##   rolling away from the man meant to have it does. It is the same failure as a
##   low `touch` seen from the other side, and the pair is worth having because a
##   single long gap and a carry that is generally loose read alike in one and
##   not in the other.
## - `back` is the share of trials where the defence touched the ball and the
##   attacking side had it again within a second. Some of that is a rebound off a
##   block and is football. A third of a row is not.
##
## `cross` is crosses struck per trial and `drop m` how far the nearest of ours
## was from the ball when the first of them came down through heading height.
## The pair separates the two ways a cross fails, which are fixed in different
## files: a ball nobody put in, and a ball nobody attacked
## (`docs/THE_FOOTBALL.md` 29). A dash means no cross came down in any trial.
##
## **What a difference is worth.** Each row is n trials of a binomial, so the
## standard error on a share near a half is about `50/sqrt(n)` points: at the
## default 40 trials that is 8 points, and a row that moves by five has not
## moved. Raise `--trials` before believing a small change, and remember that
## the four variants are four different questions rather than four samples of
## one.
##
## **Three instruments, and they are meant to be used in order.** The table says
## how often; `--acts` says what was played, which is the only way to tell an act
## that is never generated from one that is chosen and fails; `--trace N` prints
## one trial's event log in order, which is where a row that reads wrong is
## finally explained.
##
## Every trial is a different seed, so the squads differ between them: the
## situation is fixed and the players in it are not, which is the same choice
## every batch in this project makes. A scenario is a property of the rules, not
## of one striker.

## Trials per scenario. Forty is a couple of seconds a scenario and enough to
## see a big move; it is not enough to see a small one, and the header says so.
const TRIALS := 40
## Trials per row for `--checks`: enough that a mechanism the engine has shows
## at least once, few enough to run on any change.
const CHECK_TRIALS := 8
## Seeds start here so a scenario run is reproducible and does not collide with
## the golden replays' seeds.
const SEED_BASE := 4000


## Runs the selected rows and prints them. Returns how many held checks failed,
## so `./run.sh scenario --checks` can exit non-zero.
## The plans the next `_results` builds its matches with, by name; empty is
## the default plan. Set from `--plan` and `--away-plan`.
static var plans := ["", ""]


static func run(flags: Dictionary) -> int:
	plans = [String(flags.get("plan", "")), String(flags.get("away-plan", ""))]
	var only := String(flags.get("only", ""))
	var checks_only := flags.has("checks")
	var trials := int(flags.get("trials", CHECK_TRIALS if checks_only else TRIALS))
	var quality := float(flags.get("quality", 0.6))
	var list: Array[SimScenario] = []
	# Two saved runs set against each other, nothing run: `--now FILE
	# --against FILE`, for runs made side by side (`tools/switch_checks.sh`).
	if flags.has("now") and flags.has("against"):
		var file := FileAccess.open(String(flags["now"]), FileAccess.READ)
		var now: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
		if typeof(now) != TYPE_DICTIONARY:
			printerr("%s is not a saved scenario run" % flags["now"])
			return 1
		return _against(now, String(flags["against"]))
	if flags.has("harvest"):
		return _harvested(Harvest.load_scenarios(String(flags["harvest"])),
			int(flags.get("trials", CHECK_TRIALS)), quality)
	var wanted := only.split(",", false)
	for s in SimScenarios.all():
		if only == "" or wanted.has(s.name):
			list.append(s)
	if list.is_empty():
		print("no scenario named '%s'. known: %s" % [only, ", ".join(SimScenarios.names())])
		return 1

	# Single trials asked for on their own are run on their own: the table is
	# forty trials a row and a trace is one.
	var single := flags.has("trace") or flags.has("each")
	if single and not (checks_only or flags.has("save") or flags.has("against") or flags.has("acts")):
		if flags.has("each"):
			_each(list, trials, quality)
		if flags.has("trace"):
			_trace(list, int(flags.get("trace", 0)), quality)
		return 0

	# Every trial once; the table, the checks and the acts are all read off the
	# same results.
	var results := {}
	for s in list:
		results[s.name] = _results(s, trials, quality)

	if not checks_only:
		print("Set situations, run forward  (%d trials each, quality %.2f, standard clock)" % [
			trials, quality])
		print("  shares of how the situation ended, and they sum to 100")
		print("  %-16s %6s %6s %6s %6s %6s %6s | %6s %6s %5s %6s %6s | %5s %5s %5s %5s" % [
			"", "goal", "saved", "off", "block", "lost", "none",
			"shot s", "shot m", "box s", "cross", "drop m",
			"touch", "gap s", "away", "back"])
		for s in list:
			print("  " + _row(s, results[s.name]))
		print("  what the defence did with it, %.0f s on, where a row plays on:" % SimScenarios.PLAY_ON_SECONDS)
		for s in list:
			if s.play_on > 0.0:
				_after(s, results[s.name])
		print("  how the lost trials were lost, where a row lost any:")
		for s in list:
			var any := false
			for r in results[s.name]:
				if (r as SimScenario.Result).lost_how != "":
					any = true
			if any:
				print("  %s" % s.name)
				_how_lost(results[s.name], trials, 0.0)
		print("  a share near a half carries about %.0f points of standard error at n=%d;" % [
			50.0 / sqrt(float(trials)), trials])
		print("  a row that moved by less than that has not moved. --trials N for more.")
		for s in list:
			print("  %-16s %.0f s  %s" % [s.name, s.seconds, s.title])
			print("  %-16s       expect: %s" % ["", s.expect])
	var failed := _checks(list, results, trials)
	_canaries(list, results, trials)
	var shares := _shares(list, results, trials)
	if flags.has("against"):
		failed += _against(shares, String(flags["against"]))
	if flags.has("save"):
		var file := FileAccess.open(String(flags["save"]), FileAccess.WRITE)
		if file == null:
			printerr("could not write %s" % flags["save"])
		else:
			file.store_string(JSON.stringify(shares, "\t", true))
			file.close()
			print("  saved to %s" % flags["save"])
	if flags.has("acts"):
		_acts(list, results, trials)
	if flags.has("each"):
		_each(list, trials, quality)
	if flags.has("trace"):
		_trace(list, int(flags.get("trace", 0)), quality)
	return failed


## `--each`: a pass this long or more is listed with its length.
const EACH_LONG := 25.0


## `--each`: every trial on a line -- its seed (the one `--trace` and `view3d
## --scenario NAME --seed N --home Q --away Q` play again), how it ended, and
## what the attacking side played, in order. For picking the trials to trace
## or to film.
static func _each(list: Array[SimScenario], trials: int, quality: float) -> void:
	for s in list:
		print("%s, each of %d trials (quality %.2f):" % [s.name, trials, quality])
		for i in trials:
			var opts := SimRunner.Options.new()
			opts.seed_value = SEED_BASE + i
			opts.home_quality = quality
			opts.away_quality = quality
			opts.minutes = 90.0
			opts.scenario = s
			if plans[0] != "":
				opts.home_tactics = SimTactics.by_name(plans[0])
			if plans[1] != "":
				opts.away_tactics = SimTactics.by_name(plans[1])
			s.traced = true
			var r: SimScenario.Result = s.run(SimRunner.build(opts))
			s.traced = false
			var played := PackedStringArray()
			var last := ""
			var run := 0
			for entry in r.log:
				var e: Dictionary = entry[1]
				if int(e["ev"]) != SimTelemetry.Ev.TOUCH or int(e.get("team", -1)) != s.attacking_team:
					continue
				var act: String = SimTelemetry.TOUCH_NAMES[int(e.get("kind", 0))]
				var d := float(e.get("dist", 0.0))
				if d >= EACH_LONG:
					act += " %.0f m" % d
				if act == last:
					run += 1
					played[played.size() - 1] = "%s x%d" % [act, run]
				else:
					played.append(act)
					last = act
					run = 1
			print("  %2d (seed %d)  %-7s %s%s" % [i, SEED_BASE + i, SimScenario.RESOLUTIONS[r.resolution],
				(r.lost_how + ": ") if r.lost_how != "" else "", ", ".join(played)])


static func _results(s: SimScenario, trials: int, quality: float) -> Array:
	var out := []
	for i in trials:
		var opts := SimRunner.Options.new()
		opts.seed_value = SEED_BASE + i
		opts.home_quality = quality
		opts.away_quality = quality
		# Long enough that the match clock never runs out underneath a trial;
		# the scenario stops itself.
		opts.minutes = 90.0
		opts.scenario = s
		# The plans, by name (`--plan`, `--away-plan`): a drill against a press
		# is a different drill. Built fresh for each trial; a plan is mutable.
		if plans[0] != "":
			opts.home_tactics = SimTactics.by_name(plans[0])
		if plans[1] != "":
			opts.away_tactics = SimTactics.by_name(plans[1])
		out.append(s.run(SimRunner.build(opts)))
	return out


## The mechanism checks: for each, the share of trials it held in.
##
## A held check fails the run when it never happened in any trial (or, turned
## round, happened in every one) -- a floor only the absence of the mechanism
## crosses, so it does not move with tuning. `wanted` rows are the behaviours
## the engine does not have yet; they print and never fail, and one that starts
## firing says so.
static func _checks(list: Array[SimScenario], results: Dictionary, trials: int) -> int:
	var failed := 0
	print("")
	print("Mechanisms  (share of %d trials in which each held; FAIL when it never did)" % trials)
	for s in list:
		if s.checks.is_empty():
			continue
		print("  %s" % s.name)
		_how_lost(results[s.name], trials, 0.5)
		for k in s.checks.size():
			var c: SimScenario.Check = s.checks[k]
			var held := 0
			for r in results[s.name]:
				if c.passes((r as SimScenario.Result).fired[k] == 1):
					held += 1
			var mark := "ok"
			if c.wanted:
				mark = "wanted"
			elif held == 0:
				mark = "FAIL"
				failed += 1
			print("    %-7s %4.0f%%  %s%s" % [mark, 100.0 * float(held) / float(trials),
				"not: " if c.forbid else "", c.label])
			if held < trials and not c.forbid:
				_where_it_broke(c, k, results[s.name])
	print("  %d held checks failed. `wanted` is football the engine does not reliably" % failed)
	print("  do yet; it is reported and never fails.")
	return failed


## Under a check that did not always fire, where its chain broke, summed over
## the trials it did not fire in: for each act the decision layer chooses, how
## often it was on the side's list and played, and what it lost on; for a
## mechanism with a `why`, the share of ticks each gate refused it.
static func _where_it_broke(c: SimScenario.Check, k: int, results: Array) -> void:
	var names: Array[String] = []
	for a in c.acts:
		names.append(String(SimDecision.Action.keys()[a]).to_lower().replace("_", " "))
	for a in c.rares:
		names.append(SimDecisionTally.RARE_ACTS[a] + " (both sides)")
	var sums := []
	for i in names.size():
		sums.append([0, 0, 0, 0.0, 0.0])
	var gates := {}
	var ticks := 0
	var misses := 0
	var furthest := {}
	for r in results:
		var res := r as SimScenario.Result
		if res.fired[k] == 1:
			continue
		misses += 1
		for i in names.size():
			var row: Array = res.chain[k][i]
			for j in 5:
				sums[i][j] += row[j]
		for g in res.why[k]:
			gates[g] = int(gates.get(g, 0)) + int(res.why[k][g])
			ticks += int(res.why[k][g])
		var deepest := -1
		for g in res.why[k]:
			deepest = maxi(deepest, c.gates.find(g))
		if deepest >= 0:
			var name: String = c.gates[deepest]
			furthest[name] = int(furthest.get(name, 0)) + 1
	for i in names.size():
		var d: int = sums[i][0]
		var listed: int = sums[i][1]
		var played: int = sums[i][2]
		if d == 0:
			print("              %s: the side made no decision; chosen outside the decision layer" % names[i])
			continue
		var line := "              %s: on the list in %d of %d decisions, played %d" % [names[i], listed, d, played]
		var lost := listed - played
		if lost > 0 and i < c.acts.size():
			line += "; lost at success %.2f against %.2f played" % [
				float(sums[i][3]) / lost, float(sums[i][4]) / lost]
		print(line)
	if ticks > 0:
		var keys := gates.keys()
		keys.sort_custom(func(a: String, b: String) -> bool: return int(gates[a]) > int(gates[b]))
		var parts := PackedStringArray()
		for g in keys:
			parts.append("%s %.0f%%" % [g, 100.0 * float(gates[g]) / float(ticks)])
		print("              refused, share of %d ticks in %d trials: %s" % [ticks, misses, ", ".join(parts)])
	if not furthest.is_empty():
		var parts := PackedStringArray()
		for g in c.gates:
			if furthest.has(g):
				parts.append("%s %d" % [g, int(furthest[g])])
		print("              furthest gate reached, trials: %s" % ", ".join(parts))


## Harvested moments (`Harvest`), each run `trials` times on fresh seeds: per
## kind, how often the act came again, as a spread over the moments, and the
## moments where it came least. A moment where it never comes again is a
## situation the engine reached and cannot reach twice.
static func _harvested(list: Array[SimScenario], trials: int, quality: float) -> int:
	if list.is_empty():
		print("no harvested moments")
		return 1
	var by_kind := {}
	for s in list:
		var results := _results(s, trials, quality)
		var again := 0
		for r in results:
			if (r as SimScenario.Result).fired[0] == 1:
				again += 1
		var kind := s.name.split("-")[1]
		if not by_kind.has(kind):
			by_kind[kind] = []
		by_kind[kind].append([float(again) / float(trials), s.name])
	print("Harvested moments, %.1f s before the act, %d trials each on fresh seeds" % [Harvest.LEAD, trials])
	for kind in by_kind:
		var rows: Array = by_kind[kind]
		rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		var mean := 0.0
		var buckets := [0, 0, 0, 0]
		for r in rows:
			var share := float(r[0])
			mean += share
			buckets[0 if share == 0.0 else (1 if share <= 0.25 else (2 if share < 0.75 else 3))] += 1
		print("  %-6s %3d moments: the act again in %.0f%% of trials on average" % [kind, rows.size(),
			100.0 * mean / float(rows.size())])
		print("         moments by how often: never %d, up to a quarter %d, a quarter to three quarters %d, three quarters and up %d" % buckets)
		var least := PackedStringArray()
		for r in rows.slice(0, 3):
			least.append("%s %.0f%%" % [r[1], 100.0 * float(r[0])])
		print("         least: %s" % ", ".join(least))
	return 0


## What the defence did with the balls it won (`Result.after`).
static func _after(s: SimScenario, results: Array) -> void:
	var ways := {}
	var n := 0
	for r in results:
		var after: String = (r as SimScenario.Result).after
		if after == "":
			continue
		n += 1
		ways[after] = int(ways.get(after, 0)) + 1
	if n == 0:
		return
	var keys := ways.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(ways[a]) > int(ways[b]))
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%s %d" % [k, int(ways[k])])
	print("  %-16s won in %d: %s" % [s.name, n, ", ".join(parts)])


## How the trials that ended `lost` were lost, when at least `share` of them
## did: the first event that took the ball off the side. A row reading `lost`
## 85% says which layer to open only once it says by what.
static func _how_lost(results: Array, trials: int, share: float) -> void:
	var ways := {}
	var lost := 0
	for r in results:
		var how: String = (r as SimScenario.Result).lost_how
		if how == "":
			continue
		lost += 1
		ways[how] = int(ways.get(how, 0)) + 1
	if lost == 0 or float(lost) < share * float(trials):
		return
	var keys := ways.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(ways[a]) > int(ways[b]))
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%s %d" % [k, int(ways[k])])
	print("              lost in %d of %d: %s" % [lost, trials, ", ".join(parts)])


## The instruments checked against themselves. A tally that never counts
## reads exactly like football that never happens: the chip was offered in
## eleven decisions of `1v1-onrushing` and counted played in none, for weeks,
## because only the offer was ever noted. So, over every trial: a rare act
## offered and never played, or played more often than offered, is a
## suspect instrument before it is a finding; and the checks that fired in no
## trial of any row are listed together, since a check that cannot fire looks
## like one that has not yet.
static func _canaries(list: Array[SimScenario], results: Dictionary, trials: int) -> void:
	var acts := SimDecisionTally.RARE_ACTS.size()
	var offered := PackedInt32Array()
	var played := PackedInt32Array()
	offered.resize(acts)
	played.resize(acts)
	var never := PackedStringArray()
	for s in list:
		for r in results[s.name]:
			var res := r as SimScenario.Result
			for a in mini(acts, res.rare_offered.size()):
				offered[a] += res.rare_offered[a]
				played[a] += res.rare_played[a]
		for k in s.checks.size():
			var c: SimScenario.Check = s.checks[k]
			if c.forbid:
				continue
			var any := false
			for r in results[s.name]:
				if (r as SimScenario.Result).fired[k] == 1:
					any = true
					break
			if not any:
				never.append("%s: %s" % [s.name, c.label])
	print("")
	print("Instruments  (over every trial of every row run)")
	var parts := PackedStringArray()
	var suspect := PackedStringArray()
	for a in acts:
		var name: String = SimDecisionTally.RARE_ACTS[a]
		parts.append("%s %d/%d" % [name, played[a], offered[a]])
		if offered[a] > 0 and played[a] == 0:
			suspect.append("%s offered %d times and never played: is `played` counted?" % [name, offered[a]])
		elif played[a] > offered[a]:
			suspect.append("%s played %d times, offered %d: counted played without an offer" % [name, played[a], offered[a]])
	print("  rare acts, played/offered: %s" % ", ".join(parts))
	for line in suspect:
		print("  SUSPECT  %s" % line)
	if not never.is_empty():
		print("  never fired in any trial (%d): a check that cannot fire looks like this too" % never.size())
		for line in never:
			print("    %s" % line)


## Every check's held count and every row's resolutions, as `[count, trials]`
## under one key each, for `--save` and `--against`.
static func _shares(list: Array[SimScenario], results: Dictionary, trials: int) -> Dictionary:
	var out := {}
	for s in list:
		for k in s.checks.size():
			var c: SimScenario.Check = s.checks[k]
			var held := 0
			for r in results[s.name]:
				if c.passes((r as SimScenario.Result).fired[k] == 1):
					held += 1
			var tag := "wanted" if c.wanted else "held"
			out["%s | %s | %s" % [s.name, tag, c.label]] = [held, trials]
		var ends := {}
		for r in results[s.name]:
			var name: String = SimScenario.RESOLUTIONS[(r as SimScenario.Result).resolution]
			ends[name] = int(ends.get(name, 0)) + 1
		for name in SimScenario.RESOLUTIONS:
			out["%s | ends | %s" % [s.name, name]] = [int(ends.get(name, 0)), trials]
	return out


## How far two shares are apart, in standard errors of their difference.
## Two binomials, pooled: at 8 trials a side, 100% against 50% is 2.3.
static func moved_by(a: int, n: int, b: int, m: int) -> float:
	if n == 0 or m == 0:
		return 0.0
	var p := float(a + b) / float(n + m)
	var se := sqrt(p * (1.0 - p) * (1.0 / float(n) + 1.0 / float(m)))
	var d := float(b) / float(m) - float(a) / float(n)
	if se <= 0.0:
		return 0.0 if is_zero_approx(d) else signf(d) * INF
	return d / se


## A move of this many standard errors is reported; below it, it has not moved.
const MOVED_SE := 2.0


## The shares set against a saved run: only what moved by `MOVED_SE` or more,
## largest first. A held check that dropped that far fails the run, which is a
## floor with teeth: `--checks` alone fails a held check only at zero, so a
## mechanism going from every trial to one in eight passed. Returns how many
## held checks dropped.
static func _against(now: Dictionary, path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		printerr("could not read %s" % path)
		return 1
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		printerr("%s is not a saved scenario run" % path)
		return 1
	var before: Dictionary = parsed
	var moved := []
	for key in now:
		if not before.has(key):
			continue
		var a: Array = before[key]
		var b: Array = now[key]
		var z := moved_by(int(a[0]), int(a[1]), int(b[0]), int(b[1]))
		if absf(z) >= MOVED_SE:
			moved.append([key, a, b, z])
	moved.sort_custom(func(x: Array, y: Array) -> bool: return absf(x[3]) > absf(y[3]))
	print("")
	print("Against %s  (moved by %.0f standard errors or more; the rest have not moved)" % [path, MOVED_SE])
	var dropped := 0
	for m in moved:
		var key: String = m[0]
		var a: Array = m[1]
		var b: Array = m[2]
		var mark := ""
		if key.contains(" | held | ") and float(m[3]) < 0.0:
			mark = "DROPPED  "
			dropped += 1
		print("  %s%4.0f%% -> %4.0f%%  (%+.1f se)  %s" % [mark, 100.0 * float(a[0]) / float(a[1]),
			100.0 * float(b[0]) / float(b[1]), float(m[3]), key])
	if moved.is_empty():
		print("  nothing moved")
	# At two standard errors about one comparison in twenty moves by chance
	# when the trials are different samples -- a change to the squads, or to
	# anything drawn before the situation is set -- and none does when the
	# samples are the same and only the code differs.
	print("  %d compared; if the squads differ from the saved run's, about %d would move this far by chance" % [
		now.keys().filter(func(k: String) -> bool: return before.has(k)).size(),
		int(round(0.046 * float(now.keys().filter(func(k: String) -> bool: return before.has(k)).size())))])
	var gone := before.keys().filter(func(k: String) -> bool: return not now.has(k))
	var new := now.keys().filter(func(k: String) -> bool: return not before.has(k))
	# A `--only` run leaves most of the saved keys out; the count says so.
	if not gone.is_empty():
		print("  %d saved keys not in this run" % gone.size())
	for k in new:
		print("  new in this run: %s" % k)
	return dropped


static func _trace(list: Array[SimScenario], index: int, quality: float) -> void:
	for s in list:
		var opts := SimRunner.Options.new()
		opts.seed_value = SEED_BASE + index
		opts.home_quality = quality
		opts.away_quality = quality
		opts.minutes = 90.0
		opts.scenario = s
		# The plans, by name (`--plan`, `--away-plan`): a drill against a press
		# is a different drill. Built fresh for each trial; a plan is mutable.
		if plans[0] != "":
			opts.home_tactics = SimTactics.by_name(plans[0])
		if plans[1] != "":
			opts.away_tactics = SimTactics.by_name(plans[1])
		var m := SimRunner.build(opts)
		s.traced = true
		var r := s.run(m)
		s.traced = false
		print("")
		print("%s, trial %d (seed %d): %s -> %s" % [
			s.name, index, SEED_BASE + index, s.title,
			SimScenario.RESOLUTIONS[r.resolution]])
		for entry in r.log:
			var e: Dictionary = entry[1]
			var kind: int = e["ev"]
			var ev_name: String = SimTelemetry.EV_NAMES[kind]
			var who := ""
			var team: int = int(e.get("team", -1))
			if team >= 0:
				who = "us" if team == s.attacking_team else "them"
			var extra := PackedStringArray()
			if kind == SimTelemetry.Ev.TOUCH:
				extra.append(SimTelemetry.TOUCH_NAMES[int(e.get("kind", 0))])
			for key in ["player", "target", "on_target", "goal", "blocked", "outcome", "reason", "ahead", "head", "chance", "hit"]:
				if e.has(key):
					extra.append("%s=%s" % [key, e[key]])
			if e.get("from") is Vector3:
				var at: Vector3 = e["from"]
				extra.append("from=(%.0f,%.0f)" % [at.x, at.z])
			elif e.has("from"):
				extra.append("from=%s" % e["from"])
			print("  %5.2f  %-14s %-4s %s" % [entry[0], ev_name, who, " ".join(extra)])


## `--acts`: what was actually played, per trial, in each situation.
##
## The outcome table says how a situation ended and cannot say why. This says
## which acts the attacking side chose, and it is the only one of the two that
## separates **an act that is never a candidate from an act that is chosen and
## fails** -- the distinction `CLAUDE.md` says this project has been
## caught by three times. A column of zeroes under `header` in a corner is not a
## heading problem.
static func _acts(list: Array[SimScenario], results: Dictionary, trials: int) -> void:
	var shown := PackedInt32Array()
	var rows := {}
	for s in list:
		var totals := PackedInt32Array()
		totals.resize(SimTelemetry.TOUCH_NAMES.size() + 4)
		for res in results[s.name]:
			var r: SimScenario.Result = res
			for k in r.acts.size():
				totals[k] += r.acts[k]
			totals[totals.size() - 4] += r.duels
			totals[totals.size() - 3] += r.offsides
			totals[totals.size() - 2] += r.fouls
			totals[totals.size() - 1] += r.feints
		rows[s.name] = totals
		for k in totals.size():
			if totals[k] > 0 and not shown.has(k):
				shown.append(k)
	shown.sort()

	var names := PackedStringArray()
	for k in shown:
		if k < SimTelemetry.TOUCH_NAMES.size():
			names.append(SimTelemetry.TOUCH_NAMES[k].substr(0, 5))
		else:
			names.append(["duel", "ofsd", "foul", "feint"][k - SimTelemetry.TOUCH_NAMES.size()])
	print("")
	print("What the attacking side played, per trial  (touch kinds, then duels, offsides, fouls, feints)")
	print("  a kind nothing ever played is not a column: the act was never chosen anywhere")
	var head := "  %-16s" % ""
	for n in names:
		head += " %5s" % n
	print(head)
	for s in list:
		var line := "  %-16s" % s.name
		for k in shown:
			var v: float = float(rows[s.name][k]) / float(trials)
			line += " %5s" % ("    ." if v == 0.0 else "%5.1f" % v)
		print(line)


static func _row(s: SimScenario, results: Array) -> String:
	var trials := results.size()
	var counts := PackedInt32Array()
	counts.resize(SimScenario.RESOLUTIONS.size())
	var shot_seconds := 0.0
	var shot_metres := 0.0
	var shots := 0
	var box_seconds := 0.0
	var crosses := 0
	var drop_total := 0.0
	var drops := 0
	var touches := 0
	var gap_total := 0.0
	var drift_total := 0.0
	var given_back := 0

	for res in results:
		var r: SimScenario.Result = res
		counts[r.resolution] += 1
		box_seconds += r.box_seconds
		crosses += r.crosses
		touches += r.touches
		gap_total += r.carry_gap
		drift_total += r.carry_drift
		if r.given_back:
			given_back += 1
		if r.drop_gap >= 0.0:
			drops += 1
			drop_total += r.drop_gap
		if r.to_shot >= 0.0:
			shots += 1
			shot_seconds += r.to_shot
			shot_metres += r.shot_from

	var n := float(trials)
	var parts := PackedStringArray()
	for c in counts:
		parts.append("%5.0f%%" % (100.0 * float(c) / n))
	var shot_n := maxf(float(shots), 1.0)
	return "%-16s %s | %6s %6s %5.2f %6.2f %6s | %5.1f %5.2f %5.2f %4.0f%%" % [
		s.name, " ".join(parts),
		"%.2f" % (shot_seconds / shot_n) if shots > 0 else "-",
		"%.1f" % (shot_metres / shot_n) if shots > 0 else "-",
		box_seconds / n,
		float(crosses) / n,
		"%.1f" % (drop_total / float(drops)) if drops > 0 else "-",
		float(touches) / n,
		gap_total / n,
		drift_total / n,
		100.0 * float(given_back) / n,
	]
