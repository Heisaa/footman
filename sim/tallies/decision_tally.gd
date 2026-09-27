class_name SimDecisionTally
extends RefCounted
## Whole-match tallies of the decision module. See `SimTallies`.

## Per action kind, the candidates that lost the softmax against the one played:
## `SimDecision.LOST_STRIDE` slots a kind, named by the `LOST_*`, `WON_*` and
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
## `SimDecision.calib_logging` is on.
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

## Generated against chosen for the rare acts, indexed by `SimDecision.RARE_ACTS`,
## which says why they are counted.
var rare_offered := PackedInt32Array()
var rare_played := PackedInt32Array()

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
## them, and wind-ups cancelled -- the ball taken, or the body thrown.
var tally_windup := 0
var tally_rushed := 0
var tally_cancelled := 0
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

## The break after a regain, as the note above `SimPassOptions.BREAK_BUCKETS`
## describes: decisions, those inside the window, the sums of the three terms,
## and a histogram over the buckets.
var break_decisions := 0.0
var break_in_window := 0.0
var break_on_sum := 0.0
var break_exposed_sum := 0.0
var break_secure_sum := 0.0
var break_hist := PackedInt32Array()

## Which gate refused a man running in behind, indexed by
## `SimPassOptions.BEHIND_GATES`.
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
	rare_offered.resize(SimDecision.RARE_ACTS.size())
	rare_played.resize(SimDecision.RARE_ACTS.size())
	lost.resize(SimDecision.Action.size() * SimDecision.LOST_STRIDE)
	break_hist.resize(SimPassOptions.BREAK_BUCKETS.size() + 1)
	behind_gate.resize(SimPassOptions.BEHIND_GATES.size())
	behind_gate_run.resize(SimPassOptions.BEHIND_GATES.size())
	calib.resize(SimDecision.Action.size() * (SimDecision.CALIB_BUCKETS.size() + 1) * SimDecision.CAL_SLOTS)
	calib_parts.resize(SimDecision.Action.size() * SimDecision.CALIB_KIND_STRIDE)


## One slot of the tally, for the diagnostics to read.
func lost_at(kind: int, slot: int) -> float:
	var i := kind * SimDecision.LOST_STRIDE + slot
	return lost[i] if i >= 0 and i < lost.size() else 0.0


## One bucket of one kind, for the diagnostics to read.
func calib_at(kind: int, bucket: int, slot: int) -> float:
	var i := (kind * (SimDecision.CALIB_BUCKETS.size() + 1) + bucket) * SimDecision.CAL_SLOTS + slot
	return calib[i] if i >= 0 and i < calib.size() else 0.0


## And one factor of one kind, on the balls that arrived or the ones that did not.
## `slot` is -1 for the count and a `PART_*` otherwise.
func calib_part_at(kind: int, arrived: bool, slot: int) -> float:
	var i := kind * SimDecision.CALIB_KIND_STRIDE + (1 if arrived else 0) * SimDecision.CALIB_PART_STRIDE + slot + 1
	return calib_parts[i] if i >= 0 and i < calib_parts.size() else 0.0
