class_name SimRole
extends RefCounted
## Positional roles and the attributes that matter for each.
##
## Roles are a squad-building and formation concept. They never switch
## behaviour wholesale -- they bias home positions and weight the decision
## function, in keeping with PLAN.md §5.1.

enum {
	GK,
	CB,
	FB,
	DM,
	CM,
	AM,
	WIDE,
	ST,
}

const NAMES := ["GK", "CB", "FB", "DM", "CM", "AM", "W", "ST"]

## `decisions` was absent from FB, WIDE and ST, which is `docs/THE_FOOTBALL.md` 15:
## an attribute with no weight is drawn at the off-role level
## (`SimAttributes.generate`), well under a good player's own -- so a quality-1.0
## striker read the game like a mid-table one. Measured before the fix, a 1.0 full-back picked his best option 49% of the time against a
## 0.2 midfielder's 56%. Lower than a CM's 0.9, because reading the game is more of
## a midfielder's job than a striker's, but not absent.
const _WEIGHTS := {
	GK: {"reflexes": 1.0, "handling": 1.0, "command": 0.8, "distribution": 0.6, "positioning": 0.9, "agility": 0.7, "composure": 0.5, "awareness": 0.6},
	CB: {"strength": 0.9, "heading": 0.9, "tackling": 1.0, "positioning": 1.0, "jumping": 0.8, "pace": 0.6, "composure": 0.6, "passing": 0.5, "decisions": 0.7, "awareness": 0.7},
	FB: {"pace": 0.9, "stamina": 1.0, "tackling": 0.8, "crossing": 0.8, "positioning": 0.7, "work_rate": 0.9, "acceleration": 0.8, "teamwork": 0.6, "awareness": 0.6, "decisions": 0.6},
	DM: {"tackling": 0.9, "positioning": 0.9, "passing": 0.8, "stamina": 0.8, "work_rate": 0.9, "decisions": 0.8, "awareness": 0.9, "strength": 0.6, "teamwork": 0.7},
	CM: {"passing": 1.0, "technique": 0.8, "stamina": 0.9, "decisions": 0.9, "awareness": 0.9, "work_rate": 0.8, "first_touch": 0.8, "teamwork": 0.7, "composure": 0.6},
	AM: {"passing": 0.9, "technique": 1.0, "dribbling": 0.8, "decisions": 0.8, "awareness": 0.9, "first_touch": 0.9, "finishing": 0.7, "agility": 0.7, "composure": 0.7},
	WIDE: {"pace": 1.0, "acceleration": 1.0, "dribbling": 1.0, "crossing": 0.9, "agility": 0.8, "technique": 0.8, "first_touch": 0.7, "stamina": 0.7, "finishing": 0.6, "decisions": 0.6},
	ST: {"finishing": 1.0, "composure": 0.9, "first_touch": 0.9, "heading": 0.7, "pace": 0.8, "acceleration": 0.8, "strength": 0.7, "awareness": 0.7, "technique": 0.7, "power": 0.7, "decisions": 0.7},
}


## What the men who play a role are usually bad at: -1 is the role's deepest
## weakness, 0 a thing it has no view on. Generation only (`SimAttributes.generate`).
##
## Separate from `_WEIGHTS` because they are different questions. `_WEIGHTS` is
## what a man in the role is judged on, so a quick centre-back is rated above a
## slow one. This is what the men who end up there tend to be like, and most
## centre-backs are slow. An attribute listed here replaces its weight for the
## draw and nowhere else.
##
## `passing` and `first_touch` are kept out: they are what `WorldNickname`
## calls a calamity, and a whole division of calamitous centre-backs is a joke
## rather than a shape.
const _WEAKNESSES := {
	GK: {"pace": -0.5, "acceleration": -0.3, "dribbling": -0.6, "finishing": -0.9, "tackling": -0.5, "crossing": -0.5, "heading": -0.4},
	CB: {"pace": -0.4, "acceleration": -0.5, "agility": -0.5, "dribbling": -0.8, "finishing": -0.7, "crossing": -0.6, "technique": -0.4},
	FB: {"heading": -0.4, "jumping": -0.3, "strength": -0.3, "finishing": -0.6, "power": -0.4},
	DM: {"pace": -0.3, "acceleration": -0.3, "finishing": -0.7, "dribbling": -0.4, "crossing": -0.4},
	CM: {"finishing": -0.3, "heading": -0.3, "crossing": -0.2},
	AM: {"tackling": -0.8, "positioning": -0.6, "strength": -0.5, "heading": -0.5, "jumping": -0.4, "aggression": -0.3},
	WIDE: {"tackling": -0.7, "positioning": -0.5, "heading": -0.6, "strength": -0.5, "jumping": -0.4},
	ST: {"tackling": -0.9, "positioning": -0.6, "work_rate": -0.4, "stamina": -0.3, "crossing": -0.3},
}


static func attribute_weights(role: int) -> Dictionary:
	return _WEIGHTS.get(role, _WEIGHTS[CM])


## `_WEIGHTS` with `_WEAKNESSES` laid over it: -1..1, what a man drawn for the
## role is like. Positive pulls an attribute up to his level, negative pushes it
## below the population he is drawn from.
static func generation_profile(role: int) -> Dictionary:
	var profile: Dictionary = attribute_weights(role).duplicate()
	profile.merge(_WEAKNESSES.get(role, {}), true)
	return profile


static func name_of(role: int) -> String:
	return NAMES[role] if role >= 0 and role < NAMES.size() else "??"


static func is_defensive(role: int) -> bool:
	return role == GK or role == CB or role == FB or role == DM


static func is_attacking(role: int) -> bool:
	return role == ST or role == WIDE or role == AM
