class_name SimCharacterModel
extends RefCounted
## Where a figure comes from: a built model if there is one for his body, and
## the procedural figure if there is not (PLAN.md §9.1).
##
## This is the seam between the identity layer and the art. `WorldGen` writes a
## man's body type, height and build into the low bits of his `appearance_seed`
## (`WorldLook` says why); this reads them back, and either hands the seed to
## `SimCharacterBuilder` -- the primitives that have always drawn the game -- or
## instantiates the Blender model for that body type.
##
## **It falls back silently and always works.** With no models on disk every
## figure is the procedural one, exactly as before, so the two can be built in
## either order and a half-finished model library breaks nothing. Drop a
## `body_giant.glb` into `res://presentation/models/` and the giants use it while
## everybody else carries on as they were.
##
## The call sites use `appearance_for` where they used `SimAppearance.from_seed`
## and `build` where they used `SimCharacterBuilder.build`, and nothing else in
## the view changes.

const MODEL_DIR := "res://presentation/models"

## Height the models are authored at, in metres. A figure is scaled by his own
## height over this, so the rig is built once at an ordinary size.
const REFERENCE_HEIGHT := 1.78

## The radius the model's face is drawn on, in the model's own space.
##
## `SimCharacterBuilder` lays the atlas and poses the brows on a sphere of
## `head_r * FACE_SHELL`, and a built model has no way to say what its own is --
## so this is the number `art/toy/figure.py` builds to, and that script prints it
## on every export. If the two ever drift the brows drift off the face with them.
const MODEL_HEAD_R := 0.2869

## How far round an eye bead turns to face along the shell it is posed on, on
## this head. `_pose_eyes` aims each bead along a radius of a sphere, and the
## model's face is a rounded box -- at the eye its own surface is turned about
## half as far as the sphere's -- so a bead turned all the way swings its wide
## nose-side rim forward out of the face, which is most of the white standing
## proud in profile. `SimCharacterBuilder.EYE_DEPTH` has the numbers and
## `tools/_eye_probe.gd` measures them.
const EYE_TURN := 0.7

## What fraction of its height the model's own bare skull is, chin to crown.
## `art/toy/figure.py:SKULL` is where it comes from: 0.630 to 0.950.
const MODEL_HEAD_FRACTION := 0.32

## Where the shirt number goes, in the model's own fractions of height.
## `art/figure/rig.py` puts the `Spine` pivot at 0.335 and `art/toy/figure.py`
## runs the shirt from a hem at 0.380 to a collar at 0.626, so this is between
## the shoulder blades with the collar clear above it.
const SPINE_AT := 0.335
const NUMBER_AT := 0.478
## The shirt's own half-depth there is 0.086 of height; a few millimetres more
## and the label never sinks into the weave as the man turns.
const NUMBER_BACK := 0.086 * REFERENCE_HEIGHT + 0.006
## 128 px of font at this many metres a pixel is a digit about 14 cm tall, which
## is what the references wear.
const NUMBER_PIXEL_SIZE := 0.0016

## Material slots, in the order the Blender file has to declare them. Index is
## the slot; a model with fewer slots keeps its authored colours for the rest.
const SLOT_SHIRT := 0
const SLOT_SHORTS := 1
const SLOT_TRIM := 2
const SLOT_SKIN := 3
const SLOT_HAIR := 4
const SLOT_BOOT := 5

## The slot each material name maps to. **Name, not index.** The index order in
## `docs/THE_MODELS.md` cannot survive the trip: a part is one moulding and one
## colour, so it carries one material, and glTF drops the slots a mesh does not
## use -- every part would arrive with its single surface at index 0 and be
## painted shirt-coloured. A name survives, and it is what `art/export.py`
## writes. Index is still the fallback for a model that uses no known name.
##
## A name that is not here keeps the colour it was authored in, which is what
## the eyes want: `ink` is black in every kit.
const SLOT_NAMES := {
	"shirt": SLOT_SHIRT, "shorts": SLOT_SHORTS, "trim": SLOT_TRIM,
	"skin": SLOT_SKIN, "hair": SLOT_HAIR, "boot": SLOT_BOOT,
}

## Which `AccessoryN` mesh each accessory is, in a model that has them -- the
## distance-field export's. `art/model.py` writes the headband as `BandNN`
## instead, one per cut. `SimAppearance.ACCESSORIES` holds repeats of "none" to
## weight the draw, so the list itself is not the index.
const ACCESSORY_INDEX := {"none": -1, "headband": 0}

## Set false to draw every figure procedurally whatever is on disk -- the
## comparison you want while a model is being judged against the primitives.
static var models_enabled := true

## Whether a body type's model has already been looked for, so a missing file
## costs one `ResourceLoader.exists` per run rather than one per player.
static var _model_cache := {}


static func model_path(body_type: int) -> String:
	# The buff man is the standard mould with the torso and the limbs widened
	# in `_shape_body`; there is no file for him.
	var name := WorldLook.type_name(WorldLook.STANDARD if body_type == WorldLook.BUFF else body_type)
	return "%s/body_%s.glb" % [MODEL_DIR, name]


## Is there a model for this body? Cached, because it is asked 22 times a match
## and the answer cannot change while the game is running.
static func has_model(body_type: int) -> bool:
	if not models_enabled:
		return false
	if not _model_cache.has(body_type):
		var found := ResourceLoader.exists(model_path(body_type))
		_model_cache[body_type] = found
		if not found:
			# **Said once, out loud.** The fallback is the right behaviour and it
			# is completely silent, which is how an afternoon goes on a figure
			# nobody is actually looking at: a `.glb` that failed to export, or
			# one Godot has not imported yet, and the game draws the primitives
			# and says nothing. `godot --headless --import` is usually the answer.
			print("no model for %s at %s -- drawing the primitives" % [
				WorldLook.type_name(body_type), model_path(body_type)])
	return bool(_model_cache[body_type])


## The appearance for a seed, with the record's body applied.
##
## A drop-in for `SimAppearance.from_seed`. The seed's free bits still decide
## the face, the hair and the skin; the packed bits overrule the height and the
## build, which is how a man the record says is 2.04 m stops being drawn as an
## ordinary one. An unpacked seed is returned untouched.
static func appearance_for(seed_value: int, height := NAN) -> SimAppearance:
	var appearance := SimAppearance.from_seed(seed_value)
	if not WorldLook.is_packed(seed_value):
		# A quick-match man has no record, and the sim drew his height
		# (`SimPlayer.height`): the figure is drawn at the one he plays at.
		if not is_nan(height):
			appearance.height = height
			appearance.settle_head()
		return appearance
	appearance.height = WorldLook.height_of(seed_value)
	appearance.build = WorldLook.build_of(seed_value)
	# The head was damped against the drawn height; the record's is the one
	# that counts. Without this a packed giant's head was sized for a random
	# man's body.
	appearance.settle_head()
	return appearance


## The figure. A drop-in for `SimCharacterBuilder.build` that takes the seed as
## well, because the body type rides in it.
static func build(seed_value: int, appearance: SimAppearance, kit: PackedColorArray, shirt_number := 0) -> Node3D:
	var body_type := body_type_of(seed_value, appearance)
	if not has_model(body_type):
		return SimCharacterBuilder.build(appearance, kit, shirt_number)

	var scene: PackedScene = load(model_path(body_type))
	var root := scene.instantiate() as Node3D
	if root == null:
		# A model that will not instantiate is a broken asset, not a reason to
		# put nobody on the pitch.
		push_warning("model for %s did not instantiate; drawing the primitives" % WorldLook.type_name(body_type))
		return SimCharacterBuilder.build(appearance, kit, shirt_number)
	root = _unwrap(root)
	root.name = "Player"
	root.scale = Vector3.ONE * (appearance.height / REFERENCE_HEIGHT)
	_paint(root, appearance, kit)
	_choose_variant(root, "Hair", appearance.hair_style)
	# The part of a cut that swings on its own node, numbered as the cut is.
	_choose_variant(root, "Tail", appearance.hair_style)
	_choose_variant(root, "Accessory", int(ACCESSORY_INDEX.get(appearance.accessory, -1)))
	# The headband is one per cut, fitted over it (`art/toy/hair.py:band`) and
	# numbered as the cut is: sized to the skull, it came through the hair.
	_choose_variant(root, "Band", appearance.hair_style if appearance.accessory == "headband" else -1)
	_choose_variant(root, "Nose", appearance.nose_style)
	_dress_nose(root, appearance)
	_choose_variant(root, "Moustache", appearance.moustache_style)
	_choose_variant(root, "Beard", appearance.beard_style)
	_dress_stubble(root, appearance)
	_dress_face_hair(root, appearance)
	# The face and the brows are the whole of a man's identity at this size, and
	# they are the same code for a model as for the primitives: the metas below
	# are what `SimCharacterBuilder.set_expression` and `_pose_brows` read.
	root.set_meta("brow_style", appearance.brow_style)
	root.set_meta("eye_style", appearance.eye_style)
	root.set_meta("mouth_style", appearance.mouth_style)
	root.set_meta("head_r", MODEL_HEAD_R)
	root.set_meta("eye_turn", EYE_TURN)
	SimCharacterBuilder.set_face_metas(root, appearance)
	_shape_head(root, appearance, body_type)
	_shape_body(root, appearance, body_type)
	_chin(root, appearance)
	_dress_face(root, appearance)
	_dress_eyes(root)
	var head := root.find_child("Head", true, false)
	if head != null:
		SimCharacterBuilder.shape_ears(head, appearance.ear_style)
	SimCharacterBuilder.add_monobrow(root, appearance)
	SimCharacterBuilder.add_lids(root, appearance,
		SimCharacterBuilder.toy_material(appearance.skin))
	set_expression(root, appearance.face)
	_number(root, kit, shirt_number)
	return root


## The keeper's gloves: his hands and thumbs in `SimPalette.GLOVES` and a size
## up, over whichever figure he is. The kit (`SimAppearance.keeper_kit`) is the
## first thing that finds him at the match camera, where a man is about fifty
## pixels tall; a pair of pale gloves is the second, and the one the references
## give him. Scaled about their own middles, as the nose is, or they would grow
## down the arm from the elbow.
##
## The glove replaces the painted surface material rather than sitting over it
## as a `material_override`: with both, freeing the hand dropped its surface
## material while the renderer still tracked it, and closing the game printed
## `Parameter "material" is null` four times a keeper.
const GLOVE_SCALE := 1.15
static func dress_keeper(root: Node3D) -> void:
	var mat := SimCharacterBuilder.toy_material(SimPalette.GLOVES)
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var n := String(mesh.name).to_lower()
		if not (n.begins_with("hand") or n.begins_with("thumb")):
			continue
		if mesh.get_surface_override_material_count() > 0:
			for slot in mesh.get_surface_override_material_count():
				mesh.set_surface_override_material(slot, mat)
		else:
			mesh.material_override = mat
		if mesh.mesh != null:
			var centre: Vector3 = mesh.transform * mesh.mesh.get_aabb().get_center()
			mesh.scale *= GLOVE_SCALE
			mesh.position += (centre - mesh.position) * (1.0 - GLOVE_SCALE)


## The number on the back, the same Label3D the primitives get.
##
## `build` has taken `shirt_number` since it was written and a model threw it
## away, so half a squad could be told apart and the other half could not. Three
## of the four reference figures wear one and a crowd names a man by it.
##
## Geometry was the other option and it is the wrong one here: a digit moulded
## in relief has to be moulded per digit, per body, in Blender, and it is unread
## at match distance anyway. A label is one node and it is legible at both.
static func _number(root: Node3D, kit: PackedColorArray, shirt_number: int) -> void:
	if shirt_number <= 0:
		return
	var spine := root.find_child("Spine", true, false) as Node3D
	if spine == null:
		return
	var digits := Label3D.new()
	digits.name = "ShirtNumber"
	digits.text = str(shirt_number)
	digits.font_size = 128
	digits.pixel_size = NUMBER_PIXEL_SIZE
	digits.modulate = SimPalette.INK if kit.size() < 2 else kit[1]
	digits.outline_size = 24
	digits.outline_modulate = SimPalette.INK
	# Facing out of the man's back, which is -Z: the figure looks down +Z.
	digits.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	# Cut rather than blended: a blended quad this close to the shirt sorts
	# against it and flickers as the figure turns.
	digits.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	digits.position = Vector3(
		0.0, (NUMBER_AT - SPINE_AT) * REFERENCE_HEIGHT, -NUMBER_BACK)
	spine.add_child(digits)


## The head a man was born with, on a model that only has one.
##
## `head_width`, `head_height` and `head_fraction` are drawn per player and the
## model was ignoring all three, so five hundred men shared a head. It is the
## largest single thing making a squad look like a squad of one: hair and a
## drawn face vary, and a face is mostly its outline.
##
## The `Head` node's pivot is the chin, so this grows a head **upwards** and the
## jaw stays where the neck is. Everything hanging off it -- hair, ears, nose,
## the atlas patch and the brows -- stretches with it, which is the point: a long
## face wants long features, and features that keep their own proportions on a
## stretched skull are a mask.
##
## **Depth is the model's own, not the width's.** Scaling it by `head_width` is
## right for the procedural sphere, which it keeps round from above, but on a
## moulded head it takes nose to nape down with the face -- five to thirteen per
## cent, while `head_height` makes the man taller -- and in profile every head in
## the squad is flat.
static func _shape_head(root: Node3D, appearance: SimAppearance, body_type := WorldLook.STANDARD) -> void:
	var head := root.find_child("Head", true, false) as Node3D
	if head == null:
		return
	# Clamped, and the clamp is not cosmetic: the model's own head is 0.32 of
	# its height and `head_fraction` is drawn round 0.37, so an unclamped ratio
	# would grow every head by a sixth before it varied any of them.
	var size := clampf(appearance.head_fraction / MODEL_HEAD_FRACTION, 0.80, 1.14)
	head.scale = Vector3(
		appearance.head_width * size,
		appearance.head_height * size,
		size)


## The chin and the brow: the skull pushed out at the jaw and the forehead, and
## with it everything that sits on that skin -- the face patch and the beards.
## The `Head` pivot is the chin (`art/toy/figure.py:CHIN`), so the chin is at 0
## in its space. Meshes are copied per man; the file's own are shared and must
## not move.
static func _chin(root: Node3D, appearance: SimAppearance) -> void:
	root.set_meta("brow", appearance.brow)
	var head := root.find_child("Head", true, false) as Node3D
	if head == null:
		return
	for child in head.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null:
			continue
		var n := String(mesh.name)
		if n == "skull" or n == "Face" or n.begins_with("Beard"):
			SimCharacterBuilder.deform_head(mesh, MODEL_HEAD_R, 0.0, appearance.chin, appearance.brow)


## The body he was drawn with, on a mould that only has one: the limbs and the
## torso widened or narrowed by the build, continuously, so a skinny man has
## thin arms and a narrow chest and a chubby one the opposite -- the moulds
## alone left every man the same width. The buff man is the standard mould
## pushed further: a wide chest, shoulders out to match, thick limbs.
##
## Limb meshes hang down from their joint, so scaling them across (x, z) about
## the joint keeps them on it; the joints themselves are left alone, or the
## children would scale twice.
const GIRTH_MIN := 0.86
const GIRTH_MAX := 1.14
## The buff man: the torso a little wider all over, the limbs thicker, and the
## shirt tapered -- `BUFF_SHOULDER` wide at the top, the plain torso width at
## the hem -- so it is a chest and shoulders, not a barrel. The shoulder joints
## go out with the top of the shirt.
const BUFF_TORSO := 1.04
const BUFF_LIMB := 1.10
const BUFF_SHOULDER := 1.28
const LIMB_MESHES := ["thigh", "shorts_leg", "cuff", "sock", "upper", "sleeve", "fore", "hand", "thumb"]
const TORSO_MESHES := ["shirt", "seat", "neck"]
static func _shape_body(root: Node3D, appearance: SimAppearance, body_type: int) -> void:
	var girth := lerpf(GIRTH_MIN, GIRTH_MAX, appearance.build)
	var torso := girth
	var limb := girth
	var buff := body_type == WorldLook.BUFF
	if buff:
		torso *= BUFF_TORSO
		limb *= BUFF_LIMB
	for node in root.find_children("*", "MeshInstance3D", true, false):
		# The name less the `_001` import gives the second of a pair. Cut at the
		# first underscore instead, `shorts_leg` was `shorts` and the leg of the
		# shorts never widened with the thigh inside it: on a buff man the thigh
		# came a centimetre out through it.
		var stem := String(node.name)
		var tail := stem.rfind("_")
		if tail > 0 and stem.substr(tail + 1).is_valid_int():
			stem = stem.substr(0, tail)
		var mesh := node as MeshInstance3D
		if stem in TORSO_MESHES:
			mesh.scale = Vector3(torso, 1.0, torso)
			if buff and stem == "shirt":
				_taper(mesh, BUFF_SHOULDER)
		elif stem in LIMB_MESHES:
			mesh.scale = Vector3(limb, 1.0, limb)
	# The shoulders sit on the chest and the hips under the seat: out with them,
	# and the cuffs with the hips they sit on.
	for node in root.find_children("*", "Node3D", true, false):
		var joint := node as Node3D
		var n := String(joint.name)
		if n.begins_with("Shoulder"):
			joint.position.x *= torso * (BUFF_SHOULDER if buff else 1.0)
		elif n.begins_with("Hip") or n.begins_with("Cuff"):
			joint.position.x *= torso


## Widens a mesh across (x, and half as much in z) by `top` at the top of its
## box, fading to nothing at the bottom. A copy: the file's mesh is shared.
static func _taper(node: MeshInstance3D, top: float) -> void:
	var source: Mesh = node.mesh
	if source == null:
		return
	var box := source.get_aabb()
	var out := ArrayMesh.new()
	for i in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(i)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for k in verts.size():
			var v := verts[k]
			var t: float = clampf((v.y - box.position.y) / maxf(box.size.y, 0.001), 0.0, 1.0)
			var wide: float = lerpf(1.0, top, t * t)
			verts[k] = Vector3(v.x * wide, v.y, v.z * lerpf(1.0, wide, 0.5))
		arrays[Mesh.ARRAY_VERTEX] = verts
		out.add_surface_from_arrays(source.surface_get_primitive_type(i), arrays)
		out.surface_set_material(i, source.surface_get_material(i))
	node.mesh = out


## Gives the model's face surface a material the atlas can be swapped into.
##
## A built face carries no art -- it is a blank patch on the front of the skull
## -- and the atlas is drawn per player and again per expression. The material
## has to be an override rather than the file's own, or every man in the match
## shares one face; and it has to be alpha, because the atlas is features on
## nothing. `SimCharacterBuilder.face_material` is the rest of the argument.
static func _dress_face(root: Node3D, appearance: SimAppearance) -> void:
	var quad := root.find_child("Face", true, false) as MeshInstance3D
	if quad == null:
		return
	var material := SimCharacterBuilder.face_material()
	SimCharacterBuilder.dress_face(material, appearance.face,
		appearance.eye_style, appearance.mouth_style, appearance.age_lines)
	quad.material_override = material
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The nose is the man's own skin a shade warmer, `SimAppearance._nose_colour`,
## and the file paints it `skin`, so it is repainted after `_paint`. Every shape
## gets it, not just the shown one: cheaper than telling them apart.
static func _dress_nose(root: Node3D, appearance: SimAppearance) -> void:
	var mat := SimCharacterBuilder.toy_material(appearance.nose_colour)
	var factor := SimCharacterBuilder.nose_scale(appearance.nose_style)
	for node in root.find_children("Nose*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for slot in mesh.get_surface_override_material_count():
			mesh.set_surface_override_material(slot, mat)
		# Scaled about its own middle, not the head's pivot at the chin: about
		# the pivot a smaller nose is also a lower one, sunk into the face.
		if mesh.visible and factor != 1.0 and mesh.mesh != null:
			var centre: Vector3 = mesh.transform * mesh.mesh.get_aabb().get_center()
			mesh.scale *= factor
			mesh.position += (centre - mesh.position) * (1.0 - factor)


## Brows, moustaches and beards are painted as hair by `_paint` and repainted here in the man's face-hair colour, which is his hair colour or a
## darker one (`SimAppearance.face_hair_colour`).
static func _dress_face_hair(root: Node3D, appearance: SimAppearance) -> void:
	if appearance.face_hair_colour == appearance.hair_colour:
		return
	var mat := SimCharacterBuilder.toy_material(appearance.face_hair_colour)
	for prefix in ["Brow", "Moustache", "Beard"]:
		for node in root.find_children("%s*" % prefix, "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			# Every slot: these meshes are hair and nothing else, and their
			# material names do not survive the import.
			for slot in mesh.get_surface_override_material_count():
				mesh.set_surface_override_material(slot, mat)


## Stubble is neither skin nor hair: the file names its material `stubble`,
## outside `SLOT_NAMES`, and it is painted here a third of the way from the
## man's skin to his hair.
static func _dress_stubble(root: Node3D, appearance: SimAppearance) -> void:
	var mat := SimCharacterBuilder.toy_material(appearance.skin.lerp(appearance.face_hair_colour, 0.35))
	for node in _meshes(root):
		for slot in node.get_surface_override_material_count():
			if _material_name(node, slot) == "stubble":
				node.set_surface_override_material(slot, mat)


## The eye beads get their own material, not the palette's.
##
## `_paint` cannot do it: the beads are named `eye` in the file precisely so they
## fall outside `SLOT_NAMES` and keep a colour no kit can change -- but what the
## exporter authors is a plain matte black, and the whole point of a moulded eye
## is the gloss on it. `SimCharacterBuilder.eye_material` is the same material
## the procedural figure's beads get.
static func _dress_eyes(root: Node3D) -> void:
	var eyes := root.find_child("Eyes", true, false)
	if eyes == null:
		return
	var white := SimCharacterBuilder.eye_material()
	var ink := SimCharacterBuilder.pupil_material()
	for child in eyes.get_children():
		var bead := child as MeshInstance3D
		if bead == null:
			continue
		for slot in bead.get_surface_override_material_count():
			bead.set_surface_override_material(slot, white)
		# The pupil is a child of the white and wears the other material. Both
		# are outside `SLOT_NAMES` so no kit can repaint them, and both are
		# authored flat in the file because a glTF material cannot carry the
		# gloss that makes a clay eye read.
		for grand in bead.get_children():
			var pupil := grand as MeshInstance3D
			if pupil == null:
				continue
			for slot in pupil.get_surface_override_material_count():
				pupil.set_surface_override_material(slot, ink)


## Takes a built model out of the wrapper glTF import puts it in.
##
## The file's own root is `Player`, and Godot hands back a scene root with that
## node hanging under it -- so a model arrives one level deeper than the
## procedural figure, and anything reaching for a direct child of the figure
## finds nothing. That is not hypothetical: `_spine_base` did exactly that and
## quietly answered zero, which put every man's torso on his hips.
##
## Only an empty, untransformed wrapper round a single node is removed, which is
## the shape glTF import makes and nothing else.
static func _unwrap(root: Node3D) -> Node3D:
	if root.get_child_count() != 1 or root.transform != Transform3D.IDENTITY:
		return root
	var inner := root.get_child(0) as Node3D
	if inner == null or root is MeshInstance3D:
		return root
	root.remove_child(inner)
	root.free()
	return inner


## The body type for a seed. Falls back to reading the appearance itself for an
## unpacked seed, so a `SimSquadGen` player still gets a sensible shape.
static func body_type_of(seed_value: int, appearance: SimAppearance) -> int:
	if WorldLook.is_packed(seed_value):
		return WorldLook.body_type_of(seed_value)
	return WorldLook.body_type_for("", appearance.height, appearance.build)


## Sets the expression, whichever kind of figure this is.
static func set_expression(player_root: Node3D, face: int) -> void:
	var quad := player_root.find_child("Face", true, false) as MeshInstance3D
	if quad == null:
		return
	if quad.get_surface_override_material_count() > 0 or quad.material_override != null:
		SimCharacterBuilder.set_expression(player_root, face)
		return
	var material := quad.get_active_material(0) as StandardMaterial3D
	if material != null:
		var own := material.duplicate() as StandardMaterial3D
		SimCharacterBuilder.dress_face(own, face, 0, 0)
		quad.set_surface_override_material(0, own)


## Paints the model from the palette. Colour lives in material overrides rather
## than in the file, so one model serves both sides and every club in the game.
static func _paint(root: Node3D, appearance: SimAppearance, kit: PackedColorArray) -> void:
	var second: Color = SimPalette.INK if kit.size() < 2 else kit[1]
	var shorts: Color = second if kit.size() < 3 else kit[2]
	var colours := {
		SLOT_SHIRT: kit[0],
		SLOT_SHORTS: shorts,
		SLOT_TRIM: second,
		SLOT_SKIN: appearance.skin,
		SLOT_HAIR: appearance.hair_colour,
		SLOT_BOOT: SimPalette.INK,
	}
	var meshes := _meshes(root)
	if _named(meshes):
		for node in meshes:
			for slot in node.get_surface_override_material_count():
				var name := _material_name(node, slot)
				if SLOT_NAMES.has(name):
					node.set_surface_override_material(
						slot, _material_for(SLOT_NAMES[name], colours))
		return
	for node in meshes:
		for slot in mini(node.get_surface_override_material_count(), colours.size()):
			node.set_surface_override_material(slot, _material_for(slot, colours))


## Vinyl for the kit and the skin; matte for the hair and the boots, which are
## not painted plastic. `SimCharacterBuilder.MATTE_ROUGHNESS` has the argument,
## and the procedural figure makes the same distinction.
static func _material_for(slot: int, colours: Dictionary) -> StandardMaterial3D:
	if slot == SLOT_HAIR:
		return SimCharacterBuilder.hair_material(colours[slot])
	if slot == SLOT_BOOT:
		return SimCharacterBuilder.matte_material(colours[slot])
	return SimCharacterBuilder.toy_material(colours[slot])


## Does this model name its materials, or does it want the slot order?
static func _named(meshes: Array[MeshInstance3D]) -> bool:
	for node in meshes:
		for slot in node.get_surface_override_material_count():
			if SLOT_NAMES.has(_material_name(node, slot)):
				return true
	return false


static func _material_name(node: MeshInstance3D, slot: int) -> String:
	var material := node.get_active_material(slot)
	return "" if material == null else material.resource_name


## Shows one of a set of variant meshes named `Prefix0`, `Prefix1`, ... and
## hides the rest. How hair and accessories are chosen: the Blender file carries
## every cut, and the seed picks which one is visible.
## Shows one of a set of variant meshes named `Prefix0`, `Prefix1`, ... and
## hides the rest. How hair and accessories are chosen: the model carries every
## cut and the seed picks which one is visible.
##
## **The number in the name is the index**, not the node's place in the sorted
## list, and the difference is not academic. Sorted as text `Hair10` lands
## between `Hair1` and `Hair2`, so most of a squad ends up in the wrong
## one; and bald has no mesh at all, so counting the nodes is one short and
## every index after it is off by one. Position is the fallback for a model
## whose variants are not numbered.
static func _choose_variant(root: Node3D, prefix: String, index: int) -> void:
	var variants: Array[Node3D] = []
	for node in root.find_children("%s*" % prefix, "Node3D", true, false):
		variants.append(node)
	if variants.is_empty():
		return
	var numbered := {}
	var highest := -1
	for node in variants:
		var tail := String(node.name).substr(prefix.length())
		if tail.is_valid_int():
			numbered[node] = tail.to_int()
			highest = maxi(highest, tail.to_int())
	if numbered.size() == variants.size():
		# `highest + 1` and not the node count: the gaps are real. Bald is hair
		# zero and has nothing to show, and wrapping on the count would show the
		# next man's cut instead of no cut at all.
		var wanted := -1 if index < 0 else posmod(index, highest + 1)
		for node in variants:
			node.visible = numbered[node] == wanted
		return
	variants.sort_custom(func(a, b): return a.name < b.name)
	for i in variants.size():
		variants[i].visible = index >= 0 and i == posmod(index, variants.size())


static func _meshes(root: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		out.append(node)
	return out
