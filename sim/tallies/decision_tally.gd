class_name SimDecisionTally
extends RefCounted
## Whole-match tallies of the decision module. See `SimTallies`.

## Which gate refused a ball in behind to a man who was actually making the run.
##
## Link 4 of the chain, asked of the one act the whole counter is built around.
## `Chains` says a runner in behind exists in 449 decisions over five seeds and a
## through ball is offered in 214 of them, and no instrument could say what
## happened to the other 235. A gate upstream of every value knob is the thing
## this project has been caught by twice — the cross that was never a candidate,
## and the run that was scored and never committed — so it is counted before
## anything downstream of it is touched.
##
## The order is the order the gates are applied in, and each runner is filed under
## the first one he fails. `not on his list` is `shortlist`, which keeps six of
## ten; the rest are the conditions on the candidate itself.
enum { BEHIND_UNSEEN, BEHIND_FAR, BEHIND_STILL, BEHIND_ROLE, BEHIND_SHORT, BEHIND_REACH, BEHIND_OFFERED }
const BEHIND_GATES := [
	"not on his list", "over 45 m away", "not moving forward yet", "not a runner",
	"not in behind anybody", "out of striking range", "offered",
]

## What `break_on` and the two multipliers hanging off it actually came out at,
## over the decisions where a pass was generated at all.
##
## `--ablate` reports `break_bias` applying to 5% of decisions and flipping none
## of them, and that is a statement about the whole match: it cannot say whether
## the counter is judged to be off because the window is closed or because the
## side that lost it was never up the pitch. So the population here is the
## decision, split at the window, and the distribution is of the number the two
## constants are multiplied through — not of the constants, which are known.
##
## The same one-way contract as every other tally in this file: written as the
## engine passes, never read back by it.
const BREAK_BUCKETS := [0.05, 0.25, 0.50, 0.75]

## Which term an option that was on the list lost on.
##
## `received` in the off-ball table says a run was not found. It cannot say
## whether the ball to it scored badly or scored perfectly well and was beaten by
## something better, and those want opposite fixes -- one is the pass model, the
## other is the rest of the list. Guessing between them is how two changes went in
## backwards in one afternoon.
##
## So: on every decision, the best-scoring candidate of each kind is compared with
## the one actually played, and the four numbers the score is made of are summed
## for both sides. The averages come out as "a through ball, when it was the best
## of its kind and lost, had a success of 0.24 against the played option's 0.58" --
## which names the term without anybody having to reason about the softmax.
##
## Counted rather than logged, and for the same reason as `SimOffBall`'s tallies:
## a decision happens several times a second, `SimTelemetry.canonical_text` is
## hashed by the golden replay test, and a diagnostic has no business moving a
## digest. Nothing in `sim/` reads it back and it never touches `ctx.rng`.
const LOST_N := 0
const LOST_SUCCESS := 1
const LOST_GAIN := 2
const LOST_LOSS := 3
const LOST_BIAS := 4
const LOST_SCORE := 5
const WON_SUCCESS := 6
const WON_GAIN := 7
const WON_LOSS := 8
const WON_BIAS := 9
const WON_SCORE := 10
## And the five factors the losing candidate's `success` is a product of, for the
## pass kinds. A success of 0.05 can be one factor at 0.05 or three at 0.4, and
## those are unrelated faults in unrelated code, so the product on its own sends
## you looking in the wrong place.
const LOST_SPACE := 11
const LOST_IN_TIME := 12
const LOST_LANE := 13
const LOST_CONTROL := 14
const LOST_STRUCK := 15
## And the same model's claim about the balls it *played*, which is the only
## thing that can calibrate it.
##
## `LOST_SUCCESS` is the best rejected candidate of its kind and `completed` in
## the diagnostics is what the played ones did, so the two sit in one table and
## are not comparable: selection puts the second above the first by however much
## that kind is selected, and a kind that loses fourteen times for every one it
## plays is selected hard. A through ball reading 0.12 against 56% completed was
## either a model that is wrong by a factor of five or a model that is right and
## picking well, and nothing in the project could tell those apart.
##
## `PLAYED_MODEL` is the same number for the same balls: the product of the five
## factors, for the candidate that got played, averaged over the ones that did.
## Against the completion rate of that same population it is a calibration and
## not an insinuation. It is the product rather than `success` because the
## offside discount is a penalty on the choice and not a claim about the ball.
## The same five factors again, for the played ball, because a calibration gap is
## a product and a product names nothing.
const PLAYED_N := 16
const PLAYED_MODEL := 17
const PLAYED_SPACE := 18
const PLAYED_IN_TIME := 19
const PLAYED_LANE := 20
const PLAYED_CONTROL := 21
const PLAYED_STRUCK := 22
const LOST_STRIDE := 23

## Generated against chosen, for the acts that exist and almost never happen.
##
## `The small acts` counts what got played: `chips 0`, `cuts tried 5, beat his man
## 0`. A zero there has two causes that want opposite fixes -- the act was never a
## candidate, or it was a candidate every time and lost the softmax -- and this
## project has been caught by the first four times. One tally, so the next zero is
## answered by reading a line rather than by adding an instrument.
##
## Indexed by `RARE_ACTS`. One-way, like every tally here.
const RARE_ACTS := ["chip", "round him", "dummy", "cut back", "open it", "bend it", "trivela", "feint"]
const RARE_CHIP := 0
const RARE_ROUND := 1
const RARE_DUMMY := 2
const RARE_PULLBACK := 3
const RARE_OPENING := 4
const RARE_BEND := 5
const RARE_TRIVELA := 6
const RARE_FEINT := 7


## Per action kind, the candidates that lost the softmax against the one played:
## `LOST_STRIDE` slots a kind, named by the `LOST_*`, `WON_*` and
## `PLAYED_*` constants there. Read through `lost_at`.
var lost := PackedFloat32Array()

## Per pass kind and bucket: how many balls, what the model said, how many arrived.
var calib := PackedFloat32Array()

## And per pass kind and outcome (0 given away, 1 arrived): a count and the
## factors summed.
##
## Per kind, because the kinds are two different models sharing a table and a
## factor can be a constant in one and the whole story in the other. Pooled, the
## ground pass is three quarters of every played ball and the aerial branch cannot
## be seen at all.
var calib_parts := PackedFloat32Array()

## Every played ball's factors and whether it arrived, one row each, while
## `calib_logging` is on.
var calib_log: Array = []

## And every pass claim as it is made, `[passer, action, target, point]`, so a
## probe can look at the world the moment the ball was chosen. Same switch.
var calib_claims: Array = []

## What the model claimed about the ball a man has in flight, kept until it
## resolves. One entry per player, because a man has one ball in flight at a time
## -- so the claim and the outcome are the same ball, and not a join by order that
## an unresolved pass would shift onto somebody else's.
var in_flight := PackedFloat32Array()
var in_flight_kind := PackedInt32Array()
var in_flight_action := PackedInt32Array()

## Generated against chosen for the rare acts, indexed by `RARE_ACTS`,
## which says why they are counted.
var rare_offered := PackedInt32Array()
var rare_played := PackedInt32Array()

## Per team and action kind (`team * Action.size() + kind`): decisions with
## the kind on the list, decisions that played it, and, over the ones it was
## on the list and lost, its best candidate's success and the played one's.
## Link 4 of the chain for one side, which a scenario reads per trial
## (`SimScenario.Check.acts`): a mechanism check at 0% is either an act never
## generated or one generated and beaten, and the two want opposite fixes.
var kind_listed := PackedInt32Array()
var kind_played := PackedInt32Array()
var kind_lost_success := PackedFloat32Array()
var kind_won_success := PackedFloat32Array()

## Teammates refused a place on the list because the passer could not see them.
var unseen := 0
var shortlisted := 0

## And refused for the other reason: the list is `MAX_PASS_TARGETS` long. Counted
## because a cap that never binds and a cap that throws away half the team look
## identical from outside, and the answer decides whether the number is worth
## paying for. `dropped` excludes the men the guarantees below put back.
var lists := 0
var lists_capped := 0
var dropped := 0

## Which test the feint failed, per decision it was asked on, indexed by
## `SimCarryOptions.FEINT_GATES`.
var feint_gate := PackedInt32Array()

## Tallies for the mechanics that leave no event of their own. One-way, reset
## from `reset()` like everything else static here.
var tally_set := 0
var tally_dummy := 0

## The planted foot: wind-ups begun, strikes rushed by a challenge inside
## them, and wind-ups cancelled -- the ball taken, or the body thrown. Of the
## cancelled, those lost at the strike tick with the ball off the arc his leg
## reaches (`SimExecution.strike_in_reach`).
var tally_windup := 0
var tally_rushed := 0
var tally_cancelled := 0
var tally_out_of_reach := 0
var tally_shield := 0
var tally_feint := 0
var tally_beat := 0
var tally_beat_foul := 0

## What the stretch multiplier actually came out at over the match, like
## `exposure_sum` above and for the same reason.
var stretch_sum := 0.0
var stretch_n := 0.0
var stretch_hi := 0.0

## What the exposure multiplier actually came out at over the match, so a constant
## chosen for a range the engine never reaches shows up as one. Summed once per
## tick per team, alongside where the line was that made it.
var exposure_sum := 0.0
var exposure_line := 0.0
var exposure_n := 0.0

## The break after a regain, as the note above `BREAK_BUCKETS`
## describes: decisions, those inside the window, the sums of the three terms,
## and a histogram over the buckets.
var break_decisions := 0.0
var break_in_window := 0.0
var break_on_sum := 0.0
var break_exposed_sum := 0.0
var break_secure_sum := 0.0
var break_hist := PackedInt32Array()

## Which gate refused a man running in behind, indexed by
## `BEHIND_GATES`.
var behind_gate := PackedFloat32Array()

## The same tally again, committed runners only. The full population answers for
## generation; this one answers for the serve -- the man who has set off is who
## stage 2 of the order is about, and the shares above drown him twenty to one.
var behind_gate_run := PackedFloat32Array()

## The distance of the ball the range gate refused, so "out of striking range"
## names a length and not just a share.
var behind_reach_sum := 0.0
var behind_reach_n := 0


func _init() -> void:
	feint_gate.resize(SimCarryOptions.FEINT_GATES.size())
	rare_offered.resize(RARE_ACTS.size())
	rare_played.resize(RARE_ACTS.size())
	lost.resize(SimDecision.Action.size() * LOST_STRIDE)
	kind_listed.resize(2 * SimDecision.Action.size())
	kind_played.resize(2 * SimDecision.Action.size())
	kind_lost_success.resize(2 * SimDecision.Action.size())
	kind_won_success.resize(2 * SimDecision.Action.size())
	break_hist.resize(BREAK_BUCKETS.size() + 1)
	behind_gate.resize(BEHIND_GATES.size())
	behind_gate_run.resize(BEHIND_GATES.size())
	calib.resize(SimDecision.Action.size() * (CALIB_BUCKETS.size() + 1) * CAL_SLOTS)
	calib_parts.resize(SimDecision.Action.size() * CALIB_KIND_STRIDE)


## One slot of the tally, for the diagnostics to read.
func lost_at(kind: int, slot: int) -> float:
	var i := kind * LOST_STRIDE + slot
	return lost[i] if i >= 0 and i < lost.size() else 0.0


## One bucket of one kind, for the diagnostics to read.
func calib_at(kind: int, bucket: int, slot: int) -> float:
	var i := (kind * (CALIB_BUCKETS.size() + 1) + bucket) * CAL_SLOTS + slot
	return calib[i] if i >= 0 and i < calib.size() else 0.0


## And one factor of one kind, on the balls that arrived or the ones that did not.
## `slot` is -1 for the count and a `PART_*` otherwise.
func calib_part_at(kind: int, arrived: bool, slot: int) -> float:
	var i := kind * CALIB_KIND_STRIDE + (1 if arrived else 0) * CALIB_PART_STRIDE + slot + 1
	return calib_parts[i] if i >= 0 and i < calib_parts.size() else 0.0


## Scratch for the tally: the best-scoring candidate of each kind this decision.
var _best_of_kind := PackedInt32Array()

## --- The model against what became of the ball ------------------------------
##
## `PLAYED_MODEL` beside `completed` says the model is out by a factor and stops
## there. It is a mean against a mean, so it cannot say whether the factor is one
## term charging for something that never happens or every term being a little
## strict, and those are different repairs in different functions.
##
## What separates them is the same balls resolved one at a time. A factor that is
## a probability of something the match can actually do is *higher on the balls
## that arrived than on the ones that did not*; a factor that is a flat discount
## on a thing nothing resolves reads the same on both, and its whole contribution
## is a constant the model is wrong by.
##
## Buckets of the product carry the other half: a model that is strict but ordered
## rises across them, and one that is not ordered at all is not a model.
const CALIB_BUCKETS := [0.25, 0.40, 0.55, 0.70, 0.85]
const CAL_N := 0
const CAL_SAID := 1
const CAL_OK := 2
const CAL_SLOTS := 3
## Every played ball's factors and whether it arrived, for a probe that wants
## them one at a time. Off unless asked; nothing in `sim/` reads it.
static var calib_logging := false
const CALIB_PART_STRIDE := SimDecision.PARTS + 1
const CALIB_KIND_STRIDE := 2 * CALIB_PART_STRIDE


## Files every kind that was on the list and did not get played, against the one
## that did.
func record_choice(passer: int, team: int, chosen: int) -> void:
	if _best_of_kind.size() != SimDecision.Action.size():
		_best_of_kind.resize(SimDecision.Action.size())
	for k in SimDecision.Action.size():
		_best_of_kind[k] = -1
	for i in SimDecision.candidates.size():
		var kind := int(SimDecision.candidates[i]["action"])
		var at: int = _best_of_kind[kind]
		if at < 0 or float(SimDecision.candidates[i]["score"]) > float(SimDecision.candidates[at]["score"]):
			_best_of_kind[kind] = i
	var won: Dictionary = SimDecision.candidates[chosen]
	var won_kind := int(won["action"])
	var side := team * SimDecision.Action.size()
	kind_played[side + won_kind] += 1
	for k in SimDecision.Action.size():
		var best: int = _best_of_kind[k]
		if best < 0:
			continue
		kind_listed[side + k] += 1
		if k != won_kind:
			kind_lost_success[side + k] += float(SimDecision.candidates[best].get("success", 0.0))
			kind_won_success[side + k] += float(won.get("success", 0.0))
	_note_in_flight(passer, won_kind, chosen)
	if SimDecision.is_pass(won_kind):
		var won_at := chosen * SimDecision.PARTS
		if won_at + SimDecision.PARTS <= SimDecision.cand_parts.size():
			var model := 1.0
			for k in SimDecision.PARTS:
				model *= SimDecision.cand_parts[won_at + k]
			var won_base := won_kind * LOST_STRIDE
			lost[won_base + PLAYED_N] += 1.0
			lost[won_base + PLAYED_MODEL] += model
			lost[won_base + PLAYED_SPACE] += SimDecision.cand_parts[won_at + SimDecision.PART_SPACE]
			lost[won_base + PLAYED_IN_TIME] += SimDecision.cand_parts[won_at + SimDecision.PART_IN_TIME]
			lost[won_base + PLAYED_LANE] += SimDecision.cand_parts[won_at + SimDecision.PART_LANE]
			lost[won_base + PLAYED_CONTROL] += SimDecision.cand_parts[won_at + SimDecision.PART_CONTROL]
			lost[won_base + PLAYED_STRUCK] += SimDecision.cand_parts[won_at + SimDecision.PART_STRUCK]
	for k in SimDecision.Action.size():
		var i: int = _best_of_kind[k]
		if i < 0 or i == chosen:
			continue
		var c: Dictionary = SimDecision.candidates[i]
		var base := k * LOST_STRIDE
		lost[base + LOST_N] += 1.0
		lost[base + LOST_SUCCESS] += float(c.get("success", 0.0))
		lost[base + LOST_GAIN] += float(c.get("gain", 0.0))
		lost[base + LOST_LOSS] += float(c.get("loss", 0.0))
		lost[base + LOST_BIAS] += float(c.get("bias", 1.0))
		lost[base + LOST_SCORE] += float(c.get("score", 0.0))
		lost[base + WON_SUCCESS] += float(won.get("success", 0.0))
		lost[base + WON_GAIN] += float(won.get("gain", 0.0))
		lost[base + WON_LOSS] += float(won.get("loss", 0.0))
		lost[base + WON_BIAS] += float(won.get("bias", 1.0))
		lost[base + WON_SCORE] += float(won.get("score", 0.0))
		if SimDecision.is_pass(k):
			var at := i * SimDecision.PARTS
			if at + SimDecision.PARTS <= SimDecision.cand_parts.size():
				lost[base + LOST_SPACE] += SimDecision.cand_parts[at + SimDecision.PART_SPACE]
				lost[base + LOST_IN_TIME] += SimDecision.cand_parts[at + SimDecision.PART_IN_TIME]
				lost[base + LOST_LANE] += SimDecision.cand_parts[at + SimDecision.PART_LANE]
				lost[base + LOST_CONTROL] += SimDecision.cand_parts[at + SimDecision.PART_CONTROL]
				lost[base + LOST_STRUCK] += SimDecision.cand_parts[at + SimDecision.PART_STRUCK]


## The touch each pass action is struck as, so a claim made about a candidate can
## be matched to the ball that resolves. One map, because two would drift.
const PASS_TOUCH := {
	SimDecision.Action.GROUND_PASS: SimTelemetry.Touch.GROUND_PASS,
	SimDecision.Action.LOFTED_PASS: SimTelemetry.Touch.LOFTED_PASS,
	SimDecision.Action.THROUGH_BALL: SimTelemetry.Touch.THROUGH_BALL,
	SimDecision.Action.CROSS: SimTelemetry.Touch.CROSS,
}


## Files what the model said about the ball this man is about to strike, and
## clears the slot for anything that is not a pass, so a claim can never outlive
## the decision that made it.
func _note_in_flight(passer: int, action: int, chosen: int) -> void:
	if passer < 0:
		return
	if in_flight_kind.size() <= passer:
		in_flight_kind.resize(passer + 1)
		in_flight_action.resize(passer + 1)
		in_flight.resize((passer + 1) * SimDecision.PARTS)
	var at := chosen * SimDecision.PARTS
	if not SimDecision.is_pass(action) or at + SimDecision.PARTS > SimDecision.cand_parts.size():
		in_flight_kind[passer] = -1
		return
	in_flight_kind[passer] = int(PASS_TOUCH.get(action, -1))
	in_flight_action[passer] = action
	if calib_logging:
		# The whole candidate, its factors, and whether a probe forced it
		# (`SimDecision.debug_explore_pass`), for the probes that read claims.
		calib_claims.append([passer, action, int(SimDecision.candidates[chosen].get("target", -1)),
			SimDecision.candidates[chosen].get("point", Vector3.ZERO),
			SimDecision.candidates[chosen].duplicate(),
			SimDecision.cand_parts.slice(at, at + SimDecision.PARTS),
			SimDecision.debug_explored, SimDecision.debug_pick_share])
	for k in SimDecision.PARTS:
		in_flight[passer * SimDecision.PARTS + k] = SimDecision.cand_parts[at + k]


## And what became of it, from wherever the pass resolves. `touch` is checked
## against the claim so a restart -- a throw-in is a pass kind and never came out
## of a decision -- cannot be filed against the last ball this man played.
func note_pass_outcome(passer: int, touch: int, ok: bool) -> void:
	if passer < 0 or passer >= in_flight_kind.size():
		return
	if in_flight_kind[passer] != touch or touch < 0:
		return
	var action := in_flight_action[passer]
	in_flight_kind[passer] = -1
	var model := 1.0
	for k in SimDecision.PARTS:
		model *= in_flight[passer * SimDecision.PARTS + k]
	var b := 0
	while b < CALIB_BUCKETS.size() and model >= float(CALIB_BUCKETS[b]):
		b += 1
	var base := (action * (CALIB_BUCKETS.size() + 1) + b) * CAL_SLOTS
	calib[base + CAL_N] += 1.0
	calib[base + CAL_SAID] += model
	if ok:
		calib[base + CAL_OK] += 1.0
	if calib_logging:
		var row := [action, ok]
		for k in SimDecision.PARTS:
			row.append(in_flight[passer * SimDecision.PARTS + k])
		calib_log.append(row)
	var side := action * CALIB_KIND_STRIDE + (1 if ok else 0) * CALIB_PART_STRIDE
	calib_parts[side] += 1.0
	for k in SimDecision.PARTS:
		calib_parts[side + 1 + k] += in_flight[passer * SimDecision.PARTS + k]


func note_shortlist_unseen() -> void:
	unseen += 1


func note_rare(which: int, played: bool) -> void:
	if rare_offered.size() != RARE_ACTS.size():
		rare_offered.resize(RARE_ACTS.size())
		rare_played.resize(RARE_ACTS.size())
	rare_offered[which] += 1
	if played:
		rare_played[which] += 1


## Per player, for the decision being built. -1 is a man who is not making the run
## and is therefore not part of the population at all.
var _behind_state := PackedInt32Array()
var _behind_running := PackedInt32Array()
## Per player, the last gate his ball in behind reached in the decision just
## built, whether or not he is in the population above; -1 is never reached.
## For an instrument asking about one man (`tools/_moments.gd --one-twos`).
var last_behind_gate := PackedInt32Array()


## Opens the population for one decision: every teammate who could be played in
## behind, filed as unseen until the pass loop reaches him.
##
## **The population has to be wider than the gates it measures, and it was not.**
## It opened on `is_running_in_behind`, which is a *committed* run — and a
## committed man passes `moving_on` by construction, so `not moving forward yet`
## could never fire, and the whole projected branch of the candidate was invisible
## to the one instrument built to explain a missing ball in behind. That branch is
## the one this thread found aiming a flat 12.6 m ahead of a man whatever he was
## doing: broken, and unmeasurable, in the same place.
##
## So it opens on football instead of on a flag: an outfield teammate ahead of the
## ball is a man who could be played in behind, whatever the off-ball layer has
## decided about him. A committed runner joins whatever his position, because a run
## can begin from level with the ball. `not a runner` is the big bucket that
## results and that is the honest answer for most of them — a full-back ahead of
## the ball is not who a through ball is for, and the gates are ordered so the
## interesting ones still read underneath it.
func open_behind_gates(ctx: SimContext, player: SimPlayer) -> void:
	if _behind_state.size() != ctx.players.size():
		_behind_state.resize(ctx.players.size())
		_behind_running.resize(ctx.players.size())
	if behind_gate.size() != BEHIND_GATES.size():
		behind_gate.resize(BEHIND_GATES.size())
	if behind_gate_run.size() != BEHIND_GATES.size():
		behind_gate_run.resize(BEHIND_GATES.size())
	if last_behind_gate.size() != ctx.players.size():
		last_behind_gate.resize(ctx.players.size())
	last_behind_gate.fill(-1)
	for i in _behind_state.size():
		_behind_state[i] = -1
		_behind_running[i] = 0
	var dir := ctx.pitch.attack_dir(player.team)
	for mate_id in ctx.teammate_ids(player.team):
		if mate_id == player.id:
			continue
		var mate := ctx.players[mate_id]
		if mate.is_keeper:
			continue
		var ahead := (mate.pos.x - ctx.ball.pos.x) * dir > 0.0
		if ahead or SimOffBall.is_running_in_behind(ctx, mate):
			_behind_state[mate_id] = BEHIND_UNSEEN
			if SimOffBall.is_running_in_behind(ctx, mate):
				_behind_running[mate_id] = 1


func note_behind_gate(mate_id: int, gate: int) -> void:
	if mate_id >= 0 and mate_id < last_behind_gate.size():
		last_behind_gate[mate_id] = gate
	if mate_id >= 0 and mate_id < _behind_state.size() and _behind_state[mate_id] >= 0:
		_behind_state[mate_id] = gate


## And files them, once the whole shortlist has been walked.
func close_behind_gates() -> void:
	for i in _behind_state.size():
		if _behind_state[i] >= 0:
			behind_gate[_behind_state[i]] += 1.0
			if i < _behind_running.size() and _behind_running[i] == 1:
				behind_gate_run[_behind_state[i]] += 1.0
			_behind_state[i] = -1


func note_break(on: float, exposed: float, secure: float, regain: float) -> void:
	break_decisions += 1.0
	if regain <= 0.0:
		return
	if break_hist.size() != BREAK_BUCKETS.size() + 1:
		break_hist.resize(BREAK_BUCKETS.size() + 1)
	break_in_window += 1.0
	break_on_sum += on
	break_exposed_sum += exposed
	break_secure_sum += secure
	var b := 0
	while b < BREAK_BUCKETS.size() and on >= float(BREAK_BUCKETS[b]):
		b += 1
	break_hist[b] += 1
