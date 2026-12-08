class_name SimPlanPick
extends RefCounted
## Whether the plan changes what the man on the ball plays.
##
## The same moment, priced twice: the candidates generated and scored under one
## plan, then under another, with `ctx.rng` put back between them so the only
## thing that differs is the plan. Counted per moment, not per match, for the
## reason `SimAblation` gives: two matches part within seconds, and a difference
## between them is a different match rather than a different plan.
##
## Unlike `SimAblation` this regenerates the list, so a plan that changes which
## options exist is seen as well as one that changes their price. That draws on
## `ctx.rng` and touches the tallies, which is why it belongs to tests and probes
## and never to a match anyone watches.

const LONG := [SimDecision.Action.LOFTED_PASS, SimDecision.Action.THROUGH_BALL, SimDecision.Action.CROSS]

## Summed over moments; `report` turns them into shares.
var moments := 0
var best_differs := 0
## The softmax's weight on a long ball, and the metres forward its pick is
## expected to take the ball, per plan.
var long_share := PackedFloat64Array([0.0, 0.0])
var forward := PackedFloat64Array([0.0, 0.0])
## Mean total-variation distance between the two plans' shares over actions.
var tvd := 0.0


## Prices this moment under `plans[0]` and `plans[1]` and adds it to the sums.
func measure(ctx: SimContext, p: SimPlayer, plans: Array[SimTactics]) -> void:
	var team: SimTeam = ctx.teams[p.team]
	var real := team.tactics
	var state := ctx.rng.get_state()
	var shares: Array[PackedFloat32Array] = []
	var picks: Array[int] = []
	for arm in 2:
		team.tactics = plans[arm]
		ctx.rng.set_state(state)
		SimDecision.options_for(ctx, p)
		var n := SimDecision.candidates.size()
		if n == 0:
			team.tactics = real
			ctx.rng.set_state(state)
			return
		var scores := PackedFloat32Array()
		var weights := PackedFloat32Array()
		SimDecision._score_all(ctx, p, scores, -1)
		SimDecision._softmax_weights(p, scores, weights)
		var total := 0.0
		for w in weights:
			total += w
		var share := PackedFloat32Array()
		share.resize(SimDecision.Action.size())
		var dir := ctx.pitch.attack_dir(p.team)
		var best := 0
		for i in n:
			var c: Dictionary = SimDecision.candidates[i]
			var w: float = weights[i] / total
			share[int(c["action"])] += w
			if int(c["action"]) in LONG:
				long_share[arm] += w
			var end: Vector3 = c["end"]
			forward[arm] += w * (end.x - ctx.ball.pos.x) * dir
			if scores[i] > scores[best]:
				best = i
		shares.append(share)
		var bc: Dictionary = SimDecision.candidates[best]
		picks.append(int(bc["action"]) * 1000 + int(bc.get("target", -1)) + 1)
	team.tactics = real
	ctx.rng.set_state(state)
	moments += 1
	if picks[0] != picks[1]:
		best_differs += 1
	var d := 0.0
	for a in shares[0].size():
		d += absf(shares[0][a] - shares[1][a])
	tvd += d * 0.5


func differs() -> float:
	return float(best_differs) / maxf(float(moments), 1.0)


func long_of(arm: int) -> float:
	return long_share[arm] / maxf(float(moments), 1.0)


func forward_of(arm: int) -> float:
	return forward[arm] / maxf(float(moments), 1.0)


func mean_tvd() -> float:
	return tvd / maxf(float(moments), 1.0)


func report() -> String:
	return "%d moments: best ball differs %.0f%%, shares move %.2f, long share %.2f v %.2f, forward %.1f v %.1f m" % [
		moments, differs() * 100.0, mean_tvd(), long_of(0), long_of(1), forward_of(0), forward_of(1)]


## Plays a match between two balanced sides and prices every on-ball decision,
## at most one per `spacing` ticks, under both plans. `into` is a sample to add
## this match's moments to, for a pool over several matches.
static func sample(seed_value: int, minutes: float, plans: Array[SimTactics], spacing: int = 10,
		into: SimPlanPick = null) -> SimPlanPick:
	var opts := SimRunner.Options.new()
	opts.seed_value = seed_value
	opts.minutes = minutes
	var m := SimRunner.build(opts)
	var out := into if into != null else SimPlanPick.new()
	var last := [-100000]
	SimDecision.probe = func(ctx: SimContext, p: SimPlayer) -> void:
		if ctx.tick_index - int(last[0]) < spacing:
			return
		last[0] = ctx.tick_index
		out.measure(ctx, p, plans)
	m.run_to_completion()
	SimDecision.probe = Callable()
	return out
