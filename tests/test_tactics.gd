class_name TestTactics
extends SimTestCase
## The Phase 5 exit criterion, in miniature (PLAN.md §10).
##
## Two contrasting plans must produce statistically distinguishable match
## traces. If they do not, the tactical layer is a lie -- so this runs on every
## test pass rather than only when someone remembers to check.
##
## The real version is `./run.sh tactics`, which shards both arms across cores
## and can afford full-length matches.
##
## **The sampled half of this runs only under `--bands`.** It simulates fourteen
## matches per arm, and at eight minutes each that is 224 match-minutes -- more
## than the whole of the rest of the suite put together, and by some distance the
## largest thing in it. It had already been cut once, from sixteen matches at eighteen
## minutes, and shortening the matches is the wrong lever anyway: what a t-test
## needs is sample size, and cutting minutes to protect the wall clock quietly
## degrades the thing being measured.
##
## So it is not shortened, it is moved. `_plans_are_distinguishable` is a
## statistical claim about a machine that is missing parts, which is what
## `--bands`, `smoke` and `accept` are for. What stays in every pass is the two
## checks that cost nothing and catch the same failure sooner: if the tactical
## layer stops being a set of modifiers on the value function, the modifiers
## themselves stop separating, and no simulation is needed to see it.
##
## **`SAMPLE` was seven and is fourteen**, for the reason the paragraph above
## gives rather than to turn a red case green. At seven, `distance` read t=4.9 and
## was never in doubt while `passes` sat either side of the 2.0 threshold -- 1.59,
## then 1.98 -- on changes that made the two plans *more* distinct, not less. A
## criterion that turns over on the second decimal of one measure is measuring its
## own sample size, and §11.1 already says a metric is judged only at a sample
## that can support it. The threshold and the five measures are untouched.
const SAMPLE := 14
const MINUTES := 8.0


func run() -> void:
	_modifiers_move_in_the_right_direction()
	_every_tactical_axis_is_a_modifier()
	_plans_change_the_ball_played()
	if bands:
		_plans_are_distinguishable()


func _modifiers_move_in_the_right_direction() -> void:
	var press := SimTactics.high_press_direct()
	var block := SimTactics.deep_block_patient()
	var pitch := SimPitch.regulation()
	check_greater(press.engage_distance(), block.engage_distance(), "a high press engages further from goal")
	check_greater(press.line_x(pitch), block.line_x(pitch), "a high press defends higher up the pitch")
	check_greater(press.press_commitment(), block.press_commitment(), "and sends more players at the ball")
	check_greater(press.direct_bias(), block.direct_bias(), "a direct plan values the forward ball more")
	check_greater(block.retention_bias(), press.retention_bias(), "a patient plan values keeping the ball more")
	check_less(press.future_discount(), block.future_discount(), "a high-tempo plan discounts the future harder")
	check_less(press.risk_weight(), block.risk_weight(), "and is less afraid of losing the ball")
	# Where each side starts to engage (`SimTactics.engagement`): the press
	# short of their box, the block only near its own goal.
	check_greater(press.engagement(0.75), 0.9, "a high press engages a ball in their half")
	check_less(block.engagement(0.75), 0.01, "a deep block stands off it")
	check_greater(block.engagement(0.2), 0.9, "and engages near its own goal")
	# And the shape follows the press up: with the ball on the edge of their
	# box the press stands further up than the shape alone puts it, and a
	# balanced plan exactly where the shape puts it.
	var balanced := SimTactics.balanced()
	check_greater(SimShape.press_step_up(press, pitch, 30.0, 0.0), 4.0, "a high press steps up onto their build-up")
	check_near(SimShape.press_step_up(balanced, pitch, 30.0, 0.0), 0.0, 0.01, "a balanced plan does not")
	check_near(SimShape.press_step_up(press, pitch, 30.0, 1.0), 0.0, 0.01, "nor does anyone with the ball")


## The same moments on the ball, priced under each plan (`SimPlanPick`): the
## plan has to change what gets played, and the direct one has to go longer and
## further forward. A modifier that moves in the right direction and never
## changes a choice is a plan the player cannot see; the critique of 2026-10-17
## found `direct_bias` flipping none of 376 decisions.
##
## Direct here is the football meaning: the ball forward sooner, and in the air
## or in behind more often.
##
## Two matches pooled, about 320 moments. One match is 140-190 of them, where
## a share of a quarter carries 3.5 points of standard error: four matches
## read alone gave 24%, 32%, 29% and 31% of best balls differing.
##
## How much further forward the direct plan plays swings as widely: eight
## matches read alone gave 2.3 to 3.8 m, and these two pooled have given 1.7.
## The bar is a direct plan plainly further forward, not a figure to hold.
const PICK_SEEDS := [11, 12]
const PICK_MINUTES := 30.0
const PICK_DIFFERS := 0.25
const PICK_LONG_RATIO := 1.5
const PICK_FORWARD_GAP := 1.0


func _plans_change_the_ball_played() -> void:
	var plans: Array[SimTactics] = [SimTactics.high_press_direct(), SimTactics.deep_block_patient()]
	var r := SimPlanPick.new()
	for seed_value: int in PICK_SEEDS:
		SimPlanPick.sample(seed_value, PICK_MINUTES, plans, 10, r)
	check_greater(float(r.moments), 60.0, "enough moments on the ball to judge (%s)" % r.report())
	check_greater(r.differs(), PICK_DIFFERS, "the plan changes the ball played (%s)" % r.report())
	check_greater(r.long_of(0), r.long_of(1) * PICK_LONG_RATIO,
		"a direct plan goes long or in behind more often (%s)" % r.report())
	check_greater(r.forward_of(0) - r.forward_of(1), PICK_FORWARD_GAP,
		"and takes the ball further forward (%s)" % r.report())


func _plans_are_distinguishable() -> void:
	var press := _sample(SimTactics.high_press_direct(), 500)
	var block := _sample(SimTactics.deep_block_patient(), 500)

	# The t of each measure goes into the message, not just the count. A bare
	# "got 1.0, expected > 1.5" names nothing: it fails for whichever measure
	# moved last and leaves the reader to re-run the suite with a print in it.
	var separated := 0
	var report := PackedStringArray()
	for key in ["possession", "pass_length", "passes", "distance", "shot_distance"]:
		var a := _extract(press, key)
		var b := _extract(block, key)
		var t: float = absf(SimValidation.welch_t(a, b))
		checks += 1
		if t > 2.0:
			separated += 1
		report.append("%s t=%.2f" % [key, t])
	check_greater(float(separated), 1.5,
		"two contrasting plans must separate on several measures (%s)" % ", ".join(report))

	# There is no directional check on pass length, and that is deliberate.
	# Under the standard clock the ordering inverts -- the press circulates
	# short and quick, the deep block clears long -- and whether it *should* is
	# an open football question, not a test one: `docs/THE_FOOTBALL.md`, 27.
	# Asserting a direction nobody has decided on is a check that fails for
	# being right. Separation is what Phase 5 asks for, and it is checked above.


func _every_tactical_axis_is_a_modifier() -> void:
	# PLAN.md §5.1: any tactical feature that cannot be expressed as a modifier
	# on the shared value function should be rejected. Neutral tactics must
	# therefore leave every derived modifier at a neutral value.
	var t := SimTactics.balanced()
	var pitch := SimPitch.regulation()
	check_between(t.risk_weight(), 0.8, 1.2, "balanced risk is neutral")
	check_between(t.direct_bias(), 0.9, 1.2, "balanced directness is neutral")
	check_between(t.retention_bias(), 0.9, 1.2, "balanced retention is neutral")
	check_between(t.width_scale(), 0.9, 1.1, "balanced width is neutral")
	check_near(t.focus_at(0.0, pitch), 1.0, 0.01, "balanced focus is neutral")
	var clone := t.clone()
	clone.press_intensity = 0.9
	check_near(t.press_intensity, 0.5, 0.01, "cloning a plan must not alias it")


static func _sample(plan: SimTactics, base_seed: int) -> Array[SimMatchStats]:
	var opts := SimRunner.Options.new()
	opts.seed_value = base_seed
	opts.minutes = MINUTES
	# The standard clock, like everything else that measures: owner's call. The
	# question this case asks -- do two contrasting plans separate -- is asked of
	# the match the player gets, not of a format nobody runs.
	opts.home_tactics = plan
	opts.away_tactics = SimTactics.balanced()
	return SimRunner.run_batch(opts, SAMPLE)


static func _extract(stats: Array[SimMatchStats], key: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for s in stats:
		match key:
			"possession":
				out.append(s.possession[0])
			"pass_length":
				out.append(s.mean_pass_length[0])
			"passes":
				out.append(float(s.passes[0]))
			"distance":
				out.append(s.distance[0] / 1000.0)
			"shot_distance":
				out.append(s.mean_shot_distance[0])
	return out
