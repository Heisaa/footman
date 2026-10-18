class_name SimAppearance
extends RefCounted
## Procedural player appearance from a seed (PLAN.md §9.1).
##
## Mii-style: body type, skin tone, hair mesh and colour, face atlas index,
## accessory. A five-hundred-player database therefore has visual identity
## essentially for free -- and memorable-looking players are what make the
## man-management layer land at all.
##
## This is presentation. The simulation carries only the integer seed and never
## looks at anything in this file.

## Head as a fraction of total height, the bare skull -- hair adds to it, and on
## a full cut it adds about a tenth. Measured off the owner's vinyl reference,
## where skull-to-chin is a third of the figure and the hair takes the silhouette
## past that (`DECISIONS.md`, eleventh). The eighth amendment cut this to 0.27-31
## from a different reference; the squat toy put it back to 0.31-35, and the
## match angle took a little off again: seen from 40 degrees up the head was
## the figure.
const HEAD_FRACTION_MIN := 0.27
const HEAD_FRACTION_MAX := 0.30
## The height the fraction is drawn for, and how hard it is pushed back towards
## one head size away from it: 1.0 would give every man the same head in metres,
## 0.0 a head proportional to him. 0.75 is about a person: a 2.00 m man's head
## is a twentieth bigger than a 1.56 m man's, and his body a third.
const HEAD_HEIGHT_REF := 1.79
const HEAD_HEIGHT_DAMP := 0.75
## How far the head departs from a ball: 1.0 is round, and the two axes are drawn
## apart so a squad has long faces and wide ones. The face quad hangs off the
## head, so it stretches with it -- which is the Mii trick, and free.
## Near a ball, a touch taller than wide. A ball reads the same from every angle,
## and the match camera looks down at 40 degrees where a tall egg under a flat
## cut was a box. The variation inside that is small on purpose -- the shape of
## a head is supposed to be noticed second, after the man.
const HEAD_WIDTH_MIN := 0.87
const HEAD_WIDTH_MAX := 0.95
const HEAD_HEIGHT_MIN := 0.98
const HEAD_HEIGHT_MAX := 1.06
## Heights. A squad wants a giant and a small one in it, so the range reaches
## further out than a squad list would and the draw below spends most of its mass
## in the middle anyway.
const HEIGHT_MIN := 1.56
const HEIGHT_MAX := 2.04
const HEIGHT_TYPICAL_MIN := 1.70
const HEIGHT_TYPICAL_MAX := 1.88
## How often a player is drawn from a tail instead of the middle. Roughly one in
## seven: two per squad, which is the point -- an eleven of competent similar men
## is off-register even when every number in it is plausible.
const TAIL_CHANCE := 0.14

## Expressions are swapped wholesale rather than rigged: two dots and a
## simple mouth, swapped for the emotion. They deliver an enormous amount of
## character for almost no cost, so they are used constantly.
enum Face { NEUTRAL, EFFORT, DELIGHT, DESPAIR, ANGER }

## Skin, on a ladder from very pale to very deep. Less saturated and a touch
## pinker than the set this replaces, which ran orange -- the mid tones read as
## terracotta under a bright sun.
const SKIN_TONES := [
	Color("f0d2bd"), Color("e8c6ab"), Color("e3bb99"), Color("d4a179"),
	Color("bf885d"), Color("a26e46"), Color("845736"), Color("684427"),
	Color("4d321d"),
]

## Hair a person could have: black, browns, dark and light blond, ginger, grey
## and white. The table used to carry a teal and a violet, which made half a
## squad look like a bag of sweets.
const HAIR_COLOURS := [
	Color("1c1a1d"), Color("2b2118"), Color("3f2d1e"), Color("5a3a22"),
	Color("6b4423"), Color("8a5a2b"), Color("a8703a"), Color("c08a45"),
	Color("d9b871"), Color("b5561f"), Color("8c3b16"), Color("7a7a7d"),
	Color("b0b0b2"), Color("e3ded3"),
]

## Hair: a shell round the skull, pushed back to open the face. Style 0 is bald.
## The count comes off the library itself, so adding a cut is one line there.
## How far apart in brightness a man's hair and his skin have to be. Below this
## the head reads as one shape and the haircut is only a silhouette.
const HAIR_SKIN_SEPARATION := 0.16
## How often a man's hair is lighter than his face. About one in twelve: enough
## that a squad has one, not so much that it stops being worth noticing.
const LIGHT_HAIR_CHANCE := 0.08
## Beards were here and came out: a sphere on the jaw is a blob whatever size it
## is, and it swallowed the mouth, which is half the expression. Facial hair
## belongs on the drawn face if it comes back at all.
##
## The cap went the same way. Sized to clear a head of hair it covered the whole
## skull in kit colour and read as a hard hat, and no reference wears one.
const ACCESSORIES := ["none", "none", "none", "none", "headband"]

var height := 1.78
## The head fraction as drawn, before height has its say. `settle_head` turns
## it into `head_fraction`, and has to run again whenever `height` changes --
## a packed record overrules the drawn height after the draw.
var head_draw := 0.30
var head_fraction := 0.37
## 0 is slight, 1 is heavy. Drives body width only; it has no simulation effect.
var build := 0.5
var skin: Color = SKIN_TONES[0]
var hair_style := 0
var hair_colour: Color = HAIR_COLOURS[0]
## Brows, moustache and beard. The hair colour, except that a fair-haired man's
## face hair is darker about half the time, which is how fair men mostly are;
## the other half it matches, and the brows all but vanish on a pale face.
var face_hair_colour: Color = HAIR_COLOURS[0]
## Raw-channel luminance; the light browns start at 0.47, the dark ones end at 0.38.
const FAIR_HAIR_LUMINANCE := 0.42
const DARK_FACE_HAIR_CHANCE := 0.55
const FACE_HAIR_DARKEN := 0.18
var accessory := "none"
var face := Face.NEUTRAL
## Head shape, as scales on the head sphere. Round is 1, 1.
var head_width := 1.0
var head_height := 1.0
## How much chin: 0 is the skull as moulded, `CHIN_MAX` the most jaw a man gets.
var chin := 0.0
const CHIN_MAX := 0.3
## How much brow ridge: 0 is the skull as moulded, 1 a shelf over the eyes.
## Every man gets `BROW_FIXED` for now -- the owner picked it off the parade
## (`--brow 0`, third man) and wants it on all of them before it varies.
var brow := 0.0
const BROW_FIXED := 0.5
## The face he was born with: his brows, his eyes, his mouth -- drawn -- and his
## nose, which is a bump on the head rather than a mark on the texture, because
## that is what the reference art does and a drawn nose reads as a smudge. The
## expression is drawn over the top of the rest rather than replacing it, so a
## heavy-browed man still has heavy brows when he is delighted.
var brow_style := 0
var eye_style := 0
var mouth_style := 0
var nose_style := 0
## Two of the six figures in the reference wear a moustache, so a fair number of
## a squad should. The style is an index into the model's `MoustacheNN` set:
## 0 chevron, 1 walrus, 2 horseshoe; -1 is clean-shaven.
var moustache_style := -1
## The beard, `BeardNN`: 0 goatee, 1 full short beard, 2 stubble; -1 none.
## `_face_hair` pairs the two the way the era did.
var beard_style := -1
## True when there is a moustache at all; the primitive figure draws one shape.
var moustache: bool:
	get:
		return moustache_style >= 0
## The nose is the man's own skin a shade warmer, not a colour of its own --
## the toy reference has plain noses. Derived rather than drawn from a table so
## it holds up across the skin tones: a pale pink button on a dark face reads as
## a mistake. `_nose_colour` has the amount.
var nose_colour: Color = SKIN_TONES[0]
## Ears: 0 as moulded, then bigger, then standing out from the head. Scales
## on the ear about its inner edge, so it grows away from the skull; the jug
## is wider than it is grown, which is what makes it stick out.
const EAR_SCALES := [Vector3.ONE, Vector3(1.25, 1.35, 1.3), Vector3(1.6, 1.15, 1.2)]
var ear_style := 0
## A lid over the top of each eye: 0 none, 1 hooded, 2 heavy. The man who has
## seen it all, and the man who is not bothered either way.
var lid_style := 0
## How far apart the eyes are, as a scale on the style's own gap, brows with
## them. Drawn flat over the range: a bell put nearly every man at 1, where it
## cannot be seen.
var eye_gap := 1.0
const EYE_GAP_MIN := 0.84
const EYE_GAP_MAX := 1.16
## The brow's shape, over and above its style: `SimFaceAtlas.BROW_SHAPES`.
enum BrowShape { PLAIN, BUSHY, THIN, MONOBROW }
var brow_shape := BrowShape.PLAIN
## Lines on the face: 0 none, 1 the forehead, 2 the forehead, crow's feet and
## bags. Drawn into the face texture (`SimFaceAtlas`), off the man's age.
var age_lines := 0
## Sleeve length, socks pulled up, and so on: tiny variations that make a squad
## look like a group of individuals rather than a clone army.
var sleeves_long := false
var socks_high := true


## Builds an appearance deterministically from a seed. The same seed always
## gives the same player, which is what lets the world layer store six bytes
## instead of a wardrobe.
static func from_seed(seed_value: int) -> SimAppearance:
	var a := SimAppearance.new()
	var rng := SimRng.new(seed_value)
	a.height = _height(rng)
	a.head_draw = lerpf(HEAD_FRACTION_MIN, HEAD_FRACTION_MAX, rng.unit_float())
	a.settle_head()
	# A bell rather than a flat draw, barely pushed by height: a tall man is as
	# likely thin as thick.
	a.build = clampf(
		(rng.unit_float() + rng.unit_float()) * 0.5 + (a.height - 1.78) * 0.3, 0.0, 1.0)
	# A heavy man gets a wider head, but not by much -- the draw does most of it.
	a.head_width = clampf(
		lerpf(HEAD_WIDTH_MIN, HEAD_WIDTH_MAX, rng.unit_float()) + (a.build - 0.5) * 0.08,
		HEAD_WIDTH_MIN, HEAD_WIDTH_MAX)
	a.head_height = lerpf(HEAD_HEIGHT_MIN, HEAD_HEIGHT_MAX, rng.unit_float())
	a.skin = SKIN_TONES[rng.range_int(0, SKIN_TONES.size() - 1)]
	a.hair_style = rng.range_int(0, SimCharacterBuilder.HAIR_LIBRARY.size() - 1)
	a.hair_colour = _hair_colour(rng, a.skin)
	a.accessory = ACCESSORIES[rng.range_int(0, ACCESSORIES.size() - 1)]
	# From 1: style 0 is no brows, and every man has them.
	a.brow_style = rng.range_int(1, SimFaceAtlas.BROW_STYLES.size() - 1)
	a.eye_style = rng.range_int(0, SimFaceAtlas.EYE_STYLES.size() - 1)
	a.mouth_style = rng.range_int(0, SimFaceAtlas.MOUTH_STYLES.size() - 1)
	a.nose_style = rng.range_int(0, SimCharacterBuilder.NOSE_LIBRARY.size() - 1)
	a.nose_colour = _nose_colour(a.skin, rng)
	# A button is the man's own skin, always: a ball a shade redder than the
	# face is a clown's, where a bridged nose can carry the warmth.
	var nose_row: Array = SimCharacterBuilder.NOSE_LIBRARY[a.nose_style]
	if float(nose_row[1]) <= 0.0:
		a.nose_colour = a.skin
	_face_hair(a, rng)
	a.sleeves_long = rng.chance(0.75)
	a.socks_high = rng.chance(0.8)
	a.face = Face.NEUTRAL
	if WorldLook.is_packed(seed_value):
		_apply_record(a, rng, seed_value)
	# Drawn last so every man keeps the face he had before chins came in. Bell,
	# and a heavy build leans on it: most chins are modest, a few are jaws.
	a.chin = clampf((rng.unit_float() + rng.unit_float()) * 0.5 + (a.build - 0.5) * 0.3, 0.0, 1.0) * CHIN_MAX
	a.brow = BROW_FIXED
	a.face_hair_colour = a.hair_colour
	if a.hair_colour.get_luminance() > FAIR_HAIR_LUMINANCE and rng.chance(DARK_FACE_HAIR_CHANCE):
		a.face_hair_colour = a.hair_colour.darkened(FACE_HAIR_DARKEN)
	_face_shape(a, rng, seed_value)
	return a


## Ears, lids, the eyes' spacing, the brow's shape and the lines on the face.
## Drawn after everything else for the same reason the chin is: every man keeps
## the face he had before these came in, and gains them on top.
static func _face_shape(a: SimAppearance, rng: SimRng, seed_value: int) -> void:
	var e := rng.unit_float()
	a.ear_style = 2 if e < JUG_EAR_CHANCE else (1 if e < JUG_EAR_CHANCE + BIG_EAR_CHANCE else 0)
	var l := rng.unit_float()
	a.lid_style = 2 if l < HEAVY_LID_CHANCE else (1 if l < HEAVY_LID_CHANCE + HOODED_CHANCE else 0)
	a.eye_gap = lerpf(EYE_GAP_MIN, EYE_GAP_MAX, rng.unit_float())
	var b := rng.unit_float()
	if b < MONOBROW_CHANCE:
		a.brow_shape = BrowShape.MONOBROW
	elif b < MONOBROW_CHANCE + BUSHY_CHANCE:
		a.brow_shape = BrowShape.BUSHY
	elif b < MONOBROW_CHANCE + BUSHY_CHANCE + THIN_CHANCE:
		a.brow_shape = BrowShape.THIN
	var lines := rng.unit_float()
	if WorldLook.is_packed(seed_value):
		# The record knows his age, so the lines follow it.
		var chances: Array = LINES_CHANCE[WorldLook.age_band_of(seed_value)]
		a.age_lines = 2 if lines < float(chances[1]) else (1 if lines < float(chances[0]) else 0)
		match WorldLook.archetype_of(seed_value):
			WorldNickname.HAMMER, WorldNickname.WALL, WorldNickname.FIREBRAND:
				if a.brow_shape != BrowShape.MONOBROW:
					a.brow_shape = BrowShape.BUSHY
	else:
		# A seed with no record has no age: a few men lined, fewer well lined.
		a.age_lines = 2 if lines < 0.05 else (1 if lines < 0.15 else 0)


# --- What the record says ------------------------------------------------------
#
# The draw above is the man the seed alone would make. A seed the world packed
# carries what the record knows, and it overrules the parts of the draw that
# would contradict him: a boy of eighteen is not bald, a man of thirty-six is
# not a man of twenty-two with the same hair, a Ghanaian is not drawn off the
# English skin table. The free draw is kept for everything else, so the same
# seed still makes the same face and a record fact moves only what it names.

## Skin tones by complexion band: where on the ladder each band draws from.
const COMPLEXION_TONES := {
	WorldLook.FAIR: [0, 1, 2, 3],
	WorldLook.MEDIUM: [3, 4, 5],
	WorldLook.DEEP: [5, 6, 7, 8],
}
## Hair colours by family: indices into `HAIR_COLOURS`.
const FAMILY_COLOURS := {
	WorldLook.DARK: [0, 1, 2],
	WorldLook.BROWN: [3, 4, 5, 6],
	WorldLook.FAIR_HAIR: [7, 8],
	WorldLook.GINGER: [9, 10],
}
const GREY := 11
const SILVER := 12
const WHITE := 13

## Cuts a man loses hair into, `SimCharacterBuilder.HAIR_LIBRARY` indices:
## bald, receding, thin on top, thinning, horseshoe.
const LOSING_CUTS := [0, 11, 12, 17, 19]
## Cuts that suit tight curls: cropped, short back and sides, buzz, flat top,
## afro, afro again because it is the one the era wore.
const DEEP_CUTS := [1, 2, 18, 22, 23, 23, 6]
## A neat man's cut: side parting short, slicked back, short back and sides.
const NEAT_CUTS := [27, 15, 2]
## The heaviest brow in the atlas, for the man the crowd calls the hammer or
## the wall.
const HEAVY_BROW := 6
## The big nose, `NOSE_LIBRARY`: the one a centre-half has had broken.
const BIG_NOSE := 3

## How often each face shape comes up. A squad of eighteen has about two jug
## ears, three big, three or four lidded, one monobrow.
const JUG_EAR_CHANCE := 0.10
const BIG_EAR_CHANCE := 0.16
const HEAVY_LID_CHANCE := 0.08
const HOODED_CHANCE := 0.14
const MONOBROW_CHANCE := 0.06
const BUSHY_CHANCE := 0.14
const THIN_CHANCE := 0.12
## Age lines by age band, [any lines, the lot]: young, prime, thirties, veteran.
const LINES_CHANCE := [[0.0, 0.0], [0.1, 0.0], [0.55, 0.15], [0.95, 0.65]]

## How often a man in each age band is losing his hair, going grey, and wears
## a moustache. Young, prime, thirties, veteran.
const LOSING_CHANCE := [0.0, 0.05, 0.22, 0.45]
const GREY_CHANCE := [0.0, 0.0, 0.25, 0.75]
const MOUSTACHE_CHANCE := [0.06, 0.22, 0.38, 0.5]


static func _apply_record(a: SimAppearance, rng: SimRng, seed_value: int) -> void:
	var complexion := WorldLook.complexion_of(seed_value)
	var family := WorldLook.hair_family_of(seed_value)
	var band := WorldLook.age_band_of(seed_value)
	var archetype := WorldLook.archetype_of(seed_value)

	# Skin: the band picks the rungs, the seed picks the rung.
	var rungs: Array = COMPLEXION_TONES[complexion]
	a.skin = SKIN_TONES[rungs[rng.range_int(0, rungs.size() - 1)]]

	# Hair colour: the family picks the shades; age turns them grey.
	var shades: Array = FAMILY_COLOURS[family]
	a.hair_colour = HAIR_COLOURS[shades[rng.range_int(0, shades.size() - 1)]]
	if rng.chance(GREY_CHANCE[band]):
		# Thirties go grey; a veteran may go silver or white.
		a.hair_colour = HAIR_COLOURS[GREY] if band == WorldLook.THIRTIES \
			else HAIR_COLOURS[[GREY, GREY, SILVER, WHITE][rng.range_int(0, 3)]]
	a.hair_colour = _separate_hair(a.hair_colour, a.skin)

	# The cut: nobody young is losing it; a veteran often is. A man on a losing
	# cut the seed gave him keeps it only if his age allows.
	var losing := LOSING_CUTS.has(a.hair_style)
	if rng.chance(LOSING_CHANCE[band]):
		a.hair_style = LOSING_CUTS[rng.range_int(0, LOSING_CUTS.size() - 1)]
	elif losing:
		a.hair_style = rng.range_int(1, SimCharacterBuilder.HAIR_LIBRARY.size() - 1)
		while LOSING_CUTS.has(a.hair_style):
			a.hair_style = rng.range_int(1, SimCharacterBuilder.HAIR_LIBRARY.size() - 1)
	if complexion == WorldLook.DEEP and not LOSING_CUTS.has(a.hair_style) and rng.chance(0.8):
		a.hair_style = DEEP_CUTS[rng.range_int(0, DEEP_CUTS.size() - 1)]

	# Face hair by age: the boy is clean or stubbled; the era's moustache comes
	# with the years.
	if band == WorldLook.YOUNG:
		if a.beard_style != 2:
			a.beard_style = -1
		a.moustache_style = -1
	if a.moustache_style < 0 and rng.chance(MOUSTACHE_CHANCE[band]):
		a.moustache_style = [0, 0, 1, 2][rng.range_int(0, 3)]
	elif a.moustache_style >= 0 and band == WorldLook.YOUNG:
		a.moustache_style = -1

	# The nose again, off the skin he has now. It was derived above from the
	# skin the seed drew, and a nose tinted for a deep tone on a fair face was
	# a dark ball in the middle of it.
	a.nose_colour = _nose_colour(a.skin, rng)
	var nose_row: Array = SimCharacterBuilder.NOSE_LIBRARY[a.nose_style]
	if float(nose_row[1]) <= 0.0 or complexion == WorldLook.DEEP:
		a.nose_colour = a.skin

	# The archetype: what the crowd noticed, on the face too.
	match archetype:
		WorldNickname.HAMMER, WorldNickname.WALL:
			a.brow_style = HEAVY_BROW
			if archetype == WorldNickname.WALL and rng.chance(0.6):
				a.nose_style = BIG_NOSE
		WorldNickname.FIREBRAND:
			a.brow_style = HEAVY_BROW
			if a.beard_style < 0 and rng.chance(0.5):
				a.beard_style = 2
		WorldNickname.BRAIN:
			if not LOSING_CUTS.has(a.hair_style):
				a.hair_style = NEAT_CUTS[rng.range_int(0, NEAT_CUTS.size() - 1)]
		WorldNickname.VETERAN:
			if not LOSING_CUTS.has(a.hair_style) and rng.chance(0.5):
				a.hair_style = LOSING_CUTS[rng.range_int(0, LOSING_CUTS.size() - 1)]
			if a.hair_colour.get_luminance() < HAIR_COLOURS[GREY].get_luminance():
				a.hair_colour = _separate_hair(HAIR_COLOURS[GREY], a.skin)


## Moustache and beard together, because the era paired them: a moustache on
## its own is the eighties, a goatee on its own the nineties, a full beard
## takes a moustache nearly always, and only a chevron sits over a goatee.
## Stubble goes under anything.
static func _face_hair(a: SimAppearance, rng: SimRng) -> void:
	var b := rng.unit_float()
	if b < 0.12:
		a.beard_style = 2    # stubble
	elif b < 0.24:
		a.beard_style = 0    # goatee
	elif b < 0.33:
		a.beard_style = 1    # full
	var m := rng.unit_float()
	var pick := rng.unit_float()
	match a.beard_style:
		1:
			if m < 0.85:
				a.moustache_style = [0, 1, 2][int(pick * 3.0) % 3]
		0:
			if m < 0.5:
				a.moustache_style = 0
		_:
			if m < 0.25:
				# The chevron twice: it was on half the league.
				a.moustache_style = [0, 0, 1, 2][int(pick * 4.0) % 4]


## A man's hair: drawn from the table, then held darker than his face unless he
## is one of the few it is not.
##
## Hair lighter than skin is a real thing and a striking one -- a blond or a
## white-haired man with a deep skin is a face you remember. It is also rare, and
## a squad where a third of the men have it looks like fancy dress. The draw is
## kept, so a pale man still gets the full table; it is only overruled when the
## hair came out lighter than the face, and then only most of the time.
static func _hair_colour(rng: SimRng, skin: Color) -> Color:
	var hair: Color = HAIR_COLOURS[rng.range_int(0, HAIR_COLOURS.size() - 1)]
	if hair.get_luminance() > skin.get_luminance() and not rng.chance(LIGHT_HAIR_CHANCE):
		hair = _darker_than(skin, rng)
	return _separate_hair(hair, skin)


## A hair colour darker than the given skin. The deepest skins have only the
## blacks under them, which is the right answer for them anyway.
static func _darker_than(skin: Color, rng: SimRng) -> Color:
	var below := []
	for candidate in HAIR_COLOURS:
		if (candidate as Color).get_luminance() < skin.get_luminance():
			below.append(candidate)
	if below.is_empty():
		return HAIR_COLOURS[0]
	return below[rng.range_int(0, below.size() - 1)]


## Hair, moved clear of the skin it sits on.
##
## The two tables are drawn from independently, so nothing stopped white hair
## landing on the palest skin or black on the deepest -- and a head whose hair
## and face are the same brightness is one shape, not two. The hair is pushed
## further the way it already leans, so black stays black and white stays white
## and the man keeps the hair he was given; it only flips when that end has run
## out of room.
##
## Brightness, not hue: a dark blond on a mid skin has to separate, and turning
## it green would separate it.
static func _separate_hair(hair: Color, skin: Color) -> Color:
	var on_skin := skin.get_luminance()
	var lum := hair.get_luminance()
	if absf(lum - on_skin) >= HAIR_SKIN_SEPARATION:
		return hair
	var below := on_skin - HAIR_SKIN_SEPARATION
	var above := on_skin + HAIR_SKIN_SEPARATION
	var darker := lum <= on_skin
	if darker and below < 0.03:
		darker = false
	elif not darker and above > 0.98:
		darker = true
	if darker:
		return hair.darkened(clampf(1.0 - below / maxf(lum, 0.001), 0.0, 0.94))
	return hair.lightened(clampf((above - lum) / maxf(1.0 - lum, 0.001), 0.0, 0.94))


## The nose, from the man's own skin to a shade darker and warmer than it. The
## owner's toy reference has plain skin-coloured noses, so most are just that;
## the rest lean towards a warm red, never far enough to read as a clown's, and
## only a shade darker at the furthest: the same as the skin or just off it.
static func _nose_colour(skin: Color, rng: SimRng) -> Color:
	# How far off the skin this nose is. Squared so plain noses are the common
	# case and the warmest is the tail.
	var t := rng.unit_float()
	t = t * t
	# The hue runs from just short of a full turn (pink) to a warm orange-red.
	# Written as a signed offset and wrapped, because lerping 0.99 to 0.045 the
	# long way round passes through green.
	var hue: float = fposmod(lerpf(-0.01, 0.03, rng.unit_float()), 1.0)
	var target := Color.from_hsv(
		hue,
		clampf(skin.s * 1.1 + 0.08, 0.2, 0.5),
		clampf(skin.v * lerpf(1.0, 0.95, t), 0.0, 1.0))
	return skin.lerp(target, t * 0.25)


## Height: mostly the middle of a squad list, sometimes a tail. The middle is the
## average of two draws, so it clusters; the tail is a flat draw into the space
## beyond it, so the giant is as likely to be 2.04 as 1.90.
static func _height(rng: SimRng) -> float:
	if rng.chance(TAIL_CHANCE):
		if rng.chance(0.5):
			return lerpf(HEIGHT_MIN, HEIGHT_TYPICAL_MIN, rng.unit_float())
		return lerpf(HEIGHT_TYPICAL_MAX, HEIGHT_MAX, rng.unit_float())
	var bell := (rng.unit_float() + rng.unit_float()) * 0.5
	return lerpf(HEIGHT_TYPICAL_MIN, HEIGHT_TYPICAL_MAX, bell)


## The head is a fraction of height, so a giant got a giant's head. Real heads
## hardly grow with the man: damped against height, a head in metres goes as
## height to the power `1 - HEAD_HEIGHT_DAMP`, and nobody goes above MAX.
func settle_head() -> void:
	head_fraction = minf(
		head_draw * pow(HEAD_HEIGHT_REF / height, HEAD_HEIGHT_DAMP), HEAD_FRACTION_MAX)


## Head radius in metres, from the height and the head fraction.
func head_radius() -> float:
	return height * head_fraction * 0.5


## Body width multiplier, so a heavy build reads as chunky rather than tall.
func body_width() -> float:
	return lerpf(0.76, 1.30, build)


## Which face to show for a simulation animation hint. The sim never asks for an
## expression; presentation infers one, which keeps the two layers apart.
static func face_for_anim(anim: int, stamina: float) -> int:
	match anim:
		SimConsts.Anim.CELEBRATE:
			return Face.DELIGHT
		SimConsts.Anim.DEJECTED, SimConsts.Anim.FALL, SimConsts.Anim.GET_UP, \
				SimConsts.Anim.PROTEST:
			return Face.DESPAIR
		SimConsts.Anim.SLIDE, SimConsts.Anim.TACKLE, SimConsts.Anim.KICK_HARD, \
				SimConsts.Anim.HEADER, SimConsts.Anim.PUNCH, SimConsts.Anim.STUMBLE, \
				SimConsts.Anim.JUMP, SimConsts.Anim.VOLLEY, SimConsts.Anim.BLOCK:
			return Face.EFFORT
		SimConsts.Anim.CHEST, SimConsts.Anim.TRAP:
			# Not effort: taking a ball down is a man concentrating, not straining.
			return Face.NEUTRAL
		SimConsts.Anim.EXHAUSTED:
			return Face.EFFORT
		_:
			# Fatigue shows on the face before it shows anywhere else.
			return Face.EFFORT if stamina < 0.35 else Face.NEUTRAL


## A two- or three-colour kit palette for a club, drawn from the master palette
## so the game stays coherent and can be re-skinned per competition.
static func kit_for(primary: Color) -> PackedColorArray:
	# Shirt, trim, shorts. The trim is the collar V, the cuffs, the sock hoops
	# and the boot stripes, and `SimPalette.trim_for` says why it is white on
	# almost every shirt rather than whichever of black and white contrasts.
	# The shorts are free to be a colour.
	return PackedColorArray([
		primary, SimPalette.trim_for(primary), SimPalette.shorts_for(primary)])


## A keeper's kit: one colour for the shirt and the shorts, as the reference's
## keeper wears it, and the socks are the shirt's. The first of
## `SimPalette.KEEPER_COLOURS` that clashes with none of `shirts` -- both sides',
## and the other keeper's -- so he is dressed like nobody else on the pitch,
## which at the match camera is the only way to find him.
static func keeper_kit(shirts: Array) -> PackedColorArray:
	for candidate: Color in SimPalette.KEEPER_COLOURS:
		var free := true
		for shirt: Color in shirts:
			free = free and not SimPalette.kits_clash(candidate, shirt)
		if free:
			return PackedColorArray([candidate, SimPalette.trim_for(candidate), candidate])
	return PackedColorArray([SimPalette.INK, SimPalette.CHALK, SimPalette.INK])


## Both sides' keepers' kits, for two outfield kits: the home keeper chooses
## first, and the away keeper avoids him as well.
static func keeper_kits(kits: Array) -> Array:
	var shirts := [kits[0][0], kits[1][0]]
	var home := keeper_kit(shirts)
	return [home, keeper_kit(shirts + [home[0]])]


## Picks an away kit that will not be mistaken for the home one.
static func away_kit(home: Color, seed_value: int) -> PackedColorArray:
	var rng := SimRng.new(seed_value)
	for attempt in 12:
		var candidate: Color = SimPalette.KIT_COLOURS[rng.range_int(0, SimPalette.KIT_COLOURS.size() - 1)]
		if not SimPalette.kits_clash(home, candidate):
			return kit_for(candidate)
	return kit_for(SimPalette.CHALK)
