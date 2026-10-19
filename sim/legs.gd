class_name SimLegs
extends RefCounted
## Two legs instead of a disc. An experiment, off unless `enabled`.
##
## The contact rule gives every man the whole of `CONTROL_RANGE` round his
## front, whatever his feet are doing: a defender sprinting one way reaches a
## ball behind his standing leg as easily as one in front of his free one, and
## a ball rolled between his feet hits his body. So a man cannot be caught on
## the wrong foot, and nobody is ever nutmegged.
##
## Here a running man has a stride (`SimPlayer.gait`, a phase over one full
## cycle of two steps, advanced by the ground he covers): one foot is planted,
## the other is free. The free foot reaches the whole `CONTROL_RANGE`; the
## planted one only `PLANTED_REACH`, until it lifts -- and a ball that will
## arrive after it lifts is reached by it then. A standing man has both. And a
## low ball crossing between his feet while they are apart goes through.
##
## Read by the contact rule (`SimDuel.resolve_contacts`), the body
## (`SimTouch.body_contact`) and the lane (`SimPassModel.cut_chance`,
## `foot_cut`), so the price and the act agree on the legs. The nutmeg is not
## priced: a ball played through a man's legs is luck to the passer.

static var enabled := false

## Under this share of his top speed he is standing: both feet his.
const STANDING := 0.25
## One full stride cycle (two steps), in metres, at a walk and at a sprint.
const CYCLE_WALK := 1.3
const CYCLE_SPRINT := 3.8
## How far the planted foot reaches, in metres: round itself, no further.
const PLANTED_REACH := 0.4
## A ball lower than this can pass between his feet.
const THROUGH_HEIGHT := 0.35
## How near his centre, across his body, the ball has to cross to go between
## the feet rather than past one of them.
const THROUGH_HALF := 0.22
## How far apart the feet have to be, as a share of the widest, for the gap
## to take a ball.
const THROUGH_OPEN := 0.55
## How far apart the feet are standing, side-on in a jockey or closing a man
## down, and thrown at a ball, as shares of the widest.
const STANCE_STAND := 0.3
const STANCE_ENGAGED := 0.6
const STANCE_LUNGE := 0.9
## Seconds a nutmegged man cannot play the ball that went through him.
const THROUGH_LOST := 0.35


static func advance(ctx: SimContext, dt: float) -> void:
	for p in ctx.players:
		if not p.on_pitch:
			continue
		var speed := SimConsts.horizontal_length(p.vel)
		var pace := clampf(speed / maxf(p.nominal_max_speed(), 1.0), 0.0, 1.0)
		var cycle := lerpf(CYCLE_WALK, CYCLE_SPRINT, pace)
		p.gait = fposmod(p.gait + speed * dt / cycle, 1.0)


static func pace_of(p: SimPlayer) -> float:
	return clampf(SimConsts.horizontal_length(p.vel) / maxf(p.nominal_max_speed(), 1.0), 0.0, 1.0)


## Which foot is planted: -1 the left, +1 the right, 0 both (standing).
## The first half of the cycle is on the left foot.
static func planted(p: SimPlayer) -> int:
	if pace_of(p) < STANDING:
		return 0
	return -1 if p.gait < 0.5 else 1


## How far apart the feet are, 0 together to 1 at full stride.
static func open(p: SimPlayer) -> float:
	var stance := STANCE_STAND
	match p.errand:
		SimMovement.Errand.JOCKEY, SimMovement.Errand.CLOSE, SimMovement.Errand.CHASE:
			stance = STANCE_ENGAGED
	if p.block_since >= 0 or p.commit_ticks > 0:
		stance = STANCE_LUNGE
	if pace_of(p) < STANDING:
		return stance
	return maxf(absf(sin(TAU * p.gait)) * pace_of(p), stance * (1.0 - pace_of(p)))


## Seconds until the planted foot lifts.
static func lift_in(p: SimPlayer) -> float:
	var speed := SimConsts.horizontal_length(p.vel)
	if speed < 0.1:
		return 0.0
	var cycle := lerpf(CYCLE_WALK, CYCLE_SPRINT, pace_of(p))
	var left_in_step := (0.5 - fposmod(p.gait, 0.5))
	return left_in_step * cycle / speed


## What share of `CONTROL_RANGE` he can reach a ball at `at` with, `after`
## seconds from now: the whole of it on his free foot's side or once the
## planted foot has lifted, `PLANTED_REACH` on the planted side before then.
## The side is read off his hips (`heading_dir`): +Z is the right of a man
## facing +X.
static func reach(p: SimPlayer, at: Vector3, after: float = 0.0) -> float:
	if not enabled:
		return 1.0
	var foot := planted(p)
	if foot == 0 or after >= lift_in(p):
		return 1.0
	var to := SimConsts.horizontal(at - p.pos)
	if to.length_squared() < 1e-6:
		return 1.0
	# Positive to his right, as `SimStrikeModel.lateral_of` reads it.
	var side := p.heading_dir().cross(Vector3.UP).dot(to)
	if (side > 0.0) == (foot > 0):
		return PLANTED_REACH / SimConsts.CONTROL_RANGE
	return 1.0


## Whether a ball at `pos` moving at `vel` is between his feet this tick and
## goes through them.
static func through(p: SimPlayer, pos: Vector3, vel: Vector3) -> bool:
	if not enabled or pos.y > THROUGH_HEIGHT or open(p) < THROUGH_OPEN:
		return false
	var flat := SimConsts.horizontal(vel)
	if flat.length() < 1.0:
		return false
	var face := p.heading_dir()
	# Front to back or back to front: a ball across him meets a leg.
	if absf((flat / flat.length()).dot(face)) < 0.6:
		return false
	var rel := SimConsts.horizontal(pos - p.pos)
	var across := absf(rel.dot(face.cross(Vector3.UP)))
	return across <= THROUGH_HALF
