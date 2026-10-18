class_name SimCharacterBuilder
extends RefCounted
## Builds a player (PLAN.md §9.1), from the owner's reference: a rank of moulded
## toy footballers.
##
## **The look is the toy, and only the toy** -- smooth primitives, flat colour,
## no line work, no texture apart from the small drawn face. §9.7's comic
## register governs the writing, the naming and the feel of the game; it does not
## reach the art. An ink outline was tried here and taken out again for exactly
## that reason.
##
## Everything is assembled from a seed, so five hundred players have visual
## identity for nothing. What varies: height, build, head size and shape, skin,
## hair (`HAIR_LIBRARY`, assembled from a shell plus curls, a quiff, a
## tuft, sideburns or a widow's peak), the nose, a moustache or not, the drawn
## brows, eyes and mouth, and the kit.
##
## The hierarchy is built around joints -- hips, knees, ankles, shoulders,
## elbows, a torso pivot and a neck -- because a figure this simple only reads as
## alive if several parts move, and because those eleven names are the contract
## the animation layer poses against. Every mesh hangs *below* its pivot so a
## rotation swings it rather than spinning it in place.
##
## The ankle is a pivot rather than a boot welded to the shin because the foot is
## the part of a run the eye actually checks. A foot that stays flat while the
## leg swings has nothing to push off with and nothing to lift clear, and reads
## as the leg being dragged along the ground however good the rest of the cycle
## is.

## Proportions as fractions of total height, measured off the owner's vinyl
## reference rather than argued about (`DECISIONS.md`, eleventh).
##
## A big head, a long torso and short legs -- the squat toy, not a small man.
## The tenth amendment went the other way, from a rank of slimmer toys; this
## reference is the chunky moulded kind and it wins because the owner supplied
## it. Head, torso and legs come to roughly the whole height between them, which
## is the check to make if any of the three is moved.
const LEG_FRACTION := 0.26
const TORSO_FRACTION := 0.37
## Shoulder half-width, as a fraction of height, before the build multiplier.
## Wider than it was: a head this size on the old narrow chest is a lollipop.
##
## Measured against the reference the shirt should be about 0.15 of total height
## half-width; at 0.185 here it came out 0.124, and a narrow trunk is the reason
## the shorts kept having to be narrower still to avoid reading as a skirt. It
## also sets how far apart the legs hang, which is what a notch between them
## needs.
const SHOULDER_FRACTION := 0.215
## Limb thickness. Thin: this is the difference between the reference and a brick.
const LIMB_RADIUS := 0.048
## How far the arms hang off the body, and how far the toes turn out. Both are
## small and both are only there to open a gap in the silhouette: a figure with
## its arms against its sides and its feet parallel is one blob at match
## distance, and stands to attention up close.
const ARM_FLARE := 0.14
const TOE_OUT := 0.17
const SEGMENTS := 12
const RINGS := 6
## The head, the hair and the shoes are rounder than the rest of the figure. A
## twelve-sided sphere is a chunky limb and a boxy skull, and the skull is the
## thing being looked at.
##
## Thirty-two rather than twenty-four because of the hairline. It is the seam
## between two of these spheres, and a seam is only as smooth as the coarser of
## the two: at twenty-four it stepped visibly across the temple close up.
const HEAD_SEGMENTS := 32
const HEAD_RINGS := 16
## The drawn face, as a fraction of the head radius, how far out from the middle
## of the head it is bent, and how many columns the bend is made of.
const FACE_QUAD := 1.5
const FACE_SHELL := 1.02
const FACE_COLUMNS := 14
## The face is bent both ways now, so it needs rows as well as columns.
const FACE_ROWS := 14
## How deep the moulded brow is, as a share of its drawn half-thickness. It has
## to stay inside the nose: the nose reaches about 1.09 head-radii and a brow
## that stands further out than a man's nose is a brow ridge on a hominid.
const BROW_DEPTH := 0.6
## How much bigger a rolled brow is than the drawn bar it replaced, in length
## and in thickness.
##
## More in the thickness than the length. `BROW_STYLES` was fitted to an ink
## line, and a strip of clay laid on a forehead is a *chunky* thing -- the
## reference brows are nearly as deep as an eye is tall. Lengthened a little as
## well, because a short fat brow is a caterpillar.
const BROW_LONGER := 1.12
const BROW_FATTER := 1.35
## How far the eye bead stands off the face shell, and how flat it is.
##
## Only a hair, and that is not the same number the models use. This figure's
## head **is** a sphere, so the shell is exact on it and a bead laid on the shell
## already sits where it should; a built head is a rounded box and needs
## `art/toy/figure.py:EYE_STAND`, which is baked into the model's `Eyes` node
## rather than applied here. Same split as the brows.
const EYE_PROUD := 0.002
## How round the eye is, front to back: a bead pressed into the face rather
## than a ball stuck on it.
##
## **Flattened a little, not sunk**, and the flattening is the smaller half of
## it. At 0.90 the white's pole stood 21-26 mm proud of the face behind it on a
## built head and 6-9 mm past the face's own profile: side on, two balls on the
## cheek. Sinking makes the rim flush and the eye a sliver (`art/README.md`), and
## flattening alone has the same trouble more slowly -- the brow is in front of
## the top of the bead, so a lower dome leaves more of it under the skin, and at
## 0.42 every man scowled while the profile had moved two millimetres. The rest is
## the turn (`SimCharacterModel.EYE_TURN`): -1.5 to 3.5 mm past the profile now,
## 16-19 proud. `tools/_eye_probe.gd` measures both.
const EYE_DEPTH := 0.80
## Where a bead turns about when it turns less than the shell would turn it, in
## its own half-widths out from its middle towards the temple. About its middle
## the temple side goes under the skin; about its outer edge its middle goes
## back with the nose side and the brow cuts the top off. Between, the open eye
## the front sees is kept and the nose side, which is what a profile sees,
## comes back.
const EYE_PIVOT := 0.6
## The pupil against the white it sits on.
const PUPIL_SIZE := 0.46
## How much bigger a clay eye is than the drawn oval it replaced.
##
## The drawn table was fitted to a *painted* eye, where big reads as a smudge at
## distance. A pressed-on ball is a different object and wants the size the
## reference gives it: on Wallace an eye is a quarter of the face across, and
## the two of them together with the nose between are most of what you see.
const EYE_SWELL := 1.35
## And set a little further apart, because they are now big enough to crowd the
## nose between them. The drawn table spaced painted ovals.
const EYE_SPREAD := 1.12
## The size a clay eye settles at, and how much of the drawn table's spread
## survives.
##
## `EYE_STYLES` runs 2.5 to 3.7 across the rows, which was a sensible range for a
## *painted* oval and is far too wide for a ball. Swollen by `EYE_SWELL` the big
## end came out at five grid units -- a man permanently startled -- while the
## small end was right. So the floor is the small end, kept exactly, and only two
## fifths of each row's excess over it survives: the squad still tells itself
## apart close up and nobody is staring.
const EYE_FLOOR_RX := 2.5
const EYE_FLOOR_RY := 2.9
const EYE_VARY := 0.40
## How far each pupil sits in from the middle of its own white, as a fraction of
## the white's radius.
##
## Dead centre is a thousand-yard stare: two pupils looking straight out of a
## head that is itself pointing straight out. Every clay figure converges them a
## little, and it is the difference between a man looking *at* something and a
## man looking *through* you.
const PUPIL_IN := 0.17
## The shorts, as shares of the shoulder half-width so that every build keeps the
## same shape.
##
## **The garment is two legs and the block between them, and it is built that
## way.** Seen from above, shorts are a rounded oblong: a thigh's width at each
## end and a straight run across. Built instead as one flattened tube the seat is
## an ellipse, and an ellipse is narrower than the legs inside it everywhere
## except dead ahead -- so head on the two lined up and a quarter turn later each
## leg broke out through the side of the seat and left a step down the hip. The
## seat here is a box with a cylinder on each end, the cylinders are the legs'
## own, and the wall is one line from the waist to the hem at every angle.
##
## Move one of these and the others have to move with it.
const HIP_SPREAD := 0.34
## Half the width of a leg of the shorts, and so of the end of the seat.
const SHORTS_LEG_RADIUS := 0.30
## How far the seat's wall stands proud of the leg's. A hem overhangs, barely: at
## 1.0 the two surfaces are flush and fight for the same pixels where they
## overlap, and there is nothing to say the garment has an edge there.
const SHORTS_SEAT_OVERHANG := 1.03
## How deep the shorts are against a leg's own width, seen from above.
##
## A little over round: a thigh is round and the cloth over the pair of them is
## fuller front to back than a bare leg. Read it against `TRUNK_DEPTH`, which is
## the shirt's: the hips have to come out to somewhere near the shirt hem or the
## shirt hangs over them like a smock.
const SHORTS_DEPTH := 1.10
## Where the top of a leg sits in the seat, as a share of the seat's height up
## from its hem. Enough that the two are one garment and no seam can open between
## them; small enough that the leg is still most of the way below the hem.
const SHORTS_LEG_OVERLAP := 0.16
## The seat of the shorts, in leg heights off the hip: how tall it is and where
## its middle sits. Named because the legs are hung off its hem, and a hem that
## has moved with legs that have not is a garment in two pieces.
const SEAT_HEIGHT := 0.44
const SEAT_CENTRE := 0.26
## How deep the trunk is against its width. A body is an oval in plan, never a
## circle, and this one number is most of what stops the torso reading as pipe.
## Anything laid on the front of the shirt -- the collar, the number -- has to be
## moved in by the same factor or it floats off the surface.
##
## Read it against the hips: the shirt hem comes out to about 0.54 of a shoulder
## and the shorts to about 0.34, and at 0.84 here it was nearly twice the hips and
## hung over them like a smock from the side.
const TRUNK_DEPTH := 0.72
## **Plasticine, not vinyl.** The whole figure is worked clay on this branch and
## the material is most of what says so, because the silhouette is unchanged.
##
## Three things separate clay from moulded vinyl and all three are here. It is
## **rough** -- a thumbed surface scatters, so there is no travelling highlight,
## only a broad soft one you can barely find. It is **bumpy**: the single
## strongest tell in the reference stills is that no surface is true, every plane
## carries the pressure of a thumb, and a normal map is the cheap way to get that
## on geometry that has no room for it. And it is **waxy** at the edge, which is
## a little rim light standing in for the light that gets under the surface of
## something soft.
##
## Vinyl's clear coat is gone entirely. A second tight highlight riding over the
## colour is exactly the register this branch is trying to leave.
const TOY_ROUGHNESS := 0.86
const TOY_SPECULAR := 0.20
## How deep the thumbing reads, and how big a thumb is. The scale is in the
## figure's own space -- object triplanar, not world -- so the marks stay put on
## a man as he runs instead of swimming through him.
const CLAY_BUMP := 1.05
const CLAY_SCALE := 7.0
## Softness at the grazing edge: light that got into the clay and came back out.
const CLAY_RIM := 0.35

## Hair and boots, which are not painted vinyl and must not read as it.
##
## The clear coat above is pigment under gloss, and on a *kit* that is exactly
## right. Put it on a head of black hair and the man is wearing a crash helmet:
## a tight white highlight on the one part of the figure the references keep
## matte, and it was doing more to break the register than any shape on the
## body. A boot is leather and goes the same way.
##
## Not flat, though -- `flat_material` is scenery, and hair with no sheen at all
## is a hole in the silhouette. A broad, weak one, and no coat over it.
const MATTE_ROUGHNESS := 0.74
const MATTE_SPECULAR := 0.30

## The fill light, and the colour is not white on purpose: a shadow side lit by
## the same colour as the key is a grey copy of the lit side, and the reference's
## is cooler than its highlights. A little blue in the fill is most of what makes
## a white shirt look white rather than grey where the sun is not on it.
const FILL_ENERGY := 0.34
const FILL_COLOUR := Color(0.80, 0.86, 1.0)


## The crease shading that makes a figure read as a moulded object rather than a
## set of coloured shapes, applied to whatever `Environment` a view has built.
##
## This is most of the difference between our figures and the owner's reference.
## The reference is not lit differently from ours in any interesting way -- it is
## that every crease is dark: under the chin, along the hairline, inside the V of
## the collar, under the sleeve, between the legs. Flat colour with no contact
## shading is a shape; flat colour with it is a thing you could pick up.
##
## The radius is in metres and is set for a person: a few centimetres is the size
## of the creases on a figure, and a metre-wide radius darkens whole limbs
## instead. `light_affect` is left at zero so the sun never scrubs the crease out
## again -- on a figure this bright that is exactly where it would.
##
## It is a screen-space pass and it is not free. `view3d` carries twenty-two
## figures; if a frame budget is ever the question, this is the first switch.
static func add_crease_shading(env: Environment) -> void:
	env.ssao_enabled = true
	env.ssao_radius = 0.35
	env.ssao_intensity = 2.4
	env.ssao_power = 1.6
	env.ssao_detail = 0.4
	env.ssao_light_affect = 0.0


## The sun a moulded figure wants: a soft-edged shadow rather than a stencil.
## Vinyl in a photograph is lit through something broad, and the giveaway is the
## edge of the shadow it casts, not its brightness.
##
## `far` is how deep the shadow has to reach, in metres, and it is not a detail.
## A directional shadow spreads one map over `directional_shadow_max_distance`,
## so the texel is that distance over the atlas: left at the 100 m default a
## parade of four men two metres tall was being shadowed at about 2 cm a texel,
## and every surface that leans towards the sun -- the shoulders, the forehead,
## the front of the shorts -- came out under a crosshatch of self-shadow. It
## reads as a dither pattern printed on the vinyl and it was the ugliest thing
## on the figure. `shadow_blur` then smears the crosshatch into a weave, so the
## soft edge above was making it worse.
##
## The models cost this where the primitives did not: a smooth-shaded 20k
## triangle body has a shading normal that leans away from its own faces
## everywhere, which is exactly what self-shadow bias is fighting.
##
## Ask for the distance the camera actually needs and no more. `PSSM` splits buy
## nothing once the range is tight, and a single orthogonal map has no seams
## across a figure.
static func soften_shadow(sun: DirectionalLight3D, far: float = 40.0) -> void:
	sun.light_angular_distance = 1.6
	# **The soft edge comes from the sun's size, not from the blur.** Down from
	# 1.4, and it is what finally cleared the last of the crosshatch off the
	# shoulders and the collar. `shadow_blur` widens the PCF kernel, so every
	# sample is taken further from the fragment it is shading -- across a surface
	# that leans, half of them land the wrong side of the depth it is being
	# compared against, and no amount of bias fixes a sample taken somewhere
	# else. `light_angular_distance` softens the edge the way the reference
	# photograph's broad light does, and it costs none of this.
	sun.shadow_blur = 0.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = far
	# Both scaled off the texel the range above implies, because a bias that
	# clears the acne at 14 m is a shadow floating clear of the boot at 70.
	#
	# `shadow_normal_bias` is measured in texels, so a constant one is a
	# different offset at every range. What wants to be constant is the offset in
	# metres -- it is standing in for how far a smooth-shaded normal leans away
	# from the face it belongs to, and on this figure that is about four
	# centimetres whatever the camera is doing. Hence the division: 168 is
	# 0.041 m times the 4096-texel atlas, and it was arrived at by turning it up
	# until the crosshatch left the chest and then checking the studs still cast.
	sun.shadow_bias = maxf(0.01, far * 0.0022)
	sun.shadow_normal_bias = clampf(168.0 / maxf(far, 1.0), 2.0, 14.0)


## Flat, unlit-looking material for scenery: the pitch, the goals, the stands.
static func flat_material(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = 1.0
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	return m


## The thumbprints, built once and shared by every material on every man.
##
## Object-space triplanar, so nothing needs a UV -- and the parts of this figure
## are rings and blobs that have no useful UVs to give. Cached because it is a
## generated texture and twenty-two men would otherwise each pay for one.
static var _thumbed: Texture2D = null


static func clay_bump() -> Texture2D:
	if _thumbed != null:
		return _thumbed
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.030
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.42
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.as_normal_map = true
	tex.bump_strength = 5.0
	_thumbed = tex
	return _thumbed


## Clay: a flat colour, a thumbed surface and no gloss at all. `TOY_ROUGHNESS`
## has the argument.
static func toy_material(colour: Color) -> StandardMaterial3D:
	return _clay(colour, CLAY_SCALE, CLAY_BUMP)


static func _clay(colour: Color, scale: float, bump: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = TOY_ROUGHNESS
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.metallic_specular = TOY_SPECULAR
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	m.normal_enabled = true
	m.normal_texture = clay_bump()
	m.normal_scale = bump
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	m.rim_enabled = true
	m.rim = CLAY_RIM
	m.rim_tint = 0.4
	return m


## The face patch: the atlas is features on nothing, so this is alpha, two-sided
## and carries no specular of its own.
##
## **No highlight of its own, and it casts nothing.** Two things were making
## this patch read as a plate stuck on the face rather than as features drawn
## on it. It carried `toy_material`'s specular and clear coat, so a second
## highlight rode over the skull's and lit the whole quad including the 99 per
## cent of it that is transparent; and an alpha-blended surface still casts a
## solid shadow, so the patch was dropping a rectangle of self-shadow across
## the forehead -- which is where the crosshatch on the face came from. Ink
## features want the skull's own shading and nothing added to it.
static func face_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.metallic = 0.0
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# No specular, and an alpha-blended surface would not give any if it were
	# asked -- `SimFaceAtlas` has the measurement. What is left on this patch is
	# a mouth, a socket and a closed eye, and all three are creases.
	m.roughness = TOY_ROUGHNESS
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return m


## Puts a face on a material made by `face_material`.
static func dress_face(m: StandardMaterial3D, face: int, eyes: int, mouth: int, lines := 0) -> void:
	m.albedo_texture = SimFaceAtlas.texture_for(face, eyes, mouth, lines)


## The eye: a **white ball with a dark pupil**, and it is the loudest thing on
## this branch.
##
## Every clay figure worth naming has them -- Wallace, Gromit, the sculpted man
## in the owner's reference -- and they are not painted on. They are two balls
## pressed onto the face, they stand proud enough to cast a shadow of their own,
## and the pupil is a smaller ball pressed onto *those*. It is the single
## strongest signal in the register and it costs one extra mesh per eye.
##
## The vinyl figure's eye was the opposite: one near-black bead, no white, on the
## argument that a white with a pupil in it is a grey smudge at match distance.
## That argument still holds and this branch takes the hit knowingly -- at twenty
## metres these will be a pale dot. The parade is where the register is judged.
##
## Not pure white, and glossy but not wet: clay eyes are painted beads, so they
## have a sheen where the rest of the figure has none, and that contrast is doing
## the work rather than the brightness.
static func eye_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.93, 0.92, 0.88)
	m.metallic = 0.0
	m.roughness = 0.22
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.metallic_specular = 0.7
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	return m


## The pupil, pressed onto the white. Darker and glossier than anything else.
static func pupil_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.045, 0.06)
	m.metallic = 0.0
	m.roughness = 0.10
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.metallic_specular = 1.0
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.06
	return m


## Hair and boot: the figure's colour with a broad weak sheen and no clear coat.
## `MATTE_ROUGHNESS` has the argument.
static func matte_material(colour: Color) -> StandardMaterial3D:
	# Coarser thumbing and more of it. Hair on a clay figure is rolled in the
	# hand rather than pressed flat, so it carries bigger marks than a shirt
	# does, and a boot is the one part that is properly scuffed.
	var m := _clay(colour, CLAY_SCALE * 0.55, CLAY_BUMP * 1.7)
	m.roughness = MATTE_ROUGHNESS
	m.metallic_specular = MATTE_SPECULAR
	return m


## A built head of hair: matte, with the shade the model bakes into its vertex
## colours multiplied in (`art/model.py:SHADE` has the argument) -- the top
## lighter than the underneath, whatever the renderer does about creases. A mesh
## with no colours reads white and keeps its plain colour.
static func hair_material(colour: Color) -> StandardMaterial3D:
	var m := matte_material(colour)
	m.vertex_color_use_as_albedo = true
	return m


## A second light, opposite the sun and low, and the ambient comes down to pay
## for it.
##
## Flat ambient fills the shadow side evenly, which is precisely what cancels
## form: a sphere lit by one sun and a lot of flat ambient is a disc with a
## bright edge. The reference photographs are lit through several broad sources,
## and what that buys is a shadow side that is still *shaped*. No shadow on this
## one -- it is fill, and a second set of shadows is a second sun.
static func add_fill_light(parent: Node, sun_yaw: float) -> DirectionalLight3D:
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24.0, sun_yaw + 150.0, 0.0)
	fill.light_energy = FILL_ENERGY
	fill.light_color = FILL_COLOUR
	fill.shadow_enabled = false
	parent.add_child(fill)
	return fill


## `shirt_number` under 1 leaves the back blank.
static func build(appearance: SimAppearance, kit: PackedColorArray, shirt_number := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "Player"

	var h := appearance.height
	var head_r := h * appearance.head_fraction * 0.5
	var leg_h := h * LEG_FRACTION
	var torso_h := h * TORSO_FRACTION
	var shoulder := h * SHOULDER_FRACTION * appearance.body_width()
	# Limbs scale with the man. A constant radius made the giant spindly and the
	# small one stumpy, which is the wrong way round for both.
	var limb := LIMB_RADIUS * (h / 1.78) * lerpf(0.9, 1.2, appearance.build)

	var second_colour: Color = SimPalette.INK if kit.size() < 2 else kit[1]
	# The shorts are their own colour where a kit carries one. A two-colour kit
	# falls back to the trim, which is what every kit used to do.
	var shorts_colour: Color = second_colour if kit.size() < 3 else kit[2]
	var shirt := toy_material(kit[0])
	var shorts := toy_material(shorts_colour)
	var trim := toy_material(second_colour)
	var skin := toy_material(appearance.skin)
	var boot := matte_material(SimPalette.INK)

	# --- Torso, on a pivot so the whole upper body can lean ------------------
	var spine := Node3D.new()
	spine.name = "Spine"
	spine.position = Vector3(0.0, leg_h, 0.0)
	root.add_child(spine)

	# Wide enough at the chest and long enough to have a straight section in the
	# middle. At 0.82 by 0.9 the capsule's height was barely twice its radius, so
	# it was a sphere in all but name: widest at the belly, tapering back in at the
	# chest, which is a pear. The widest part of a man is his shoulders.
	# A cylinder with a soft cap, not a capsule. At this height and width a
	# capsule is two domes with almost no straight section between them -- a ball
	# in a shirt. The reference shirt has straight sides and rounds over only at
	# the shoulder, and the bottom hem is square because the shorts cover it.
	# Widest at the chest and drawn in towards the hem, and an oval in plan. The
	# straight-sided version fixed a ball in a shirt and produced a length of pipe
	# instead.
	#
	# **The hem stops well above the hip.** Measured off the reference the shirt
	# finishes at about 0.37 of total height and the crotch is at 0.24, so a
	# seventh of the figure is shorts. Ours ran to the hip, which left the shorts
	# a sliver under it and made the whole trunk one tube from the collar down --
	# most of why the figures read as plumbing whatever shape the profile was.
	var torso := _taper(shoulder * 0.80, shoulder * 0.755, torso_h * 0.60, shirt)
	torso.position = Vector3(0.0, torso_h * 0.60, 0.0)
	torso.scale = Vector3(1.0, 1.0, TRUNK_DEPTH)
	spine.add_child(torso)
	# The shoulder: a sphere meets a cylinder of its own radius tangentially at
	# the equator, so a flattened one caps the tube without a crease.
	var shoulders := _sphere(shoulder * 0.80, shirt, true)
	shoulders.scale = Vector3(1.0, 0.44, TRUNK_DEPTH)
	shoulders.position = Vector3(0.0, torso_h * 0.90, 0.0)
	spine.add_child(shoulders)
	# The shorts, in the kit's second colour, so the kit reads in two blocks.
	#
	# A box with a cylinder on each end, straight-sided, so the garment has a flat
	# hem you can see and one straight line down each side. Every earlier version
	# was a rounded solid -- a capsule, then a flattened sphere, then a flattened
	# tube -- and all three bulged wider than the legs somewhere or finished in a
	# curved lower edge. That is an inner tube, and on a pale kit it is
	# unmistakably a nappy. A garment has a flat hem; that one edge is most of what
	# makes it read as clothing.
	#
	# **Narrower than the shirt hem throughout**, and short. Wider than the shirt
	# and the two garments together are one flaring line from the armpit to the
	# knee, which is a dress; the shirt has to be seen to finish and the shorts to
	# start inside it. Up under the shirt hem and down to about the crotch, which
	# is where the reference puts them.
	var seat_r := shoulder * SHORTS_LEG_RADIUS * SHORTS_SEAT_OVERHANG
	var seat := Node3D.new()
	seat.name = "Shorts"
	seat.position = Vector3(0.0, SEAT_CENTRE * leg_h, 0.0)
	spine.add_child(seat)
	# The straight run between the legs. Its corners land on the ends' widest
	# points, so the three pieces are one surface and no edge shows.
	var seat_span := _box(
		Vector3(
			shoulder * HIP_SPREAD * 2.0,
			SEAT_HEIGHT * leg_h,
			seat_r * SHORTS_DEPTH * 2.0,
		),
		shorts)
	seat.add_child(seat_span)
	for hip_side in [-1.0, 1.0]:
		var cheek := _taper(seat_r, seat_r, SEAT_HEIGHT * leg_h, shorts)
		cheek.position = Vector3(hip_side * shoulder * HIP_SPREAD, 0.0, 0.0)
		cheek.scale = Vector3(1.0, 1.0, SHORTS_DEPTH)
		seat.add_child(cheek)

	_v_neck(spine, shoulder, torso_h, trim)

	# The number on the back. A squad of twenty-two flat-coloured men is hard to
	# talk about, and a number is how a crowd names one.
	if shirt_number > 0:
		var digits := Label3D.new()
		digits.name = "ShirtNumber"
		digits.text = str(shirt_number)
		digits.font_size = 128
		digits.pixel_size = torso_h * 0.0027
		digits.modulate = second_colour
		digits.outline_size = 24
		digits.outline_modulate = SimPalette.INK
		digits.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		# Cut rather than blended: a blended quad this close to the torso sorts
		# against it and flickers as the figure turns.
		digits.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		# Between the shoulder blades. At 0.68 the top of the digit ran into the
		# collar and the shoulder took a bite out of it.
		digits.position = Vector3(
			0.0, torso_h * 0.5, -shoulder * 0.78 * TRUNK_DEPTH - 0.01)
		spine.add_child(digits)

	# --- Head, on a neck pivot ----------------------------------------------
	var neck := Node3D.new()
	neck.name = "Neck"
	neck.position = Vector3(0.0, torso_h * 0.98, 0.0)
	spine.add_child(neck)

	var head := _sphere(head_r, skin, true)
	# Sat down onto the shoulders. The reference figures have no neck at all and
	# a gap under the chin is the first thing that breaks them. Lifted by however
	# much taller than round this head is, so a long head keeps its chin where a
	# round one has it rather than sinking into the chest.
	head.position = Vector3(0.0, head_r * (appearance.head_height - 0.22), 0.0)
	# Not a ball. The face, the hair and the ears are children of it, so one
	# scale gives a long face or a wide one and everything stretches with it.
	head.scale = Vector3(appearance.head_width, appearance.head_height, appearance.head_width)
	head.name = "Head"
	neck.add_child(head)

	# The eyes sit on the equator of the head, and the face is hung off that
	# rather than placed by hand: the drawn eye row is a little above the middle
	# of the texture, so the texture sits that much below the middle of the
	# skull. Brows above, nose and mouth below, all follow from it.
	# No offset: the patch is drawn with the eye row already on the equator.
	# Sliding a curved patch down its own axis is what would lift it off the head.
	var face := _face_shell(head_r, appearance)
	face.name = "Face"
	head.add_child(face)
	# The expression swaps at run time and has to keep the man's own face under
	# it, so the style indices ride on the figure.
	root.set_meta("brow_style", appearance.brow_style)
	root.set_meta("eye_style", appearance.eye_style)
	root.set_meta("mouth_style", appearance.mouth_style)
	# The brows are posed from the head's own size long after it is built.
	root.set_meta("head_r", head_r)
	set_face_metas(root, appearance)

	_jaw(head, head_r, skin)
	deform_head(head, head_r, -head_r, appearance.chin, appearance.brow)
	deform_head(head.find_child("Jaw", false, false) as MeshInstance3D, head_r, -head_r, appearance.chin, 0.0)
	root.set_meta("brow", appearance.brow)
	_crown(head, head_r, skin)
	head.add_child(_nose(appearance, head_r))
	_ears(head, head_r, skin)
	shape_ears(head, appearance.ear_style)
	_brows(head, head_r, appearance)
	add_monobrow(root, appearance)
	_pose_brows(root, SimAppearance.Face.NEUTRAL)
	_eyes(head, head_r)
	add_lids(root, appearance, skin)
	_pose_eyes(root, SimAppearance.Face.NEUTRAL)

	var hair := _hair(appearance, head_r)
	if hair != null:
		head.add_child(hair)
	if appearance.moustache:
		_moustache(head, head_r, appearance)
	_accessory(appearance, head_r, head, kit)

	# --- Arms: shoulder pivot, upper arm, elbow pivot, forearm, mitten ------
	#
	# The pivot sits high and outside the torso. Set at 0.82 it was inside the
	# capsule, so the arm came out of the ribs and the figure had no shoulder line
	# at all. The line comes from the top of the arm itself, under the shirt: a
	# ball laid over the joint gives a shoulder pad and an action figure.
	#
	# The flare is on the meshes rather than on the pivot, because the animation
	# layer assigns `rotation` on every joint it poses and would wipe a rest angle
	# the moment a man moved. Hung straight down, arms and hands touch the shorts
	# and the whole figure is one mass at match distance; a few degrees out is the
	# cheapest daylight in the silhouette there is.
	var upper_len := torso_h * 0.52
	for side in [-1.0, 1.0]:
		var tag: String = "L" if side < 0.0 else "R"
		var sh := Node3D.new()
		sh.name = "Shoulder" + tag
		# Out at the edge of the shirt, not inside it. At 0.64 the pivot sat well
		# within the trunk's own 0.80 radius, so from the side the whole arm hung
		# in front of the chest with daylight above it instead of beside the body
		# with its top buried in the shoulder.
		sh.position = Vector3(side * shoulder * 0.80, torso_h * 0.86, 0.0)
		spine.add_child(sh)

		var upper_mat := shirt if appearance.sleeves_long else skin
		var upper := _capsule(limb, upper_len, upper_mat)
		upper.position = Vector3(
			side * sin(ARM_FLARE) * upper_len * 0.5, -cos(ARM_FLARE) * upper_len * 0.5, 0.0)
		upper.rotation = Vector3(0.0, 0.0, side * ARM_FLARE)
		sh.add_child(upper)

		# A short sleeve is still a sleeve. Without this the arm is bare to the
		# shoulder and the shirt reads as a vest.
		#
		# A cylinder, not a capsule: a capsule's rounded end tapers to nothing, so
		# the cuff round it stood wider than the sleeve it was supposed to finish
		# and read as a bracelet on a bare arm. A cylinder has a hem.
		if not appearance.sleeves_long:
			# It starts above the joint, not at it. The arm's own rounded end
			# stands proud of the shoulder, and on a short sleeve that end is bare
			# skin, so a sleeve that begins at the pivot leaves a crescent of naked
			# shoulder above it.
			var sleeve_len := upper_len * 0.5 + limb
			var sleeve_at := sleeve_len * 0.5 - limb
			var sleeve := _band(limb * 1.16, sleeve_len, shirt)
			sleeve.position = Vector3(
				side * sin(ARM_FLARE) * sleeve_at, -cos(ARM_FLARE) * sleeve_at, 0.0)
			sleeve.rotation = Vector3(0.0, 0.0, side * ARM_FLARE)
			sh.add_child(sleeve)

		# The trim at the end of the sleeve, long or short. On a long sleeve it
		# sits short of the elbow, where the arm is still full width.
		var cuff_at: float = upper_len * (0.85 if appearance.sleeves_long else 0.46)
		var cuff := _band(limb * (1.10 if appearance.sleeves_long else 1.15), torso_h * 0.030, trim)
		cuff.position = Vector3(
			side * sin(ARM_FLARE) * cuff_at, -cos(ARM_FLARE) * cuff_at, 0.0)
		cuff.rotation = Vector3(0.0, 0.0, side * ARM_FLARE)
		sh.add_child(cuff)

		var elbow := Node3D.new()
		elbow.name = "Elbow" + tag
		elbow.position = Vector3(
			side * sin(ARM_FLARE) * upper_len, -cos(ARM_FLARE) * upper_len, 0.0)
		sh.add_child(elbow)

		var fore := _capsule(limb * 0.92, torso_h * 0.48, skin)
		fore.position = Vector3(0.0, -torso_h * 0.24, 0.0)
		elbow.add_child(fore)

		# Mitten hand: one sphere, no fingers, and small. At half again the arm it
		# was a boxing glove.
		var hand := _sphere(limb * 1.12, skin, true)
		hand.name = "Hand" + tag
		hand.position = Vector3(0.0, -torso_h * 0.5, 0.0)
		elbow.add_child(hand)

	# --- Legs: hip pivot, thigh, knee pivot, shin, boot ---------------------
	for side in [-1.0, 1.0]:
		var tag2: String = "L" if side < 0.0 else "R"
		var hip := Node3D.new()
		hip.name = "Hip" + tag2
		hip.position = Vector3(side * shoulder * HIP_SPREAD, leg_h, 0.0)
		root.add_child(hip)

		# Bare thigh, with the shorts pulled over the top of it. The thigh used to
		# be shorts-coloured end to end, which is a pair of trousers.
		var thigh := _capsule(limb * 1.1, leg_h * 0.46, skin)
		thigh.position = Vector3(0.0, -leg_h * 0.23, 0.0)
		hip.add_child(thigh)

		# The leg of the shorts hangs lower than the seat does. That is what puts a
		# notch between the legs; a seat that reaches further down than these fills
		# the notch in and the shorts are one block again. A cylinder for the same
		# reason the seat's ends are -- it is the hem that reads, and this is the
		# same cylinder carried on down past it.
		#
		# Sized off the shoulder rather than off the limb so that it matches the end
		# of the seat above it and the wall stays one line -- see
		# `SHORTS_LEG_RADIUS`. The floor is there because the two scale differently
		# with build: a light man's shoulders narrow faster than his limbs thin,
		# and at the bottom of the range the shorts would otherwise close on the
		# thigh and disappear inside it.
		var short_r: float = maxf(shoulder * SHORTS_LEG_RADIUS, limb * 1.12)
		var short_h := leg_h * 0.34
		var short_leg := _taper(short_r, short_r * 0.97, short_h, shorts)
		# Its top reaches up inside the seat rather than meeting it, because the leg
		# swings and the seat does not: a joint that only touches opens as soon as
		# the man runs. Hip and spine both stand one leg off the ground, so the
		# seat's own offsets carry over unchanged.
		var seat_hem := (SEAT_CENTRE - SEAT_HEIGHT * 0.5) * leg_h
		var leg_top := seat_hem + SHORTS_LEG_OVERLAP * SEAT_HEIGHT * leg_h
		short_leg.position = Vector3(0.0, leg_top - short_h * 0.5, 0.0)
		# The same depth as the seat, so the two are one surface all the way round.
		short_leg.scale = Vector3(1.0, 1.0, SHORTS_DEPTH)
		hip.add_child(short_leg)

		var knee := Node3D.new()
		knee.name = "Knee" + tag2
		knee.position = Vector3(0.0, -leg_h * 0.47, 0.0)
		hip.add_child(knee)

		# Everyone wears socks. `socks_high` used to leave a man bare-legged to the
		# ankle, and there is no such thing in the reference or in football.
		var shin := _capsule(limb, leg_h * 0.44, toy_material(kit[0]))
		shin.position = Vector3(0.0, -leg_h * 0.22, 0.0)
		knee.add_child(shin)

		# Two hoops near the top of the sock, as the reference has. Pulled-down
		# socks get one, further down.
		var hoops := [0.09, 0.15] if appearance.socks_high else [0.16]
		for band_at in hoops:
			var hoop := _band(limb * 1.04, leg_h * 0.022, trim)
			hoop.position = Vector3(0.0, -leg_h * band_at, 0.0)
			knee.add_child(hoop)

		var ankle := Node3D.new()
		ankle.name = "Ankle" + tag2
		# Where the boot already sat, so a zero ankle rotation is the old figure
		# exactly and only the poses that ask for a foot angle see a difference.
		ankle.position = Vector3(0.0, -leg_h * 0.45, 0.0)
		knee.add_child(ankle)

		# A rounded shoe rather than a block: the reference boots are domes, and a
		# box on the end of a round leg is the one part that still read as Lego.
		var foot := _sphere(limb * 1.35, boot, true)
		foot.scale = Vector3(1.0, 0.62, 1.7)
		foot.position = Vector3(0.0, -limb * 0.1, limb * 0.85)
		# Turned out, like a man standing rather than a man on parade. On the mesh
		# and not on the ankle, which the animation layer poses.
		foot.rotation = Vector3(0.0, side * TOE_OUT, 0.0)
		ankle.add_child(foot)

	return root


# --- The head ---------------------------------------------------------------


## The V of a football shirt: two bars in the second colour laid on the chest and
## a band round the back of the neck to close it. A plain ring was what this used
## to be, and a ring is a crew neck -- every figure in the reference wears a V and
## it is the most legible thing on the kit.
static func _v_neck(spine: Node3D, shoulder: float, torso_h: float, trim: Material) -> void:
	# Each bar leans its top *outwards*. Leaning them the other way -- which is
	# what the first version did -- crosses them at the collarbone and the man is
	# wearing a bow tie.
	#
	# Set deep, so that most of each bar is inside the chest and only a sliver of
	# it stands proud. Laid on the surface they were two tabs hovering in front of
	# a round torso -- braces rather than a collar -- because a straight box
	# touching a curve touches it in one place only.
	# The chest is an ellipse in plan, so each bar is placed on that ellipse at
	# its own x and turned to face along the surface normal there.
	#
	# Both earlier versions put the bar at a fixed depth and a fixed angle, which
	# is right at the centre line and wrong everywhere else. Set shallow it
	# vanished inside the shirt; set deep enough to show, it stood a quarter of
	# the trunk's depth proud at the shoulder -- a black tab floating in the air
	# beside the man, which is what it was doing from any angle but head-on.
	var chest_a := shoulder * 0.79
	var chest_b := chest_a * TRUNK_DEPTH
	for side in [-1.0, 1.0]:
		var bar_x: float = side * shoulder * 0.13
		var bar_z: float = chest_b * sqrt(maxf(1.0 - pow(bar_x / chest_a, 2.0), 0.0))
		# Thin, short, and sunk most of the way in: it is trim lying on a shirt,
		# not a batten strapped to one. A long bar cannot lie on a curved chest
		# however it is aimed -- rolling it into the V lifts its ends off the
		# surface, and the longer it is the further they lift. Keeping it short
		# and setting it below the surface means only the part that should show
		# ever does.
		var bar := _box(
			Vector3(torso_h * 0.038, torso_h * 0.14, shoulder * 0.06), trim)
		bar.position = Vector3(bar_x, torso_h * 0.86, bar_z - shoulder * 0.012)
		# The outward normal of an ellipse is (x/a^2, z/b^2), not (x, z).
		var out := atan2(bar_x / (chest_a * chest_a), bar_z / (chest_b * chest_b))
		bar.rotation = Vector3(0.0, out, -side * 0.46)
		spine.add_child(bar)
	# Closed round the back of the neck. Just outside the shirt for the same
	# reason the bars are: at 0.46 of the shoulder this ring was inside a 0.74
	# cylinder and never appeared at all.
	var back := _band(shoulder * 0.815, torso_h * 0.035, trim)
	back.position = Vector3(0.0, torso_h * 0.90, 0.0)
	back.scale = Vector3(1.0, 1.0, TRUNK_DEPTH)
	spine.add_child(back)


## Noses, in the flesh, as the reference does it: a small upright capsule on the
## front of the head, skin-coloured with the faintest warmth in it. Drawn on the
## texture it is a smudge; as a bump it catches the light and does the job.
##
## Length has to clear twice the radius by a margin or the capsule collapses into
## a sphere, which is what hid the shape the first time.
##
## Two pieces: a round tip, and a thinner bridge running up from it towards the
## brow, leaning back into the head so it follows the curve of the face. One
## capsule was the whole nose before, and a capsule is the same width all the
## way up, so every nose was a sausage; the bridge is what makes it a nose.
##
## Each row is [tip radius, bridge radius, bridge length, tip height on the
## face, how far out, tip z scale, bridge lean in degrees]. Radii in head radii.
## The tip is about an eighth of the head across, as on the reference; the
## bridge is narrower than the tip in every row, by a little on the button ones
## and by half on the fine ones. Lean is how far the top of the bridge tips back
## into the head: more for a snub nose, less for one that stands proud.
const NOSE_LIBRARY := [
	[0.118, 0.092, 0.30, -0.13, 1.00, 1.05, 8.0],  # a small straight one
	[0.128, 0.100, 0.30, -0.14, 0.99, 0.95, 8.0],  # broader
	[0.108, 0.070, 0.26, -0.12, 1.01, 1.15, 10.0],  # short and fine
	[0.135, 0.095, 0.38, -0.16, 0.99, 1.00, 5.0],  # a big one
	[0.105, 0.078, 0.24, -0.11, 1.01, 1.00, 12.0],  # a neat short one, high on the face
	[0.138, 0.110, 0.30, -0.15, 0.98, 0.90, 8.0],  # broad and flat
	[0.112, 0.062, 0.42, -0.17, 1.00, 1.10, 2.0],  # long and thin, standing proud
	[0.120, 0.070, 0.28, -0.12, 1.03, 1.15, 16.0],  # a snub, tip tilted up and out
	[0.130, 0.060, 0.32, -0.14, 1.00, 1.00, 8.0],  # a wide tip on a narrow bridge
	# The button family: a ball and no bridge. Bridge radius zero means none.
	[0.135, 0.000, 0.00, -0.13, 1.00, 1.05, 0.0],  # the ball as it was
	[0.118, 0.000, 0.00, -0.14, 1.00, 1.05, 0.0],  # a smaller ball
	[0.105, 0.000, 0.00, -0.15, 1.01, 1.00, 0.0],  # a small ball
]
## A scale on the whole nose per style, applied to the moulded figure's nose
## too: the biggest bridged ones came out bigger than the owner wanted, and the
## buttons are left alone.
const NOSE_SCALE := [1.0, 0.95, 1.0, 0.86, 1.0, 0.88, 0.88, 1.0, 0.92, 1.0, 1.0, 1.0]
static func nose_scale(style: int) -> float:
	return float(NOSE_SCALE[posmod(style, NOSE_SCALE.size())])


static func _nose(appearance: SimAppearance, head_r: float) -> Node3D:
	var row: Array = NOSE_LIBRARY[posmod(appearance.nose_style, NOSE_LIBRARY.size())]
	var tip_r := head_r * float(row[0])
	var bridge_r := head_r * float(row[1])
	var bridge_len := head_r * float(row[2])
	var lean := deg_to_rad(float(row[6]))
	var mat := toy_material(appearance.nose_colour)
	var nose := Node3D.new()
	nose.name = "Nose"
	nose.position = Vector3(0.0, head_r * float(row[3]), head_r * float(row[4]))
	nose.scale = Vector3.ONE * nose_scale(appearance.nose_style)
	var tip := _sphere(tip_r, mat, true)
	tip.name = "Tip"
	tip.scale = Vector3(1.0, 1.0, float(row[5]))
	nose.add_child(tip)
	# The bridge starts inside the tip and runs up its axis, top tilted into
	# the head. A capsule's axis is Y, so a negative roll about X leans it back.
	# The face is nearly flat between nose and brow, so the lean is small and
	# the bridge sits a little proud of the tip's centre, or it is buried.
	if bridge_r <= 0.0:
		return nose
	var up := Vector3(0.0, cos(lean), -sin(lean))
	var bridge := _capsule(bridge_r, bridge_len, mat, true)
	bridge.name = "Bridge"
	bridge.rotation.x = -lean
	bridge.position = up * (bridge_len * 0.5 - tip_r * 0.4) + Vector3(0.0, 0.0, bridge_r * 0.4)
	nose.add_child(bridge)
	return nose


## Brows, moulded rather than drawn.
##
## In the reference these are the most characterful thing on the figure: thick
## rounded ridges in the man's hair colour, standing proud enough to catch the
## light along the top. Drawn flat on the face texture they were an ink line on a
## moulded head -- the one feature that stayed a drawing when everything around
## it had become an object.
##
## They are placed off the same unit grid the face texture is drawn in, so a brow
## lands exactly where the drawn one did: `SimFaceAtlas.brow_pose` is the single
## table, and `_pose_brows` turns its four numbers into a position, a roll and a
## scale. Children of the head, so a long face stretches them with everything
## else.
## Eyes, moulded rather than drawn, on the same unit grid the face is drawn in.
##
## Two unit spheres under an `Eyes` node, exactly as `_brows` does it: the shell
## arithmetic that lands a brow on this head lands an eye on it too, and the eye
## row is the datum that arithmetic was fitted to in the first place.
static func _eyes(head: Node3D, head_r: float) -> void:
	var node := Node3D.new()
	node.name = "Eyes"
	head.add_child(node)
	var unit := head_r * FACE_QUAD / SimFaceAtlas.GRID
	var mat := eye_material()
	var ink := pupil_material()
	for side in [-1.0, 1.0]:
		var bead := _sphere(unit, mat, true)
		bead.name = "Eye" + ("L" if side < 0.0 else "R")
		node.add_child(bead)
		# A child, so it goes wherever `_pose_eyes` puts the white and squashes
		# with it. Sat on the front of the ball rather than inside it: a pupil
		# printed on a sphere is a decal, one pressed onto it is a bead.
		var pupil := _sphere(unit * PUPIL_SIZE, ink, true)
		pupil.name = "Pupil" + ("L" if side < 0.0 else "R")
		# In towards the nose, never dead centre. `PUPIL_IN` has the argument.
		pupil.position = Vector3(
			-side * unit * PUPIL_IN, 0.0, unit * (1.0 - PUPIL_SIZE * 0.55))
		bead.add_child(pupil)


## Puts the beads where the drawing used to put the ovals.
##
## `SimFaceAtlas.eye_pose` is the table and this is the same two angles
## `_pose_brows` works in -- a place on a face is a yaw and a pitch, never an
## offset and a depth, because the head draws in as it rises.
##
## `EYE_PROUD` is the one number that is not shared with the brows: a brow is a
## ridge and stands off, an eye is set into the head and only its front shows.
## Sunk to the shell it disappears into the cheek at the outer edge, where the
## head has curved away from the sphere the shell is; standing a little proud is
## what the mould does anyway.
static func _pose_eyes(root: Node3D, face: int) -> void:
	var eyes := root.find_child("Eyes", true, false)
	if eyes == null:
		return
	var head_r: float = root.get_meta("head_r", 0.0)
	if head_r <= 0.0:
		return
	var pose := SimFaceAtlas.eye_pose(int(root.get_meta("eye_style", 0)), face)
	var radius := head_r * FACE_SHELL
	var size := head_r * FACE_QUAD
	var shut: bool = pose["shut"]
	# How far round each bead turns to face along the shell's radius. A built
	# face is flatter than the shell (`SimCharacterModel.EYE_TURN`): turned all
	# the way, the bead swings its nose-side rim out of the face.
	var turn: float = root.get_meta("eye_turn", 1.0)
	for child in eyes.get_children():
		var bead := child as MeshInstance3D
		if bead == null:
			continue
		# A shut eye is a crease the atlas draws; the bead would show through it.
		bead.visible = not shut
		if shut:
			continue
		var side := -1.0 if String(bead.name).ends_with("L") else 1.0
		var x_grid: float = 16.0 + side * float(pose["gap"]) * EYE_SPREAD * float(root.get_meta("eye_gap", 1.0))
		var yaw: float = (x_grid / SimFaceAtlas.GRID - 0.5) * size / radius
		var pitch: float = (SimFaceAtlas.EYE_ROW - float(pose["y"])) \
			/ SimFaceAtlas.GRID * size / radius
		bead.position = Vector3(
			sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) \
			* (radius + EYE_PROUD - size / SimFaceAtlas.GRID * EYE_DEPTH * EYE_SWELL * BROW_EYE_SINK * float(root.get_meta("brow", 0.0)))
		var tilt := -pitch + BROW_EYE_TILT * float(root.get_meta("brow", 0.0))
		bead.rotation = Vector3(tilt, yaw * turn, 0.0)
		# Flattened front to back: a ball on a cheek is a googly eye, and the
		# reference eye is a shallow dome with most of it inside the head.
		var rx := EYE_FLOOR_RX + (float(pose["rx"]) - EYE_FLOOR_RX) * EYE_VARY
		var ry := EYE_FLOOR_RY + (float(pose["ry"]) - EYE_FLOOR_RY) * EYE_VARY
		bead.scale = Vector3(
			rx * EYE_SWELL, ry * EYE_SWELL, EYE_DEPTH * EYE_SWELL)
		_pose_pupil(bead, float(pose["pupil"]))
		_pose_lid(bead, int(root.get_meta("lid_style", 0)), face)
		# Turned less about a point towards its outer edge (`EYE_PIVOT`): the
		# side by the temple stays near where the shell put it and the side by
		# the nose, the shoulder that stood out in profile, comes back.
		if turn != 1.0:
			var edge := Vector3(side * size / SimFaceAtlas.GRID * rx * EYE_SWELL * EYE_PIVOT, 0.0, 0.0)
			bead.position += Basis.from_euler(Vector3(tilt, yaw, 0.0)) * edge \
				- Basis.from_euler(Vector3(tilt, yaw * turn, 0.0)) * edge


static func _brows(head: Node3D, head_r: float, appearance: SimAppearance) -> void:
	var node := Node3D.new()
	node.name = "Brows"
	head.add_child(node)
	# A unit sphere in grid units, scaled to length and thickness when posed.
	var unit := head_r * FACE_QUAD / SimFaceAtlas.GRID
	var mat := matte_material(appearance.face_hair_colour)
	for side in [-1.0, 1.0]:
		# **A strip, not a bead.** An ellipsoid has no straight run in it, so a
		# brow made of one is a lozenge that tapers away at both ends and reads
		# as a smudge. Clay brows are rolled flat and laid on: they have a top
		# edge that stays at one height for most of their length, and that edge
		# is the whole of what makes a brow readable at this size.
		var bar := _slab(unit, mat)
		bar.name = "Brow" + ("L" if side < 0.0 else "R")
		node.add_child(bar)


## Puts the brows where the moment wants them. Called once at build and again on
## every expression change, which is what makes the expression read at all.
static func _pose_brows(root: Node3D, face: int) -> void:
	var brows := root.find_child("Brows", true, false)
	if brows == null:
		return
	var head_r: float = root.get_meta("head_r", 0.0)
	if head_r <= 0.0:
		return
	var pose := SimFaceAtlas.brow_pose(int(root.get_meta("brow_style", 0)), face,
		int(root.get_meta("brow_shape", 0)))
	var eye: Dictionary = SimFaceAtlas.EYE_STYLES[posmod(
		int(root.get_meta("eye_style", 0)), SimFaceAtlas.EYE_STYLES.size())]
	var half: float = pose["half"]
	var thick: float = pose["thick"]
	var gap: float = float(eye["gap"]) * float(root.get_meta("eye_gap", 1.0))
	# A brow ridge (`deform_head`) pushes the skull out under the bars, so the
	# bars stand off by the same amount or they sink into the forehead.
	var radius: float = head_r * (FACE_SHELL + BROW_PUSH * BROW_BAR_RIDE * float(root.get_meta("brow", 0.0)))
	# Grid y counts downward from the top of the face and the eye row is the
	# datum the whole face hangs off, so this is the same arithmetic the face
	# quad gets, one feature at a time.
	var y_grid: float = float(eye["y"]) - float(pose["lift"])
	# `tilt` is the rise at the ends over a run of `half`, which is an angle.
	var roll: float = atan2(float(pose["tilt"]), maxf(half, 0.001))
	var size := head_r * FACE_QUAD
	for child in brows.get_children():
		var bar := child as MeshInstance3D
		if bar == null or bar.name == &"BrowM":
			continue
		# A man with no brows has none to show until he needs them to shout with.
		bar.visible = half > 0.0
		if not bar.visible:
			continue
		var side := -1.0 if String(bar.name).ends_with("L") else 1.0
		var x_grid: float = 16.0 + side * gap
		# A place on the face is two angles, not an offset and an angle. Setting
		# the height as a straight drop is what lifted the brows off the skull:
		# the head draws in as it rises, and a brow held at the full radius a
		# third of the way up sits out in front of the forehead.
		var yaw: float = (x_grid / SimFaceAtlas.GRID - 0.5) * size / radius
		var pitch: float = (SimFaceAtlas.EYE_ROW - y_grid) / SimFaceAtlas.GRID * size / radius
		bar.position = Vector3(
			sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * radius
		# Roll in the plane of the face, then pitch up the head, then swing round
		# it. Godot's default euler order applies Z, then X, then Y -- which is
		# that order exactly, and lands the bar flat on the surface.
		bar.rotation = Vector3(-pitch, yaw, side * roll)
		bar.scale = Vector3(half * BROW_LONGER, thick * BROW_FATTER,
			thick * BROW_FATTER * BROW_DEPTH)

	# The monobrow's middle: a flat bar from one inner end to the other, laid
	# at the height the moment has dropped or raised those ends to, a little
	# thinner so the two brows still read through it.
	var mid := brows.find_child("BrowM", false, false) as MeshInstance3D
	if mid == null or half <= 0.0:
		return
	var reach: float = half * BROW_LONGER
	var inner: float = gap - reach * cos(roll)
	var mid_y: float = y_grid + reach * sin(roll)
	var mid_pitch: float = (SimFaceAtlas.EYE_ROW - mid_y) / SimFaceAtlas.GRID * size / radius
	mid.position = Vector3(0.0, sin(mid_pitch), cos(mid_pitch)) * radius
	mid.rotation = Vector3(-mid_pitch, 0.0, 0.0)
	mid.scale = Vector3(maxf(inner + reach * 0.3, 0.1), thick * BROW_FATTER * MONOBROW_THIN,
		thick * BROW_FATTER * BROW_DEPTH)


## How much thinner the monobrow's middle is than the brows either side of it.
const MONOBROW_THIN := 0.8
## Where the lid's middle sits on the bead, in bead radii, by `lid_style`:
## lower is heavier. Nothing at 0, which is no lid.
const LID_HIGH := [0.0, 0.72, 0.52]
## How far the moment moves a lid, in the same radii: despair throws the eyes
## open, anger narrows them.
const LID_BY_FACE := {
	SimAppearance.Face.DESPAIR: 0.30,
	SimAppearance.Face.ANGER: -0.10,
}


## The new face metas, read back by every pose: written once by either builder
## so the model and the primitives cannot disagree about a man's face.
static func set_face_metas(root: Node3D, appearance: SimAppearance) -> void:
	root.set_meta("eye_gap", appearance.eye_gap)
	root.set_meta("brow_shape", appearance.brow_shape)
	root.set_meta("lid_style", appearance.lid_style)
	root.set_meta("age_lines", appearance.age_lines)


## Bigger ears, or ears that stand out: every `Ear*` under the head scaled about
## its inner edge, so it grows away from the skull rather than into it. The
## model's ears carry their place in the mesh and the primitives' in the node,
## so the pivot is found from both.
static func shape_ears(head: Node, style: int) -> void:
	var k: Vector3 = SimAppearance.EAR_SCALES[posmod(style, SimAppearance.EAR_SCALES.size())]
	if k == Vector3.ONE:
		return
	for child in head.get_children():
		var ear := child as MeshInstance3D
		if ear == null or ear.mesh == null or not String(ear.name).to_lower().begins_with("ear"):
			continue
		var box := ear.mesh.get_aabb()
		var centre: Vector3 = ear.transform * box.get_center()
		var side := signf(centre.x)
		var pivot := centre - Vector3(side * box.size.x * 0.5 * ear.scale.x, 0.0, 0.0)
		ear.scale *= k
		ear.position = pivot + (ear.position - pivot) * k


## The monobrow's middle bar: the left brow again, under its own name, posed
## by `_pose_brows`.
static func add_monobrow(root: Node3D, appearance: SimAppearance) -> void:
	if appearance.brow_shape != SimAppearance.BrowShape.MONOBROW:
		return
	var left := root.find_child("BrowL", true, false) as MeshInstance3D
	if left == null:
		return
	var mid := left.duplicate() as MeshInstance3D
	mid.name = "BrowM"
	left.get_parent().add_child(mid)


## Lids: a cap of the man's own skin over the top of each bead, a child of it
## so it goes wherever the bead goes and hides when the eye is shut.
static func add_lids(root: Node3D, appearance: SimAppearance, skin: Material) -> void:
	if appearance.lid_style <= 0:
		return
	for bead in root.find_children("Eye?", "MeshInstance3D", true, false):
		var b := bead as MeshInstance3D
		var r: float = b.mesh.get_aabb().size.y * 0.5
		var lid := MeshInstance3D.new()
		lid.name = "Lid"
		var sphere := SphereMesh.new()
		sphere.radius = r
		sphere.height = r * 2.0
		lid.mesh = sphere
		lid.material_override = skin
		# Wider than the bead so its rim never shows past the lid's edge, and
		# deeper so it covers the pupil pressed onto the front.
		lid.scale = Vector3(1.14, 0.72, 1.32)
		b.add_child(lid)


static func _pose_lid(bead: MeshInstance3D, style: int, face: int) -> void:
	var lid := bead.get_node_or_null("Lid") as MeshInstance3D
	if lid == null:
		return
	var r: float = (lid.mesh as SphereMesh).radius
	var high: float = float(LID_HIGH[posmod(style, LID_HIGH.size())]) + float(LID_BY_FACE.get(face, 0.0))
	lid.position = Vector3(0.0, r * high, r * 0.06)


## The pupil, scaled for the moment with its front kept where it was: a ball
## grown about its own middle stands out of the eye by the difference.
static func _pose_pupil(bead: MeshInstance3D, k: float) -> void:
	for child in bead.get_children():
		var pupil := child as MeshInstance3D
		if pupil == null or not String(pupil.name).begins_with("Pupil"):
			continue
		if not pupil.has_meta("rest_scale"):
			pupil.set_meta("rest_scale", pupil.scale)
			pupil.set_meta("rest_z", pupil.position.z)
		var rest: Vector3 = pupil.get_meta("rest_scale")
		var front: float = pupil.mesh.get_aabb().end.z
		pupil.scale = rest * k
		pupil.position.z = float(pupil.get_meta("rest_z")) + front * (rest.z - pupil.scale.z)


## A jaw. One sphere is an egg: it tapers to the same point at the bottom as at
## the top, and a head does not. This is a second ellipsoid overlapping the lower
## half, fuller than the skull down the cheeks and the chin and back inside it
## above, which is a jaw rather than a second head.
##
## It stays inside `FACE_SHELL`, so the drawn mouth is never buried.
static func _jaw(head: Node3D, head_r: float, skin: Material) -> void:
	var jaw := _sphere(head_r, skin, true)
	jaw.name = "Jaw"
	# Tangent to the skull at the equator and progressively fuller below it. The
	# width was 1.02, which made it stand proud all the way up past the ears and
	# cross the skull at an angle: two smooth surfaces meeting at an angle leave a
	# lit crease, and on a bald man that crease ran across his face. At 1.0 it
	# crosses almost tangentially and the seam goes.
	jaw.position = Vector3(0.0, -head_r * 0.14, 0.0)
	jaw.scale = Vector3(1.0, 0.92, 0.99)
	head.add_child(jaw)


## The head's own mesh reshaped for the man: the jaw pushed out by
## `appearance.chin`, the brow pushed out by `appearance.brow`. Not shapes added
## to the head -- the vertices move, so whatever sits on that skin (the face
## patch, a beard) is pushed with it. At 0 nothing moves: the skull as moulded
## is the smallest chin and the smallest brow.
##
## The chin: every vertex in the front of the band from the chin up to the mouth
## moves forward and a little down, most at the chin and nothing by the mouth.
## The brow: a ridge across the front at brow height, fading above and below.
##
## `chin_y` is where the chin is in the mesh's own space and `head_r` sets the
## reach of both; the moulded figure and the primitives call it with their own
## numbers. Sizes are in head radii.
const CHIN_PUSH := 0.60
const CHIN_DROP := 0.18
const CHIN_BAND := 0.55
## Where the brow bars sit, measured: 0.337 up a 0.287 head.
const BROW_Y := 1.17
## The ridge falls away fast below, so it stops short of the eye, and slowly
## above, into the forehead.
const BROW_BELOW := 0.25
const BROW_ABOVE := 0.35
const BROW_PUSH := 0.20
## How far the brow bars stand off with the ridge, as a share of the push.
const BROW_BAR_RIDE := 0.6
## How far the eye beads sink under a full ridge, as a share of the bead's own
## half-depth -- a heavy brow is a deep-set eye. The bead is sixteen millimetres
## deep, so a sink written in head radii buried it whole.
const BROW_EYE_SINK := 0.35
## Radians the eye bead tips its front down under a full ridge: the socket
## under a brow faces down and forward, and a bead kept radial stood out of the
## cheek at its bottom edge.
const BROW_EYE_TILT := 0.12
static func deform_head(node: MeshInstance3D, head_r: float, chin_y: float, chin: float, brow: float) -> void:
	if (chin <= 0.01 and brow <= 0.01) or node == null or node.mesh == null:
		return
	var chin_push := Vector3(0.0, -CHIN_DROP, CHIN_PUSH) * head_r * chin
	var brow_push := Vector3(0.0, 0.0, BROW_PUSH) * head_r * brow
	var band := head_r * CHIN_BAND
	var brow_y := chin_y + head_r * BROW_Y
	var brow_below := head_r * BROW_BELOW
	var brow_above := head_r * BROW_ABOVE
	var reach := head_r * 0.6
	var source: Mesh = node.mesh
	var out := ArrayMesh.new()
	for i in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(i)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for k in verts.size():
			var v: Vector3 = node.transform * verts[k]
			# Only the front, fading in over the reach so the sides and back
			# are untouched.
			var w_z := smoothstep(0.0, reach, v.z)
			if w_z <= 0.0:
				continue
			var w_chin := 1.0 - smoothstep(chin_y, chin_y + band, v.y)
			var w_brow := 1.0 - smoothstep(0.0, brow_above if v.y > brow_y else brow_below, absf(v.y - brow_y))
			var d := (chin_push * w_chin + brow_push * w_brow) * w_z
			if d != Vector3.ZERO:
				verts[k] = node.transform.affine_inverse() * (v + d)
		arrays[Mesh.ARRAY_VERTEX] = verts
		# Procedural heads are SphereMeshes: triangle arrays, without the
		# ArrayMesh-only primitive query used by imported heads.
		var primitive := (source as ArrayMesh).surface_get_primitive_type(i) \
			if source is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES
		out.add_surface_from_arrays(primitive, arrays)
		out.surface_set_material(i, source.surface_get_material(i))
	node.mesh = out


## The same trick as the jaw, mirrored: the stretch that makes a head taller than
## wide also draws the crown to a point, and a skull is domed. This fills the top
## back out without making the head any taller.
static func _crown(head: Node3D, head_r: float, skin: Material) -> void:
	var crown := _sphere(head_r, skin, true)
	crown.name = "Crown"
	crown.position = Vector3(0.0, head_r * 0.12, 0.0)
	crown.scale = Vector3(1.0, 0.9, 0.99)
	head.add_child(crown)


## Ears: two small tabs where the head is widest. They cost two spheres and they
## are most of why the reference heads read as heads from the side.
##
## They have to stand clear of the jaw, which is wider than the skull at this
## height, and clear of the hair shell. Set at 0.94 they reached 1.03 and the jaw
## reached 1.01, so they were flush with the head and inside every cut but the
## bald one: thirteen men in fourteen had no ears at all.
static func _ears(head: Node3D, head_r: float, skin: Material) -> void:
	for side in [-1.0, 1.0]:
		var ear := _sphere(head_r * 0.17, skin, true)
		ear.name = "EarL" if side < 0.0 else "EarR"
		ear.position = Vector3(side * head_r * 0.96, -head_r * 0.1, -head_r * 0.05)
		ear.scale = Vector3(0.6, 1.0, 0.85)
		head.add_child(ear)


## Under the nose and clear of the mouth, in hair colour. Two of the six figures
## in the reference wear one.
static func _moustache(head: Node3D, head_r: float, appearance: SimAppearance) -> void:
	var mat := matte_material(appearance.face_hair_colour)
	# Two lobes rather than one bar, so it has a shape rather than a moustache
	# sticker.
	for side in [-1.0, 1.0]:
		# Wide and shallow, and set close under the nose. Deeper than this it
		# stops reading as a moustache and starts reading as a mouth -- a dark
		# curved mass where a mouth belongs is a scowl, whoever is wearing it.
		# Out at the face, not inside it. The skull at this height reaches about
		# 0.97 of a radius forward, so a lobe centred at 0.88 with a depth of 0.08
		# is buried except at its two widest points -- which showed as a pair of
		# dark dots either side of the mouth, like a smirk drawn on.
		var half := _sphere(head_r * 0.16, mat, true)
		half.position = Vector3(side * head_r * 0.13, -head_r * 0.26, head_r * 0.95)
		half.scale = Vector3(1.35, 0.36, 0.5)
		head.add_child(half)


# --- Hair -------------------------------------------------------------------
#
# Two numbers do most of it. The **radius** is how much hair there is: a few per
# cent over the skull is hair lying on the head, a fifth over is an afro. The
# **push back** is the hairline: the two spheres meet in a circle, and shoving
# the hair sphere backwards drags that circle up the forehead. Push a small shell
# far back and all that is left is a rim round the silhouette, which is a
# swimming cap; give every style volume instead and you get eleven afros.
#
# On top of the shell sit the pieces that make a style recognisable, which is
# what the reference actually varies: a cluster of **curls**, a **quiff** swept up
# at the front, **tufts** standing up, **sideburns** at the temples, a **peak** at
# the centre of the hairline, and a **mass** down the back.
#
# Every cut carries some volume -- a shell at least a tenth over the skull -- and
# the push back is raised to match so the hairline stays put. Hair that merely
# skims the head reads as paint on the scalp; the difference between a full cut
# and an afro is the curls on top of it, not the shell.
#
# The shell is also **flattened and lifted**, which is what gives it a bottom
# edge. A ball centred on the skull has one: a sphere pushed back to open the
# face still reaches down past the jaw everywhere behind the ears, so from behind
# there is no hairline at all -- the head is one solid ball of hair colour, and
# the ears are inside it. Squashed to `HAIR_SQUASH` and raised by `HAIR_LIFT`,
# the same sphere clears the skull below the nape and beside the ears, and its
# underside becomes the back hairline exactly the way its front already makes the
# front one. Long styles put their length back with `mass`, which is now a piece
# hanging below a hairline rather than more helmet.
#
# The limit on every row is the face. The drawn brows sit about a quarter of a
# head-radius above the middle of the face and the face shell is just outside the
# skull, so no row may reach past about 0.95 at that height. Lifting the shell
# puts its widest ring at about brow height, so that reach is now `radius - back
# - HAIR_BACK_EXTRA`, and the rule is `back >= radius - 1.00`.

## How flat the shell is, how far up it sits, and how much further back it goes
## to pay for the lift. The three move together: flattening alone bares the
## crown, lifting alone drags the front hairline down over the brows.
const HAIR_SQUASH := 0.72
const HAIR_LIFT := 0.24
## Raising the shell drags the hairline down the forehead, and this is what pays
## for it. It is a tax on every row, so it is the one number to reach for when the
## whole squad looks like it is receding: 0.05 put every hairline a tenth of a
## radius too high.
const HAIR_BACK_EXTRA := 0.0

## The nape: hair down the back of the neck, and **every cut has one**.
##
## The shell's underside was doing this job and it cannot. Flattened and lifted
## it clears the skull somewhere around a fifth of a radius below the eye line,
## which is *above the mouth* -- so a buzz cut, a bowl cut and a mullet all
## stopped at the same high chop across the back of the skull and read as a swim
## cap pulled on. Hair does not end there on anybody. It ends low on the neck,
## and the shortest cut in a barber's window still has a hairline down there.
##
## So the nape is its own piece, and it is **absolute rather than derived**: the
## same ellipsoid on every row, so the hairline lands in the same place whatever
## the cut on top is. The cut's own volume (`r` over 1) is added to its width and
## its depth only, which thickens the neck hair without moving the line -- across
## the whole library the hairline sits between -0.76 and -0.79 head radii, and
## the owner's band is the mouth (-0.39) to the chin (-1.06).
##
## It is pushed back far enough that it is inside the skull everywhere forward of
## the ear, which is what keeps it off the cheeks: a nape that reaches round the
## jaw is the curtain that made `long` read as a hood.
##
## Two numbers set the shape and they are solved, not guessed. `NAPE_CENTRE.z`
## and `NAPE_SEMI.z` are the pair that puts the back surface a fourteenth of a
## radius proud of the skull at the top of the neck and crossing back inside it
## at the hairline; move either and the line moves with it.
const NAPE_CENTRE := Vector3(0.0, -0.10, -0.487)
const NAPE_SEMI := Vector3(1.02, 0.72, 0.579)
## Where that puts the hairline. Not a knob -- it is read back off the two above
## and is here so `mass` can hang a length from it rather than from the head.
const NAPE_Y := -0.77
## How much of a cut's own volume goes into the neck hair, in width and depth. An
## afro's nape is thicker than a buzz cut's; neither one is longer.
##
## The width is nearly the whole of the cut's volume, and it has to be: a nape
## narrower than the shell above it leaves a ledge round the back of the head
## where the two meet, and a ledge reads as two pieces rather than one head of
## hair. At 1.02 plus 0.9 of the volume the widest row in the library is a
## hundredth of a radius inside the skull at the ear, which is the limit.
const NAPE_WIDE := 0.9
const NAPE_DEEP := 0.6

## How far below the nape a `mass` of 1 hangs, in head radii.
##
## The mass used to be measured from the head and reached about a quarter of a
## radius below the jaw, which was barely past where the *short* cuts now end.
## With a hairline on every man, a long style only reads as long by clearing it,
## so the mass is measured **from the nape line down** and this is the rate.
const MASS_DROP := 0.80
## Where the top of the mass sits, high enough to be buried in the nape so no
## seam opens between the two.
const MASS_TOP := 0.10
## Half-width and half-depth of the mass, and how much of each a longer style
## adds. Narrow on purpose: the old mass was two thirds of a head across and
## bulged past the jaw on both sides, which is why `collar length` and `long`
## came out as beanies with a chin strap. Hair hanging down a neck is narrower
## than the head it grew on.
const MASS_WIDE := 0.52
const MASS_DEEP := 0.50
const MASS_WIDE_PER_MASS := 0.08
## How far the mass leans back, in radians per unit of length.
##
## Below the chin there is a shirt, and a mass hung straight down from the nape
## goes *into* it: at collar length the whole hem and every lock on it was
## buried in the back of the jersey and the style ended at the collar like a
## short one. Hair lies on a back, so the piece is tilted about its own middle
## -- the top stays inside the nape, the hem swings clear of the shoulders.
const MASS_TILT := 0.20

const HAIR_LIBRARY := [
	{"r": 0.0, "name": "bald"},
	{"r": 1.12, "up": 0.08, "back": 0.20, "name": "cropped"},
	{"r": 1.14, "up": 0.07, "back": 0.21, "burns": true, "name": "short back and sides"},
	{"r": 1.16, "up": 0.06, "back": 0.22, "peak": true, "name": "a bowl cut with a point"},
	{"r": 1.18, "up": 0.05, "back": 0.22, "burns": true, "name": "heavier, with sideburns"},
	{"r": 1.14, "up": 0.12, "back": 0.20, "quiff": true, "name": "a quiff"},
	{"r": 1.10, "up": 0.08, "back": 0.18, "curls": 12, "name": "curly"},
	# The reference perm: a heavy ring of fat lobes carried down past the ears.
	{"r": 1.10, "up": 0.10, "back": 0.18, "curls": 16, "curl_r": 0.40,
		"curl_skirt": true, "name": "a big curly head"},
	{"r": 1.14, "up": 0.06, "back": 0.21, "quiff": true, "burns": true, "name": "swept over"},
	# Thinned on top and shorter in the shell. As one smooth wide shell over one
	# smooth mass the pair read as beanies, and the shell was most of it: at 1.14
	# and 1.16 the widest ring hung past the temple to below the mouth on both
	# sides, which is a chin strap. The length is `mass` now.
	#
	# `art/toy/hair.py` gives these two a parting as well. This builder has no
	# way to cut one -- two lobes stood on the crown to make a valley came out as
	# a pair of buns -- so the rows part in the model and do not here. The index
	# is the contract; the parameters are not.
	# `r` is down from 1.14 and 1.16. On a shell this wide the widest ring is out
	# past the skull at the temple and hangs to below the mouth on both sides, so
	# head on the cut was two flaps framing the face -- the chin strap that, with
	# the smooth crown above it, made the pair read as knitwear. The length these
	# rows want is `mass`, and it is a piece hanging behind the neck, not more
	# shell.
	{"r": 1.09, "up": 0.06, "back": 0.20, "sy": 0.86, "mass": 1.0, "name": "collar length"},
	{"r": 1.11, "up": 0.05, "back": 0.22, "sy": 0.86, "mass": 1.35, "burns": true, "name": "long"},
	{"r": 1.10, "up": 0.11, "back": 0.25, "burns": true, "name": "receding"},
	{"r": 1.11, "up": 0.10, "back": 0.22, "sy": 0.94, "peak": true, "name": "thin on top"},
	{"r": 1.14, "up": 0.08, "back": 0.21, "tufts": 4, "name": "tousled"},
	# Short on top, long at the back, and sideburns to finish it.
	{"r": 1.10, "up": 0.07, "back": 0.22, "mass": 1.45, "burns": true, "name": "a mullet"},
	# Combed back off a slightly high forehead, with the dome on top carrying the
	# sweep. Two things this row cannot do: shrink the shell, which sinks its top
	# to the skull and leaves a bald man with a rim, or push it much further back,
	# which takes the hairline up to the crown and leaves the same man.
	{"r": 1.12, "up": 0.06, "back": 0.21, "slick": true, "name": "slicked back"},
	{"r": 1.13, "up": 0.05, "back": 0.22, "slick": true, "burns": true, "name": "slicked, with burns"},
	# Going. Dropping the shell below its usual lift takes it off the front and the
	# top and leaves the hair round the sides and the back.
	#
	# One row of this, not two. A squad already has a bald man, a receding one and
	# a thin-on-top one, and a squad with many more men losing their hair is a
	# squad of veterans.
	{"r": 1.13, "up": -0.05, "back": 0.22, "burns": true, "name": "thinning"},
	# The rows below are `art/toy/hair.py`'s and this builder only approximates
	# them: the index is what has to agree, so a man keeps his cut whichever
	# builder drew him.
	{"r": 1.08, "up": 0.08, "back": 0.20, "name": "buzz cut"},
	{"r": 1.12, "up": -0.05, "back": 0.22, "burns": true, "name": "horseshoe: bald on top"},
	{"r": 1.12, "up": 0.06, "back": 0.21, "slick": true, "mass": 1.2, "name": "ponytail"},
	{"r": 1.18, "up": 0.10, "back": 0.20, "name": "undercut"},
	{"r": 1.16, "up": 0.10, "back": 0.20, "sy": 0.80, "name": "flat top"},
	# A ball of hair the head is pushed into, which is what the owner asked for
	# and what an afro is. Every other row is the flattened, lifted shell, and
	# flattening is the one thing this shape must not have: squashed to 0.72 it
	# came out as a wide low cap and the volume that makes an afro was gone. It
	# also broke the row's own hairline rule -- `back` 0.16 against `r` 1.24 put
	# the fringe on the brows. `ball` keeps the sphere round and the push back
	# pays for the whole radius instead of part of it.
	{"r": 1.30, "up": -0.12, "back": 0.46, "ball": true, "name": "afro"},
	{"r": 1.18, "up": 0.05, "back": 0.20, "mass": 0.8, "name": "shaggy"},
	# The four parting rows. **They have no parting in this builder**, and two of
	# them are still identical to the other two: a groove along the crown is not
	# a thing a stack of spheres can cut. `art/toy/hair.py` parts them, which is
	# what ships. Recorded rather than hidden.
	{"r": 1.14, "up": 0.07, "back": 0.20, "sy": 0.86, "name": "centre parting, short"},
	{"r": 1.16, "up": 0.05, "back": 0.20, "sy": 0.86, "mass": 0.85, "name": "centre parting, curtains"},
	{"r": 1.14, "up": 0.07, "back": 0.20, "sy": 0.86, "name": "side parting, short"},
	{"r": 1.16, "up": 0.05, "back": 0.20, "sy": 0.86, "mass": 1.0, "name": "side parting, long"},
]


static func _hair(appearance: SimAppearance, head_r: float) -> Node3D:
	var style: Dictionary = HAIR_LIBRARY[posmod(appearance.hair_style, HAIR_LIBRARY.size())]
	var shell_r: float = style.get("r", 0.0)
	if shell_r <= 0.0:
		return null
	var mat := matte_material(appearance.hair_colour)
	var root := Node3D.new()
	root.name = "Hair"

	var up: float = style.get("up", 0.08)
	var back: float = style.get("back", 0.18)
	# A `ball` row keeps its sphere round: the flattening is what the shape is
	# specifically not. Everything else is the flattened, lifted shell.
	var ball: bool = style.get("ball", false)
	var shell := _sphere(head_r * shell_r, mat, true)
	shell.position = Vector3(
		0.0, head_r * (up + HAIR_LIFT), -head_r * (back + HAIR_BACK_EXTRA))
	shell.scale = Vector3(1.0, float(style.get("sy", 1.0)) * (1.0 if ball else HAIR_SQUASH), 1.0)
	root.add_child(shell)

	# The neck, on every cut. See `NAPE_CENTRE`.
	var thick: float = maxf(shell_r - 1.0, 0.0)
	var nape := _sphere(head_r, mat, true)
	nape.position = NAPE_CENTRE * head_r
	nape.scale = Vector3(
		NAPE_SEMI.x + thick * NAPE_WIDE,
		NAPE_SEMI.y,
		NAPE_SEMI.z + thick * NAPE_DEEP)
	root.add_child(nape)

	# Curls: a ring of them round the crown and a couple on top. Nine spheres and
	# the head is unmistakable, which no amount of shaping one sphere achieves.
	#
	# Bigger and more numerous than they were, against the owner's reference: a
	# perm there is a dozen and a half fat lobes, each about a fifth of the head
	# across, not a sparse ring of small ones. Small curls at this count read as
	# gravel on the scalp.
	var curls: int = style.get("curls", 0)
	if curls > 0:
		var curl_r: float = style.get("curl_r", 0.34)
		for i in curls:
			var a := TAU * float(i) / float(curls)
			# Alternated by distance round the ring rather than by index, so a curl
			# and its mirror get the same treatment. Counted by index with an odd
			# number of curls -- nine and thirteen, both of them -- the two halves
			# of the head came out different.
			var out := mini(i, curls - i) % 2 == 0
			var ring: float = 0.82 if out else 0.68
			var lift: float = 0.52 if out else 0.78
			_add_lump(root, head_r, curl_r, mat,
				Vector3(sin(a) * ring, lift, cos(a) * ring - back * 0.6))
		_add_lump(root, head_r, curl_r * 1.05, mat, Vector3(0.0, 1.05, -back * 0.6))

		# The skirt: a second ring lower down, which is what makes a perm rather
		# than a curly cap. In the reference the mass comes down past the ears to
		# about the jaw and frames the face; ours stopped above the brow, so it
		# was hair sitting on top of a head.
		#
		# The front is left out of it -- `cos(a)` positive is towards the face --
		# because a curl there is not a fringe, it is a hand over the eyes.
		if style.get("curl_skirt", false):
			for i in curls:
				var a2 := TAU * float(i) / float(curls)
				if cos(a2) > 0.35:
					continue
				_add_lump(root, head_r, curl_r * 0.9, mat,
					Vector3(sin(a2) * 0.88, -0.10, cos(a2) * 0.88 - back * 0.5))

	# A quiff: hair swept up off the front of the hairline. One lobe on top of the
	# shell is a ball resting on a head and reads as nothing at all. Three across
	# the front, tallest and furthest forward in the middle and falling away to
	# either side, is a front with a shape to it.
	if style.get("quiff", false):
		# The whole top of the head, filled with lobes that get taller and bigger
		# towards the front, so the hair swells forward and breaks over the brow.
		#
		# Anything less than the whole top fails the same way twice over. A single
		# lobe at the hairline is a ball resting on a head. A row of three is a
		# ball resting on a head as well, because the two outer ones sit under the
		# surface of the shell and only the middle one ever shows. What makes a
		# quiff read is not the lump at the front, it is that the hair behind the
		# lump rises to meet it.
		#
		# Each lobe is placed by where its top should come, not by where its middle
		# goes: the back row is set flush with the shell so the fill starts
		# invisibly, and every row after it stands that much prouder.
		# Four rows of five, small and heavily overlapped. Nine bigger ones covered
		# the same shape but each was its own bump: it is the count that makes a
		# mass, not the size, and stretching a few lobes wide enough to touch only
		# turns nine bumps into nine ridges.
		# One wide, flattened mass swept up over the front of the crown, rather
		# than a grid of lobes.
		#
		# The grid was five lobes across by four back, and however much they were
		# overlapped the top of the head came out scalloped -- five distinct buds
		# in a row, which reads as a topknot. Overlapping spheres still meet in a
		# valley, and a valley on a crown is a bud either side of it. The note
		# that a single lobe is "a ball resting on a head" was written about a
		# small one placed at the hairline; a wide flat one that starts inside the
		# shell at the back and rises out of it at the front is a sweep, and the
		# shell hides where it begins.
		var sweep := _sphere(head_r * 0.52, mat, true)
		sweep.position = Vector3(0.0, head_r * 0.74, head_r * 0.16)
		sweep.scale = Vector3(1.14, 0.62, 1.0)
		root.add_child(sweep)
		# The break over the brow: a smaller mass further forward and higher, so
		# the front edge stands up rather than tapering away to the hairline.
		var crest := _sphere(head_r * 0.34, mat, true)
		crest.position = Vector3(0.0, head_r * 0.86, head_r * 0.40)
		crest.scale = Vector3(1.18, 0.72, 0.9)
		root.add_child(crest)

	# Swept back instead: a low wide dome over the crown, running to the back of
	# the head. With the hairline pushed well up the forehead it reads as hair
	# combed back off the face rather than hair grown forward over it.
	if style.get("slick", false):
		var slick := _sphere(head_r * 0.42, mat, true)
		slick.position = Vector3(0.0, head_r * 0.86, -head_r * 0.42)
		slick.scale = Vector3(1.15, 0.75, 1.9)
		root.add_child(slick)

	# Tufts: hair that will not lie flat. Wide, shallow and set low enough to
	# break the shell rather than sit on it.
	#
	# At a radius of 0.26 centred at 0.9 these cleared the top of the shell by up
	# to a tenth of a radius, as four separate spheres on a ring -- which is not a
	# tousled head, it is four buds on a crown. Flattened and dropped so their
	# tops run just about level with the shell, the same four lumps read as a
	# surface that is not smooth, which is all a tuft has to do.
	var tufts: int = style.get("tufts", 0)
	for i in tufts:
		var a := TAU * (float(i) / float(maxi(tufts, 1)))
		var high := mini(i, tufts - i) % 2
		_add_lump(root, head_r, 0.23, mat,
			Vector3(sin(a) * 0.42, 0.82 + 0.06 * float(high), cos(a) * 0.42 - back * 0.5),
			Vector3(1.3, 0.62, 1.3))

	# Sideburns: a tab in front of each ear.
	if style.get("burns", false):
		for side in [-1.0, 1.0]:
			var burn := _sphere(head_r * 0.2, mat, true)
			burn.position = Vector3(side * head_r * 0.86, -head_r * 0.16, head_r * 0.2)
			burn.scale = Vector3(0.55, 1.3, 0.9)
			root.add_child(burn)

	# A widow's peak at the centre of the hairline.
	if style.get("peak", false):
		var peak := _sphere(head_r * 0.3, mat, true)
		peak.position = Vector3(0.0, head_r * 0.42, head_r * 0.62)
		peak.scale = Vector3(1.0, 0.5, 0.5)
		root.add_child(peak)

	# The mass down the back of the neck, which is most of what the match camera
	# sees of a long style. The number is how long, measured **down from the nape
	# line** rather than from the head: 1 is collar length, and much past 1.5 it
	# is a cape.
	var mass: float = style.get("mass", 0.0)
	if mass > 0.0:
		var bottom: float = NAPE_Y - MASS_DROP * mass
		var mid: float = (MASS_TOP + bottom) * 0.5
		var reach: float = (MASS_TOP - bottom) * 0.5
		var wide: float = MASS_WIDE + MASS_WIDE_PER_MASS * mass
		# One node carries the piece and everything hung on it, so the tilt is
		# applied once and the locks cannot come adrift from the hem they are on.
		# Hung from its top edge, not swung about its middle. About the middle the
		# tilt takes the top of the piece forward by as much as it takes the hem
		# back, and on a long row that put the upper half of the mass out over the
		# ear -- the curtain down the cheek that this pass is here to remove.
		var tail := Node3D.new()
		tail.name = "Tail"
		tail.position = Vector3(0.0, head_r * MASS_TOP, NAPE_CENTRE.z * head_r)
		tail.rotation = Vector3(MASS_TILT * mass, 0.0, 0.0)
		root.add_child(tail)
		var back_hair := _sphere(head_r, mat, true)
		back_hair.position = Vector3(0.0, head_r * (mid - MASS_TOP), 0.0)
		back_hair.scale = Vector3(wide, reach, MASS_DEEP)
		tail.add_child(back_hair)

	return root


static func _add_lump(
	root: Node3D, head_r: float, radius: float, mat: Material, at: Vector3,
	shape := Vector3.ONE
) -> void:
	var lump := _sphere(head_r * radius, mat, true)
	lump.position = at * head_r
	lump.scale = shape
	root.add_child(lump)


static func _accessory(
	appearance: SimAppearance,
	head_r: float,
	head: Node3D,
	kit: PackedColorArray
) -> void:
	match appearance.accessory:
		"headband":
			# A band has to be cut to the head at the height it is worn, and the
			# head is a ball: at six tenths up, the skull is only eight tenths of
			# a radius across. A band of 0.92 there stands a tenth of a radius off
			# the skull all the way round and reads as a halo hanging in front of
			# the forehead, which is what this was doing.
			# Below the hairline as well as above the brows. Raised to 0.55 it was
			# inside the hair on every cut that has any, and all that showed was a
			# sliver of kit colour across the forehead like a scratch.
			var band := _band(head_r * 0.93, head_r * 0.14, toy_material(kit[0]))
			band.position = Vector3(0.0, head_r * 0.40, 0.0)
			head.add_child(band)
		_:
			pass


## Swaps the expression and keeps the man's own face under it. The style indices
## were written onto the figure when it was built, because the sim side of this
## call knows an animation state and nothing else.
static func set_expression(player_root: Node3D, face: int) -> void:
	var quad := player_root.find_child("Face", true, false) as MeshInstance3D
	if quad == null:
		return
	var mat := quad.material_override as StandardMaterial3D
	if mat == null:
		return
	dress_face(mat, face,
		int(player_root.get_meta("eye_style", 0)),
		int(player_root.get_meta("mouth_style", 0)),
		int(player_root.get_meta("age_lines", 0)))
	# The brows are geometry now, so swapping the texture is only half of it.
	_pose_brows(player_root, face)
	_pose_eyes(player_root, face)


# --- Primitives -------------------------------------------------------------


static func _capsule(
	radius: float, height: float, material: Material, smooth := false
) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = maxf(height, radius * 2.05)
	mesh.radial_segments = HEAD_SEGMENTS if smooth else SEGMENTS
	mesh.rings = HEAD_RINGS if smooth else RINGS
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	return node


## A cube of half-extent `half`, so it scales the same way `_sphere` does.
static func _slab(half: float, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * (half * 2.0)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	return node


static func _sphere(radius: float, material: Material, smooth := false) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = HEAD_SEGMENTS if smooth else SEGMENTS
	mesh.rings = HEAD_RINGS if smooth else RINGS
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	return node


## A tapered cylinder: the body shape a toy figure is actually made of.
##
## A cylinder is the wrong primitive for anything that is not a tube. Straight
## sides fixed the ball-in-a-shirt problem and immediately created a worse one --
## a figure assembled from constant-radius tubes reads as plumbing, because
## nothing on a body is the same width all the way up. One radius at each end and
## it is a torso again.
##
## Pair it with `DEPTH` on the mesh, below: a body is wider than it is deep, and
## a circular cross-section is the other half of why a tube reads as a tube. Half
## a centimetre of squash does more than any amount of shaping the profile.
static func _taper(
	top_radius: float, bottom_radius: float, height: float, material: Material
) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = HEAD_SEGMENTS
	mesh.rings = 1
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	return node


## A band round something: a short upright cylinder.
static func _band(radius: float, height: float, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = HEAD_SEGMENTS
	mesh.rings = 1
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	return node


static func _box(size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	return node


## The drawn face, bent round the skull in both axes.
##
## A flat plate is right head-on and wrong from anywhere else. At three-quarters
## -- which is the angle the match camera actually holds -- the features slide
## towards the near edge of the plate and the far brow drifts off the cheek.
##
## **It used to be bent round the vertical axis only**, on the reasoning that the
## head yaws far more than it nods and that a vertical bend would have to clear
## the jaw. The first half was true and the second was not: at a constant radius
## of 1.02 the patch clears the jaw everywhere, because the jaw is inside 0.95 at
## every height the face covers. What the single bend actually did was stand the
## top and bottom edges of the face off a round head -- a strip 1.5 radii tall
## held at 1.02 all the way down, where the skull at the chin has drawn in to
## 0.66. That is a third of a radius of daylight, and from any angle but straight
## on it read as a plate held in front of the face.
##
## The eye row is put on the equator by shifting the *pitch* the patch is drawn
## through, not by sliding the node down afterwards: a curved patch translated
## down its own axis stops touching the sphere, which is the same bug again.
##
## It sits a little outside the skull so nothing underneath can poke through, and
## it is drawn on both sides because the back of it is inside the head.
static func _face_shell(head_r: float, appearance: SimAppearance) -> MeshInstance3D:
	var size := head_r * FACE_QUAD
	var radius := head_r * FACE_SHELL
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var v_eye := SimFaceAtlas.EYE_ROW / SimFaceAtlas.GRID
	for j in FACE_ROWS + 1:
		var v := float(j) / float(FACE_ROWS)
		# Arc length, not chord, on both axes, so the features keep the spacing
		# they were drawn with. The eye row lands at pitch zero -- the equator.
		var pitch: float = (v_eye - v) * size / radius
		for i in FACE_COLUMNS + 1:
			var u := float(i) / float(FACE_COLUMNS)
			var yaw: float = (u - 0.5) * size / radius
			var at := Vector3(
				sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
			verts.push_back(at * radius)
			uvs.push_back(Vector2(u, v))
			normals.push_back(at)
	var stride := FACE_COLUMNS + 1
	for j in FACE_ROWS:
		for i in FACE_COLUMNS:
			var a := j * stride + i
			indices.append_array([
				a, a + stride, a + 1,
				a + 1, a + stride, a + stride + 1])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var node := MeshInstance3D.new()
	node.mesh = mesh
	# Lit, and lit exactly like the skull it lies on.
	#
	# This was unshaded, which is what a decal is. On a head that shades from the
	# sun and darkens in its own creases, a face that ignores both is a sticker
	# stuck to a moulded object -- brightest where the cheek is turning away, and
	# unmoved when the man walks into shade. The reference has no such patch: the
	# eyes and the mouth are part of the moulding and go dark with the rest of it.
	#
	# `toy_material` rather than `flat_material` for the same reason. The head
	# carries a sheen; a matte patch across the front of a glossy skull is the
	# same tell one step quieter.
	var m := face_material()
	dress_face(m, SimAppearance.Face.NEUTRAL,
		appearance.eye_style, appearance.mouth_style, appearance.age_lines)
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
