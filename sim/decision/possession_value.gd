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
const POSSESSION_VALUE := 0.013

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


## How far up the pitch a possession is worth more than at the back, for the
## match being played. See `TERRITORY` and `SimMatchConfig.urgency`.
static func territory(ctx: SimContext) -> float:
	return lerpf(TERRITORY, TERRITORY_URGENT, ctx.config.urgency())


## What having the ball at a point is worth to a team, in goal probability.
static func possession_value(ctx: SimContext, team: int, point: Vector3, ablate: int = -1) -> float:
	if ablate == SimAblation.T_POSSESSION:
		return 0.0
	var progress: float = clampf(
		point.x * ctx.pitch.attack_dir(team) / ctx.pitch.half_length, -1.0, 1.0)
	var tilt := 0.0 if ablate == SimAblation.T_TERRITORY else territory(ctx)
	return POSSESSION_VALUE * (1.0 + tilt * progress)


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


## How much a teammate's committed offer bids up the pass that serves it.
##
## The receiver's half of the decision. An off-ball run is currently a thing a
## player does *at* the ball rather than a thing he asks for: he commits, he
## runs, and the man on the ball weighs him exactly as he would weigh anybody
## standing in the same place. So a run that is ignored costs nothing and
## teaches nobody anything, which is the same complaint PLAN.md §5.3 makes about
## a pattern that fires and never resolves.
##
## Sized by how much of a claim each offer is. Coming to meet the ball is an
## invitation; going past the last defender is a demand, and it is the one that
## expires -- he is either found or he is offside, back onside, or blown.
##
## Moving into space used to be third of the three at 1.08, on the reasoning that
## it is barely more than standing well. It was, when it was a six-metre shuffle.
## It is now a nine-metre run gaining seven up the pitch, and 1.08 against the
## length bias -- which is `1 / (1 + distance x 0.21)`, so 0.19 at twenty metres
## against 0.32 at ten -- charged him for the running. Measured, a committed offer
## of any kind held about 7% of the softmax weight, against the 6% an option
## nobody favours gets on a list of seventeen: the whole receiver's half of the
## decision was worth one percentage point.
##
## These are priors on a value the decision layer was going to use anyway
## (PLAN.md §5.1), not a rule that the ball goes to whoever shouted.
const CALL_SHOW := 1.15
const CALL_SPACE := 1.3
const CALL_BEHIND := 1.5
## The man attacking the cross, and the largest of them, because his run is the
## most specific claim on the pitch: he is not offering to receive it somewhere,
## he is going to one of the three places the ball is already being aimed at.
const CALL_BOX := 1.6

## How long the man who laid it off stays a preferred option, in seconds, and
## what his return ball is worth over its map value while he does.
const GIVE_AND_GO_WINDOW := 1.4
const GIVE_AND_GO_BIAS := 1.45

## Seconds of the receiver's onward carry that a pass is credited with.
##
## Expected threat is a single-step model: it answers what the grass under the
## ball is worth and cannot answer what the man arriving on it is about to do
## with it. Those differ most for exactly the pass worth playing -- a ball in
## behind is priced as a patch of turf near the corner of the box when what it
## actually is is a striker running at an unset defence with the goal in front
## of him. `SimPassModel.arrival_gain` gives him this long to carry it before anyone gets
## near, and credits the pass with the threat he builds, discounted by whether
## his side will still own the ball when he gets there.
##
## It is a second step and not a solution: a real answer needs the defence's
## orientation, which the engine does not model. Kept short for that reason.
const RECEIVER_CARRY_SECONDS := 0.9
## And how long he gets when there is nobody in front of him at all.
##
## The short window was charged to every arrival alike, which made it the wrong
## number twice over: generous for a man taking it in a crowded pocket, and absurd
## for a man through on goal, who is going to run at it until somebody makes him
## stop. Measured before this went in, a through ball's `gain` was 0.038 against
## 0.097 for the option that beat it — **the most dangerous ball in football
## scored below the average of what it lost to**, because the grass it lands on
## looks like any other grass that far out.
##
## Two and a half seconds is the honest length of an unopposed run at the ball's
## pace, and it is bounded by the distance to goal, so nothing here can price a
## carry through the net. `CLEAR_BODY` is what one man in the way is worth: two
## defenders between him and the goal and the window is back to about where it
## started.
const CLEAR_CARRY_SECONDS := 2.6
const CLEAR_BODY := 0.55
## Width of the corridor a man running at goal is judged to be running in. The
## same figure the shape uses for a channel, and wider than the shot-blocking
## lane on purpose: a defender two metres off the line of his run is in front of
## him, whatever the geometry says about the ball.
const CLEAR_LANE := 6.0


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
	if elapsed < 0.0 or elapsed >= SimDecision.REGAIN_WINDOW:
		return 0.0
	return 1.0 - elapsed / SimDecision.REGAIN_WINDOW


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


static func note_break(ctx: SimContext, on: float, exposed: float, secure: float, regain: float) -> void:
	ctx.tallies.decision.break_decisions += 1.0
	if regain <= 0.0:
		return
	if ctx.tallies.decision.break_hist.size() != SimPassOptions.BREAK_BUCKETS.size() + 1:
		ctx.tallies.decision.break_hist.resize(SimPassOptions.BREAK_BUCKETS.size() + 1)
	ctx.tallies.decision.break_in_window += 1.0
	ctx.tallies.decision.break_on_sum += on
	ctx.tallies.decision.break_exposed_sum += exposed
	ctx.tallies.decision.break_secure_sum += secure
	var b := 0
	while b < SimPassOptions.BREAK_BUCKETS.size() and on >= float(SimPassOptions.BREAK_BUCKETS[b]):
		b += 1
	ctx.tallies.decision.break_hist[b] += 1


## What a ball played forward on the break is multiplied by. Applied to the
## through ball and to a lofted ball that actually goes somewhere, never to the
## square one, which is what `secure` is for.
const BREAK_BIAS := 2.6


static func break_bias(ctx: SimContext, player: SimPlayer, regain: float) -> float:
	return lerpf(1.0, BREAK_BIAS, break_on(ctx, player, regain))
