class_name SimPossessionValue
extends RefCounted
## What having the ball is worth where it is, what losing it costs, and the break after winning it back.


# --- Scoring and selection --------------------------------------------------


## What simply having the ball is worth, in goal probability: roughly the goals
## per match divided by the possessions per match.
##
## Without this term the engine compares only the positional value of where the
## ball ends up, and a fifty-metre punt to a well-placed striker looks better
## than a fifteen-metre pass that keeps the ball. Retention has to be on the
## books or the engine plays like a team chasing a game in the 94th minute.
##
## It is an average over the pitch, and `TERRITORY` says where.
##
## 0.013 was goals over possessions, and the ball given away cost too little
## against the threat a riskier ball bought: two fifths of the wound-up passes
## in a match were played at a price under 0.6, and arrived about half the
## time. Doubled, over twenty matches ground passes to a man were lost 23.6%
## against 26.4% and the long ball to a man completed 71% against 63%, and
## more of them went to a man who had seen the passer plant (44% against 38%).
## It is the worth of the ball to a side that means to keep it, which a
## ninety-minute match of fifty possessions understates.
const POSSESSION_VALUE := 0.026
## Scale on `POSSESSION_VALUE`: 4 since 2026-10-19, the ball worth keeping
## (`docs/BACKLOG.md`, Management 3); 1 is the engine before it.
static var value_scale := 4.0
## How much more a possession is worth at the far end of the pitch than at your
## own goal line, as a fraction either side of the average above.
##
## This is the term that sends the ball forward, and it is not a taste knob. It
## is there because expected threat as this engine bakes it is flat at the back
## and the flatness is not football: 0.0001 on your own eighteen-yard line, 0.004
## at the halfway line, against the 0.013 the engine adds for merely having the
## ball. Thirty-five metres of ground gained -- the whole of your own half --
## moved a candidate's score by under a third of what having the ball at all is
## worth, and `SimPassOptions.add_passes` then multiplied that positional difference by a
## length bias of about a fifth while `POSSESSION_VALUE` went in untouched.
##
## What was left deciding between a pass forward and a pass back was `success`.
## The ball rolled back to a man with nobody near him is the highest success on
## the list by construction, so that is the ball that got played -- the same
## shape as the hold's, in `SimDecision.hold_score`, from the same cause.
##
## Lifting the map instead does not work, and the reason is worth keeping. The
## map is read twice, once as `gain` where the ball is going and once as `loss`
## for the opponent at the same point, and only `gain` is scaled by the bias. Add
## the same territory to both and the loss half wins: a flatter map makes the
## *forward* pass score worse. Territory has to be priced where the bias cannot
## reach it, which is here, beside `POSSESSION_VALUE` and added after it.
##
## An ordinary ball forward is worth a slice of the ball itself, the same ball
## backwards costs the same again, and it is charged twice, because a turnover
## hands the opponent a possession by the same measure. It stays a small
## correction where expected threat is steep -- against 0.3 inside the box -- and
## is the whole positional signal where the map is flat, which is the region the
## ball would not leave.
##
## The size was 0.4 for as long as its counterweight did not exist. Territory is
## credited in metres, so the ball that gains most of it is the long one, a long
## ball escapes the length bias because this term is added after it, and measured
## at 0.75 in that engine the side stopped playing football: 37% of every ball
## long and forward at 47% completion, possessions of 1.4 passes. What should
## have been paying for that is the cost of losing it stretched, and now
## `turnover_stretch` is: the long ball is charged per candidate for landing
## where no shirt can press.
##
## Re-measured with that in, seeds 7 and 3 at ten minutes, 0.4 against 0.75: long
## forward balls 12% -> 16% of passes at 69% completion *both times*, backward
## flat at 33%, touches in the final third 9% -> 12% and 13%, shots 5 -> 14 and
## 9, possessions still three to eight passes long. The hoofball failure did not
## come back because its cause is priced now -- the counterweight is what
## changed, not the coefficient's defensibility.
##
## At 0.75 this equals `TERRITORY_URGENT` and the urgency lerp rests. A fact
## about the compressed fit having guessed the same number, not a reason to fold
## the two constants together.
const TERRITORY := 0.75

## The same term for a match compressed to three minutes. See `SimMatchConfig`,
## "the compressed match's scoring fit" — this is a fourth knob in that fit and
## belongs to it, kept here only because it reads `POSSESSION_VALUE` beside it.
##
## 0.75 is the other column of the measurement above, and the objection recorded
## there — that it stops the engine being a passing side, possessions of 1.4
## passes, a third of every ball long and forward at 47% completion — is the
## right objection to a ninety-minute match and beside the point in one holding
## fifty possessions. Measured on its own it moved goals not at all (0.39 to
## 0.32 over forty compressed matches) while raising touches in the box by a
## quarter, which is the whole reason it is here: it delivers the ball to the
## area, and the three knobs beside it are what make arriving there worth
## something.
const TERRITORY_URGENT := 0.75


## Experiment switch: the attack given up by an option that takes the ball
## back, as a share of what the engine's possessions measure it to be
## (`attack_given_back`); 1 is as measured, 0 the engine without it. 1 since
## 2026-10-21.
##
## The tilt is a straight line, and what a possession goes on to make from
## where the ball is is not (`tools/_attack_value_probe.gd`, 24 matches of 90
## minutes at 1.0 v 1.0, the summed quality of the shots the rest of the
## possession took): 0.012 anywhere in one's own half, 0.033 in the first ten
## metres of theirs, 0.050 in the next ten, 0.087 in the next. A ball played
## 18 m or more back from 0-15 m into their half made 0.008 afterwards, what
## the grass it went to makes (0.013), against 0.038 where it was played
## from. So nothing about an attack under way is lost that the ground does not
## measure; what the tilt misses is how steeply the ground is worth more past
## halfway. Charged on the way back only: the ground forward is credited by
## the map, the run and the tilt, against the counterweights `TERRITORY`
## records, and a steeper credit forward is a different question.
static var given_back := 1.0
## What the rest of a possession makes from a point `x` metres toward their
## goal from halfway, fitted to the measurement above: `FLOOR` plus `RISE`
## growing e-fold every `FOLD` metres, up to `TOP`. Past it the measurement is
## flat (0.176 at 30-40 m, 0.193 at 40-50 m): what is left there is the shot,
## which the map prices, and the ball laid back across the box is how one is
## made, not the attack given up. Read to the end of the box it charged a
## cut-back of 2.6 m 0.14.
const GIVEN_BACK_FLOOR := 0.012
const GIVEN_BACK_RISE := 0.0139
const GIVEN_BACK_FOLD := 15.0
const GIVEN_BACK_TOP := 30.0


## The measured worth of the ball at `x` metres toward their goal, in goals.
static func measured_worth(x: float) -> float:
	return GIVEN_BACK_FLOOR + GIVEN_BACK_RISE * exp(minf(x, GIVEN_BACK_TOP) / GIVEN_BACK_FOLD)


## The attack given up by an option that ends at `to` with the ball at `from`:
## the measured worth lost going back, in the units `possession_value` is
## scaled to, less the tilt's own charge for the same ground. Charged to the
## kept case only; the lost case is `loss`.
static func attack_given_back(ctx: SimContext, team: int, from: Vector3, to: Vector3) -> float:
	var dir := ctx.pitch.attack_dir(team)
	var x0 := from.x * dir
	var x1 := to.x * dir
	if x1 >= x0 or measured:
		return 0.0
	var measured_back := (measured_worth(x0) - measured_worth(x1)) * value_scale
	var tilt := POSSESSION_VALUE * value_scale * territory(ctx) * (x0 - x1) / ctx.pitch.half_length
	return maxf(measured_back - tilt, 0.0) * given_back


## Experiment switch: the ball worth what possessions make from where it is
## (`worth_at`), in goals, the shot's currency, in place of the flat
## `POSSESSION_VALUE` x `value_scale` tilted by `TERRITORY`. The plan's
## territory weight bends the curve about its value at halfway, and
## `attack_given_back` has nothing left to add. Off, it was the flat value:
## about right at halfway (0.104 against 0.077 measured) and a third too
## little at the back and in their box (0.037 against 0.044, 0.17 against
## 0.26). On since 2026-10-22; false is the flat value.
static var measured := true
## Experiment switch, with `measured`: the plan acts on the ball's worth
## (`SimDecision.score`). The side's retention scales what keeping it is
## worth, and its tempo discounts that worth over the option's seconds as it
## does the gain. Off, both reached only the positional part, which the worth
## beside it outweighed thirteen to one in midfield: `--ablate` had the worth
## flipping half the picks and retention 2-3%. On since 2026-10-22; false is
## the worth on its own.
static var plan_on_worth := true
## Experiment switch, with `measured`: a kept option is worth the better of
## what it buys (its positional gain, the shot it sets up) and the worth of
## the ball where it ends, not their sum -- the measured worth already holds
## the shots possessions from there go on to take. Off, `cross-byline`'s
## winger valued holding the ball at the byline (0.26) over the cut-back
## (82% -> 52% of trials). On since 2026-10-22; false is the sum.
static var one_currency := true
## Experiment switch, with `measured`: the ball's worth where an option ends
## is what possessions make from there with the time the man on it will have
## (`SimPassModel.receiver_time`, the first opponent the passer knows of who
## can be on him), from `PRESSED_SHARE` of it with none to all of it with
## `PRESSED_FREE` seconds (`pressed_share`). Measured (ten matches, by the
## nearest opponent at the decision): with a man within 1.5 m a possession
## made 0.4-0.7 of what it made with nobody within 6 m, at every depth. Off,
## a carry into two defenders and a pass to a free man ended at the same
## worth, and keep-ball sides dribbled into the press. On since 2026-10-22:
## ten matches, shots a side 7.8 -> 9.5, goals 1.65 -> 1.5 -- a pressed man
## in range shoots rather than keep a ball worth less. False is where it
## ends alone.
static var pressed_worth := true
const PRESSED_SHARE := 0.6
const PRESSED_FREE := 1.2


## The share of the ball's worth the man on it keeps with `free` seconds
## before an opponent is on him.
static func pressed_share(free: float) -> float:
	return lerpf(PRESSED_SHARE, 1.0, smoothstep(0.0, PRESSED_FREE, free))
## `tools/_attack_value_probe.gd`, ten matches at 1.0 v 1.0 on 2026-10-22,
## after honest prices' steps 1 and 2, the shots and goals the rest of a
## possession made, by where the ball was: 0.044 in one's own box, 0.06 at
## -15 m, 0.08 about halfway, 0.11 at +15 m, 0.19 at +25 m, 0.26 from +30 m
## to the goal. `WORTH_FLOOR` plus `WORTH_RISE` growing e-fold every
## `WORTH_FOLD` metres, flat past `WORTH_TOP`.
const WORTH_FLOOR := 0.04
const WORTH_RISE := 0.03
const WORTH_FOLD := 16.0
const WORTH_TOP := 32.0


## What possessions make from `x` metres toward their goal from halfway.
static func worth_at(x: float) -> float:
	return WORTH_FLOOR + WORTH_RISE * exp(minf(x, WORTH_TOP) / WORTH_FOLD)


## Experiment switch, with `measured`: near their goal the worth is read off
## the angle the posts make from the ball as well as how far up it is
## (`worth_of`), measured again by width (`tools/_attack_value_probe.gd`, ten
## matches): inside the box's depth 0.47 in the middle, 0.44 at 8-18 m out,
## 0.14 wide of the box; at 30-40 m up 0.28, 0.28 and 0.22. Off, the byline
## was worth what the penalty spot is (0.26), and the winger held the ball
## there rather than cut it back. On since 2026-10-22; false is depth alone.
static var by_angle := true
## Up to `ANGLE_FROM` metres past halfway the depth curve; from there the
## better of it and `ANGLE_FLOOR` + `ANGLE_GAIN` x the posts' angle (radians)
## to `ANGLE_POW`.
const ANGLE_FROM := 15.0
const ANGLE_FLOOR := 0.07
const ANGLE_GAIN := 0.55
const ANGLE_POW := 1.3


## The worth of the ball at `point` for `team`, in goals.
static func worth_of(ctx: SimContext, team: int, point: Vector3) -> float:
	var x := point.x * ctx.pitch.attack_dir(team)
	if not by_angle or x < ANGLE_FROM:
		return worth_at(x)
	var goal := ctx.pitch.target_goal(team)
	var dx: float = maxf(absf(goal.x - point.x), 0.4)
	var half := ctx.pitch.goal_half_width
	var theta: float = absf(atan2(half - point.z, dx) - atan2(-half - point.z, dx))
	return maxf(worth_at(minf(x, ANGLE_FROM)), ANGLE_FLOOR + ANGLE_GAIN * pow(theta, ANGLE_POW))


## How far up the pitch a possession is worth more than at the back, for the
## match being played. See `TERRITORY` and `SimMatchConfig.urgency`.
static func territory(ctx: SimContext) -> float:
	return lerpf(TERRITORY, TERRITORY_URGENT, ctx.config.urgency())


## What having the ball at a point is worth to a team, in goal probability.
##
## `weight` is the plan's say in the tilt (`SimTactics.territory_weight`), passed
## only where a side prices its own ball: what the other side gets from a
## turnover is not a question about this side's plan.
static func possession_value(ctx: SimContext, team: int, point: Vector3, ablate: int = -1,
		weight: float = 1.0) -> float:
	if ablate == SimAblation.T_POSSESSION:
		return 0.0
	if measured:
		var mid := worth_at(0.0)
		if ablate == SimAblation.T_TERRITORY:
			return mid
		if ablate == SimAblation.T_TERRITORY_WEIGHT:
			weight = 1.0
		return maxf(mid + (worth_of(ctx, team, point) - mid) * weight, 0.0)
	var progress: float = clampf(
		point.x * ctx.pitch.attack_dir(team) / ctx.pitch.half_length, -1.0, 1.0)
	var tilt := 0.0 if ablate == SimAblation.T_TERRITORY else territory(ctx)
	if ablate != SimAblation.T_TERRITORY_WEIGHT:
		tilt *= weight
	return POSSESSION_VALUE * value_scale * (1.0 + tilt * progress)


## What a turnover costs beyond the ball, as a multiplier on every `loss`.
##
## Expected threat answers what the *ball* is worth where it was lost, and for a
## ball given away twenty metres from their goal the answer is nothing: the
## opposition have it beside their own corner flag, which is the worst place on the
## pitch to have it. Measured, the `loss` on a through ball came back at 0.0002.
## Ninety per cent of the time it is cut out and the model says that costs you
## approximately zero.
##
## Every footballer knows it does not. What it costs is not where the ball is, it
## is where *you* are: eight men committed, a back line on the halfway line, and
## fifty metres of grass behind it for them to run into. `TERRITORY` has this
## exactly backwards -- it says a possession won deep in one's own half is worth
## less than average, which is true of building through a set defence and false of
## breaking against a side that has just lost it in your box.
##
## So the turnover is priced off the shape rather than off the ball. The reference
## is the second-deepest outfielder, which is the defensive line -- the deepest is
## often a full-back who has not got back yet, and taking the minimum would let one
## slow man tell the whole team it was safe.
##
## It scales every option's loss alike and does its discriminating through
## `(1 - success)`: an option that comes off nine times in ten hardly feels it, and
## a one-in-ten ball played with the side committed is priced as what it is. That
## is the shape a risk term should have.
const EXPOSURE_MAX := 2.5
## Where the line has to get to before any of this bites, and where it saturates,
## as a fraction of the pitch's length from one's own goal.
##
## Fitted to what this engine's shapes actually do, having first been guessed at a
## quarter and two thirds -- which sounded like football and was inert, because the
## defensive line here averages 28% up the pitch and the term therefore averaged
## 1.16 and never varied. That is the failure mode of a constant chosen from a
## mental picture rather than from the engine, and it is why the mean is printed
## in `diagnose` beside the table it feeds.
const EXPOSURE_FROM := 0.22
const EXPOSURE_TO := 0.42

## What losing the ball *there* costs beyond the ball, as a multiplier on that
## candidate's `loss`. The per-candidate half of the turnover price, beside
## `turnover_exposure`, which is per tick and therefore the same for every option
## on the list.
##
## The football is the counterpress. A ball lost among your own shirts is
## challenged within a second and often won straight back; a ball lost where you
## have nobody hands the opponent a settled possession against a side that has to
## reorganise before it can press. The engine charged both the same: `loss` reads
## what the ball is worth to them at the point, `exposure` reads how high the
## line is, and neither can tell a square ball lost in a crowd of teammates from
## a forty-metre ball lost where no shirt can reach. What held the long ball back
## was `success` alone — the burst's own note calls this "a cost to the shape
## rather than to the ball's position", and declined to paper it over.
##
## So the question asked is the plain one: how long until somebody on the losing
## side can put a challenge back on the ball? `time_to_arrive` for the nearest
## outfielder, from position and velocity, the same model every race in the
## engine runs. Inside `RECOVER_FREE` the loss is the loss already priced;
## by `RECOVER_GONE` nobody can press and the turnover costs `STRETCH_MAX`
## times the ball.
##
## This is the counterweight `TERRITORY`'s note says it is missing, and the
## reason that constant had to stay small: territory is credited in metres, the
## ball that gains most of them is the long one, and until this existed nothing
## per candidate said what losing it stretched costs.
const STRETCH_MAX := 2.0
## Seconds to a challenge at the loss point. Below the first there is no extra
## charge; the second is a press that cannot happen. Both are checked against the
## engine rather than trusted: the mean and range are printed in `diagnose`
## beside the exposure line, because `EXPOSURE_FROM`'s own note records what a
## constant chosen from a mental picture does — it sits outside the range the
## engine reaches and never varies.
const RECOVER_FREE := 1.0
const RECOVER_GONE := 3.0


static func turnover_stretch(ctx: SimContext, team: int, point: Vector3) -> float:
	var best := INF
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if not p.on_pitch or p.is_keeper:
			continue
		var t := SimValueField.time_to_arrive(p, point, SimValueField.reaction_of(p))
		if t < best:
			best = t
	if is_inf(best):
		return 1.0
	var t: float = clampf((best - RECOVER_FREE) / maxf(RECOVER_GONE - RECOVER_FREE, 0.01), 0.0, 1.0)
	return lerpf(1.0, STRETCH_MAX, t)


## The applied value goes through here so the instrument counts the football and
## not the ablation pass's re-scores.
static func stretch_applied(ctx: SimContext, team: int, point: Vector3, ablate: int) -> float:
	if ablate == SimAblation.T_STRETCH:
		return 1.0
	var out := turnover_stretch(ctx, team, point)
	if ablate < 0:
		ctx.tallies.decision.stretch_sum += out
		ctx.tallies.decision.stretch_n += 1.0
		if out > ctx.tallies.decision.stretch_hi:
			ctx.tallies.decision.stretch_hi = out
	return out


## Cached per tick on the context (`SimContext.exposure`), because it is a fact
## about the shape rather than about any one candidate and `score_of` is called a
## dozen-odd times per decision.
static func turnover_exposure(ctx: SimContext, team: int) -> float:
	if ctx.exposure_tick != ctx.tick_index:
		ctx.exposure_tick = ctx.tick_index
		ctx.exposure[0] = _measure_exposure(ctx, 0)
		ctx.exposure[1] = _measure_exposure(ctx, 1)
	return ctx.exposure[team] if team == 0 or team == 1 else 1.0


static func _measure_exposure(ctx: SimContext, team: int) -> float:
	var dir := ctx.pitch.attack_dir(team)
	var own_goal := ctx.pitch.own_goal(team)
	var deepest := INF
	var line := INF
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if not p.on_pitch or p.is_keeper:
			continue
		var up := (p.pos.x - own_goal.x) * dir
		if up < deepest:
			line = deepest
			deepest = up
		elif up < line:
			line = up
	if is_inf(line):
		return 1.0
	var full: float = maxf(ctx.pitch.half_length * 2.0, 1.0)
	var t: float = clampf((line / full - EXPOSURE_FROM) / maxf(EXPOSURE_TO - EXPOSURE_FROM, 0.01), 0.0, 1.0)
	var out: float = lerpf(1.0, EXPOSURE_MAX, t)
	ctx.tallies.decision.exposure_sum += out
	ctx.tallies.decision.exposure_line += line / full
	ctx.tallies.decision.exposure_n += 1.0
	return out


## How long the man who laid it off stays a preferred option, in seconds, and
## what his return ball is worth over its map value while he does.
const GIVE_AND_GO_WINDOW := 1.4
const GIVE_AND_GO_BIAS := 1.45


## How long after winning the ball back the priority is still to secure it
## rather than to advance it, in seconds.
const REGAIN_WINDOW := 2.0


## How recently this player won the ball back, as 1 at the instant of the
## regain decaying to 0 across REGAIN_WINDOW.
##
## This exists alongside the challenge field rather than inside it because the
## two describe different things. The man who has just lost the ball is often
## momentarily still -- he is carrying a recovery penalty and a touch cooldown --
## so he registers as no threat at all, while the pocket the ball was won in is
## the most crowded place on the pitch and everyone in it is about to turn round.
## A regain is a fact about the situation, not about any one opponent.
##
## Without it the roles at a turnover simply swap: the winner carries the ball
## straight back into the man he took it from, gets challenged, and the pair of
## them trade it until somebody hoofs it.
static func regain_urgency(ctx: SimContext, player: SimPlayer) -> float:
	var elapsed := float(ctx.tick_index - player.regain_tick) / float(SimConsts.TICK_HZ)
	if elapsed < 0.0 or elapsed >= REGAIN_WINDOW:
		return 0.0
	return 1.0 - elapsed / REGAIN_WINDOW


## How much the ball forward is worth in the seconds after winning it back.
##
## `secure` in `SimPassOptions.add_passes` is the settled answer and it is the right one when
## the side that lost the ball is behind it: securing possession means finding a
## man. It is exactly wrong when they are not. A regain with their back line on
## the halfway line is the most dangerous ball in football, and the engine was
## lifting the square pass by seventy per cent and the ball in behind by nothing
## — a hundred and thirty-nine times in ten minutes, which is the most frequent
## trigger in the match wired against the attack.
##
## Whether the break is on is not a new measurement. It is `turnover_exposure`
## read from the other end: that function already prices what *we* lose by being
## stretched when we give it away, and a counter is the same fact from the side
## that just won it. Their line high, the break is on. Their line deep, it is
## not, and `secure` carries exactly as it did — which is why this cannot become
## a side that hits it long every time it wins a tackle in its own box.
static func break_on(ctx: SimContext, player: SimPlayer, regain: float) -> float:
	if regain <= 0.0:
		return 0.0
	var exposed := turnover_exposure(ctx, SimConsts.other_team(player.team))
	return regain * clampf((exposed - 1.0) / maxf(EXPOSURE_MAX - 1.0, 0.01), 0.0, 1.0)


## What a ball played forward on the break is multiplied by. Applied to the
## through ball and to a lofted ball that actually goes somewhere, never to the
## square one, which is what `secure` is for.
const BREAK_BIAS := 2.6


static func break_bias(ctx: SimContext, player: SimPlayer, regain: float) -> float:
	return lerpf(1.0, BREAK_BIAS, break_on(ctx, player, regain))
