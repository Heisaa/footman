class_name SimOffBallTally
extends RefCounted
## Whole-match tallies of the off-ball module. See `SimTallies`.

## Per kind: n, success, gain, loss, bias, the gap to the winning score, the four
## parts of success, how far the receiver was from the point, and how near his
## closest opponent stood.
const PRICED_COLS := 12

## Per-match tallies by kind: how many of each were made, how many ended with
## the ball at that player's feet, and how far he ran to offer.
##
## Counted rather than logged. An intent is taken several times a second across
## a team, so putting each one in the event log would bury everything else in
## it -- but a run nobody ever judges is a run nobody can learn anything from
## (PLAN.md §5.3 makes the same argument about patterns), and "space: 88 taken,
## 11% found" is the whole answer to whether this layer is doing its job.
var made := PackedInt32Array()
var received := PackedInt32Array()
var cut_short := PackedInt32Array()
var travel := PackedFloat32Array()

## Net ground gained up the pitch by every offer of each kind. A layer meant to
## make a team available that quietly walks it backwards would show up here and
## nowhere else.
var forward := PackedFloat32Array()

## The receiver's half of the decision, which `received` cannot see.
##
## "Space: 374 taken, 2% received" is two completely different faults wearing the
## same number, and they want opposite fixes. Either the man on the ball never had
## this run on his list at all -- `SimPassOptions.shortlist` keeps six of ten teammates and ranks
## them by the expected threat of the grass each is standing on, which for a man
## mid-run is the grass he is leaving -- or it was on the list every time and lost,
## in which case the run is fine and what is wrong is what the pass is worth.
##
## `offered` counts the runs that were a scored pass candidate at least once
## before they expired. `weight` sums the largest share of the softmax the run's
## own ball ever held, so `weight / made` is what an average offer was actually
## worth to the man who could have played it.
var offered := PackedInt32Array()
var weight := PackedFloat32Array()

## Runs that ended because the possession ended in a shot. Split out of
## `cut_short`, which was counting them as failures. See `SimOffBall.expire`.
var shot := PackedInt32Array()

## Which of the six ideas a man off the ball actually gets to have.
##
## Everything above counts runs that were *taken*: 35 in behind and 6 into the box
## in a match against 487 into space. That number cannot say which of three
## different things went wrong, and they want three different fixes — the option
## was never a candidate on the grass he was standing on, or it was a candidate
## and lost the softmax, or it won the softmax and was then refused by `QUOTA`
## because two men were already running. The last of those is silent: `_consider`
## files a pick and `SimOffBall.assign` drops it without anything being recorded.
##
## So, per kind, over every man considered on every assignment tick: how often the
## option existed at all, the share of the softmax it held while it did, how often
## it won, and how often winning was not enough.
##
## The same one-way contract as every other tally here — written as the engine
## picks, never read back, and it never touches `ctx.rng`.
var chose_seen := PackedInt32Array()
var chose_share := PackedFloat32Array()
var chose_won := PackedInt32Array()
var chose_blocked := PackedInt32Array()
var chose_men := 0

## The first test of the off-ball gate each man failed, per run, indexed by
## `BEHIND_WHY`, `BOX_WHY` and `WIDE_WHY`.
var behind_why := PackedInt32Array()
var box_why := PackedInt32Array()
var wide_why := PackedInt32Array()

## Box runs by the point taken, indexed by `BOX_TARGETS`.
var box_target := PackedInt32Array()

## Box runs holding against attacking the cross, indexed by
## `BOX_EASE_NAMES`, which says why.
var box_ease := PackedInt32Array()

## The same two halves for the show and the drift, indexed by
## `MEET_EASE_NAMES`.
var meet_ease := PackedInt32Array()

## Drifts abandoned for a run, by the kind that was given up. A man mid-drift can
## change his mind and nothing else can, so this is the whole population of it --
## and zero here means the mechanic is dead rather than quiet.
var switched := PackedInt32Array()

## The same question asked of the two seconds after a regain, which is the only
## window three separate mechanics fire in.
##
## Everything above answers over a match, and a match is the wrong population for
## this. `break_bias`, `BREAK_RUN` and `secure` all live inside
## `SimPossessionValue.REGAIN_WINDOW`, and "the counter is not on" has three causes that
## produce one number between them: nobody on the winning side is *eligible* to
## run, or they are eligible and the run scores badly, or they run and the man on
## the ball never picks them. They are fixed in three different files.
##
## So this is the eligibility gate in `SimOffBall.assign`, counted rather than reasoned
## about: for every man on the side in possession, the first of the gate's own
## tests he fails. `resting` is the one to read first, and it is indexed by the
## kind he is resting *from*, because `REST_SECONDS` charges 10 s for a run in
## behind and possession here changes every few seconds.
##
## Every count is a pair: `[0]` is the rest of the match and `[1]` is the window.
## A row on its own says nothing — two men of nine resting is only a tax on the
## counter if the same row reads lower when the counter is not on.
var regain_passes := PackedInt32Array()
var regain_men := PackedInt32Array()
var regain_live := PackedInt32Array()
var regain_resting := PackedInt32Array()
var regain_rest_left := PackedFloat32Array()
var regain_far := PackedInt32Array()
var regain_held := PackedInt32Array()
var regain_considered := PackedInt32Array()

## How much of its window a run had served when a turnover ended it, by kind, and
## how many of them there were.
##
## The quantity the fix in `SimOffBall.expire` would scale the rest by, measured before it
## is applied: a man charged 10 s for a run he made a fifth of is a man the engine
## has taken off the pitch for the next ten seconds on the strength of half a
## stride.
var cut_served := PackedFloat32Array()
var cut_n := PackedInt32Array()

## And what became of the runs that did begin inside the window: the same
## offered / best w / received split, over the offers that were made when the
## counter was on rather than over all of them.
var born := PackedInt32Array()
var born_offered := PackedInt32Array()
var born_weight := PackedFloat32Array()
var born_received := PackedInt32Array()

## The live half of those two, per player, reset at `_commit` and folded in at
## `SimOffBall.expire`.
var live_offered := PackedInt32Array()
var live_best_weight := PackedFloat32Array()

## Which kind each man is serving his rest for, and whether the run he is on now
## was begun inside a regain window. Both are for the tallies above and nothing
## in the football reads them.
var rest_kind := PackedInt32Array()
var live_born := PackedInt32Array()

## What the ball to each kind of offer was priced at, `PRICED_COLS`
## columns a kind, filled by `note_offer`.
var priced := PackedFloat32Array()

## Where the generated run points land against the line's defenders: lateral
## distance to the nearest of them, generated points only. The channel aim
## exists to move this mean; read it before arguing about the serve gates.
var behind_gap_sum := 0.0
var behind_gap_n := 0


func _init() -> void:
	start(0)


## The same two halves for the show and the drift, counted for the same reason.
const MEET_EASE_NAMES := ["holding", "meeting the ball"]


## And whether he is holding short of it or attacking it, which is `BOX_EASE`
## against `BOX_EASE_CROSS`. Counted because both halves of this timing have now
## been dead once each -- the ease unreachable behind the onside return, the
## trigger a float read as a truth value -- and a run to a point looks the same
## from outside either way.
const BOX_EASE_NAMES := ["holding", "attacking the cross"]


## And which of the three he went to, when he went. Three points authored as the
## near post, the penalty spot and the far post are only three positions if the
## men actually spread across them; scored on his own race, every man can pick the
## same one and the box is one body deep.
const BOX_TARGETS := ["near post", "penalty spot", "far post"]


## And, for the two kinds that are almost never on the list, which test refused
## them. Measured because `on the list 6%` names no line of code, and a gate
## upstream of every value knob is what this project has been caught by four
## times. Each man is filed under the first test he fails, in the order they are
## applied, so the rows read down like the function does.
const BEHIND_WHY := [
	"not his job", "under pressure", "too far from the ball", "ball too deep",
	"behind the ball", "already offside", "run too short", "run too long",
	"on the list",
]
const BOX_WHY := [
	"not his job", "too far from goal", "not in their half", "already offside",
	"no point free for him", "on the list",
]
const WIDE_WHY := [
	"not his job", "ball already on his flank", "too far to run", "on the list",
]


## Sizes the per-player arrays for `n` players and zeroes every count. The
## off-ball layer calls it when it first sizes its offers for the match.
func start(n: int) -> void:
	live_offered.resize(n)
	live_best_weight.resize(n)
	rest_kind.resize(n)
	live_born.resize(n)
	for i in live_offered.size():
		live_offered[i] = 0
		live_best_weight[i] = 0.0
		rest_kind[i] = SimOffBall.NONE
		live_born[i] = 0
	regain_passes.resize(2)
	regain_men.resize(2)
	regain_rest_left.resize(2)
	regain_far.resize(2)
	regain_held.resize(2)
	regain_considered.resize(2)
	for w in 2:
		regain_passes[w] = 0
		regain_men[w] = 0
		regain_rest_left[w] = 0.0
		regain_far[w] = 0
		regain_held[w] = 0
		regain_considered[w] = 0
	regain_live.resize(SimOffBall.KIND_NAMES.size() * 2)
	regain_resting.resize(SimOffBall.KIND_NAMES.size() * 2)
	for i in regain_live.size():
		regain_live[i] = 0
		regain_resting[i] = 0
	born.resize(SimOffBall.KIND_NAMES.size())
	born_offered.resize(SimOffBall.KIND_NAMES.size())
	born_weight.resize(SimOffBall.KIND_NAMES.size())
	born_received.resize(SimOffBall.KIND_NAMES.size())
	cut_served.resize(SimOffBall.KIND_NAMES.size())
	cut_n.resize(SimOffBall.KIND_NAMES.size())
	for i in SimOffBall.KIND_NAMES.size():
		born[i] = 0
		born_offered[i] = 0
		born_weight[i] = 0.0
		born_received[i] = 0
		cut_served[i] = 0.0
		cut_n[i] = 0
	made.resize(SimOffBall.KIND_NAMES.size())
	received.resize(SimOffBall.KIND_NAMES.size())
	cut_short.resize(SimOffBall.KIND_NAMES.size())
	travel.resize(SimOffBall.KIND_NAMES.size())
	forward.resize(SimOffBall.KIND_NAMES.size())
	offered.resize(SimOffBall.KIND_NAMES.size())
	weight.resize(SimOffBall.KIND_NAMES.size())
	shot.resize(SimOffBall.KIND_NAMES.size())
	behind_why.resize(BEHIND_WHY.size())
	box_why.resize(BOX_WHY.size())
	wide_why.resize(WIDE_WHY.size())
	for i in behind_why.size():
		behind_why[i] = 0
	for i in box_why.size():
		box_why[i] = 0
	for i in wide_why.size():
		wide_why[i] = 0
	behind_gap_sum = 0.0
	behind_gap_n = 0
	box_target.resize(BOX_TARGETS.size())
	for i in box_target.size():
		box_target[i] = 0
	box_ease.resize(BOX_EASE_NAMES.size())
	for i in box_ease.size():
		box_ease[i] = 0
	meet_ease.resize(MEET_EASE_NAMES.size())
	for i in meet_ease.size():
		meet_ease[i] = 0
	switched.resize(SimOffBall.KIND_NAMES.size())
	for i in switched.size():
		switched[i] = 0
	chose_seen.resize(SimOffBall.KIND_NAMES.size())
	chose_share.resize(SimOffBall.KIND_NAMES.size())
	chose_won.resize(SimOffBall.KIND_NAMES.size())
	chose_blocked.resize(SimOffBall.KIND_NAMES.size())
	chose_men = 0
	priced.resize(SimOffBall.KIND_NAMES.size() * PRICED_COLS)
	for i in priced.size():
		priced[i] = 0.0
	for i in SimOffBall.KIND_NAMES.size():
		made[i] = 0
		received[i] = 0
		cut_short[i] = 0
		travel[i] = 0.0
		forward[i] = 0.0
		offered[i] = 0
		weight[i] = 0.0
		shot[i] = 0
		chose_seen[i] = 0
		chose_share[i] = 0.0
		chose_won[i] = 0
		chose_blocked[i] = 0


func note_choice(kind: int, total: float, weights: PackedFloat32Array) -> void:
	chose_men += 1
	for i in SimOffBall.KIND_NAMES.size():
		if weights[i] <= 0.0:
			continue
		chose_seen[i] += 1
		chose_share[i] += weights[i] / total
	if kind >= 0:
		chose_won[kind] += 1


## What the man on the ball made of this offer, written from `SimDecision` as it
## weighs its candidates: `share` is this ball's share of the softmax.
##
## One-way, like the rest of the tallies. Nothing in `sim/` reads it back and it
## never touches `ctx.rng`, so a match runs identically whether or not anyone is
## looking at it.
func note_offer(ctx: SimContext, mate_id: int, share: float, succ := 0.0, gain := 0.0,
		loss := 0.0, bias := 0.0, gap := 0.0, space := 0.0, in_time := 0.0,
		lane := 0.0, struck := 0.0, run := 0.0, marker := 0.0) -> void:
	if mate_id < 0 or mate_id >= ctx.offer_intent.size() or ctx.offer_intent[mate_id] == SimOffBall.NONE:
		return
	live_offered[mate_id] = 1
	live_best_weight[mate_id] = maxf(live_best_weight[mate_id], share)
	# And what the ball to him was priced at, so a run that is offered and never
	# played can be read for the term that beat it rather than argued about.
	var kind: int = ctx.offer_intent[mate_id]
	if priced.size() < SimOffBall.KIND_NAMES.size() * PRICED_COLS:
		priced.resize(SimOffBall.KIND_NAMES.size() * PRICED_COLS)
	var base := kind * PRICED_COLS
	priced[base] += 1.0
	priced[base + 1] += succ
	priced[base + 2] += gain
	priced[base + 3] += loss
	priced[base + 4] += bias
	priced[base + 5] += gap
	priced[base + 6] += space
	priced[base + 7] += in_time
	priced[base + 8] += lane
	priced[base + 9] += struck
	priced[base + 10] += run
	priced[base + 11] += marker


func note_channel(ctx: SimContext, team: int, point: Vector3, line: float, dir: float) -> void:
	var nearest := INF
	for oid in ctx.opponent_ids(team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper:
			continue
		if absf(o.pos.x * dir - line) > SimOfferPoints.BEHIND_LINE_BAND:
			continue
		nearest = minf(nearest, absf(o.pos.z - point.z))
	if not is_inf(nearest):
		behind_gap_sum += nearest
		behind_gap_n += 1
