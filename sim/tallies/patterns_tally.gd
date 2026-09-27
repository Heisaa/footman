class_name SimPatternsTally
extends RefCounted
## Whole-match tallies of the pattern module. See `SimTallies`.

## Whether a live pattern ever has a ball to bias.
##
## A success rate of zero has two causes that look identical from outside: the
## ball the pattern asks for was played and did not come off, or **no such ball
## was ever on the man's list**, in which case the pattern is decoration and no
## amount of `strength` reaches it. The second is a gate upstream of every value
## knob, which is what this project keeps being caught by, so it is counted
## rather than argued about.
##
## Per kind: `weighed` is pass candidates scored anywhere on the pitch while a
## firing of that kind was live for the passer's side, and `offered` is the ones
## that actually met the bias condition and were lifted. `weighed` is deliberately
## the wider population — a pattern whose ball is 1 in 200 of everything the side
## considers is a pattern the softmax will not find.
##
## One-way, like every tally in `sim/`: never read back, and it never touches
## `ctx.rng`.
var asked_weighed := PackedInt32Array()
var asked_offered := PackedInt32Array()


func _init() -> void:
	asked_weighed.resize(SimPattern.KIND_NAMES.size())
	asked_offered.resize(SimPattern.KIND_NAMES.size())
