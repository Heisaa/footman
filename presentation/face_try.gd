class_name SimFaceTry
extends RefCounted
## Candidate face features, tried on a built figure for the owner to look at
## before any of them goes into the draw. `parade --try SHEET --man N` puts one
## man in every column: column 0 as he is, columns 1-3 three takes on one idea.
##
## Throwaway by design: everything here is applied after the build, at run
## time, so nothing in the model file or the appearance seed changes. What the
## owner picks gets built properly; the rest is deleted with this file.

const SHEETS := {
	"ears": ["as built", "small, set close", "big", "jug ears"],
	"eyes": ["as built", "close-set", "wide-set", "small pupils"],
	"lids": ["as built", "hooded", "heavy lids", "big pupils"],
	"brows": ["as built", "bushy", "monobrow", "thin and high"],
	"skin": ["as built", "freckles", "ruddy cheeks", "scar"],
	"skin2": ["as built", "five o'clock shadow", "ruddy and freckled", "scar, older"],
	"age": ["as built", "forehead lines", "crow's feet, bags", "the lot"],
	"mouth": ["as built", "lower lip", "round cheeks", "jowls"],
	"mix": ["as built", "the hard man", "the boy", "the old pro"],
	"heads": ["as built", "wide and short", "long and narrow", "wide and long"],
}


static func label(sheet: String, variant: int) -> String:
	var names: Array = SHEETS.get(sheet, [])
	return names[variant] if variant < names.size() else ""


static func apply(root: Node3D, a: SimAppearance, sheet: String, variant: int) -> void:
	if variant <= 0:
		return
	match sheet:
		"ears":
			_ears(root, [Vector3.ONE, Vector3(0.75, 0.75, 0.8), Vector3(1.25, 1.35, 1.3),
				Vector3(2.2, 1.3, 1.35)][variant])
		"eyes":
			match variant:
				1: _eye_gap(root, 0.84)
				2: _eye_gap(root, 1.16)
				3: _pupils(root, 0.62)
		"lids":
			match variant:
				1: _lids(root, a, 0.80)
				2: _lids(root, a, 0.55)
				3: _pupils(root, 1.3)
		"brows":
			match variant:
				1: _brow_k(root, 1.12, 1.75, 0.3)
				2: _monobrow(root)
				3: _brow_k(root, 1.0, 0.55, 1.0)
		"skin":
			_marks(root, a, ["", "freckles", "ruddy", "scar"][variant])
		"skin2":
			match variant:
				1: _marks(root, a, "shadow")
				2:
					_marks(root, a, "ruddy")
					_marks(root, a, "freckles")
				3:
					_marks(root, a, "scar")
					_marks(root, a, "forehead")
		"age":
			_marks(root, a, ["", "forehead", "crows", "old"][variant])
		"mouth":
			match variant:
				1: _lip(root, a)
				2: _cheeks(root, a)
				3: _jowls(root, a)
		"mix":
			match variant:
				1:
					_lids(root, a, 0.62)
					_brow_k(root, 1.12, 1.75, 0.3)
					_ears(root, Vector3(2.2, 1.3, 1.35))
				2:
					_marks(root, a, "ruddy")
					_marks(root, a, "freckles")
					_cheeks(root, a)
					_pupils(root, 0.62)
				3:
					(root.find_child("Head", true, false) as Node3D).scale *= Vector3(1.10, 0.95, 1.0)
					_monobrow(root)
					_marks(root, a, "forehead")
					_marks(root, a, "crows")
					_jowls(root, a)
		"heads":
			var head := root.find_child("Head", true, false) as Node3D
			match variant:
				1: head.scale *= Vector3(1.10, 0.92, 1.0)
				2: head.scale *= Vector3(0.88, 1.10, 1.0)
				3: head.scale *= Vector3(1.08, 1.08, 1.0)


# --- Geometry ------------------------------------------------------------------


static func _ears(root: Node3D, k: Vector3) -> void:
	var head := root.find_child("Head", true, false)
	for child in head.get_children():
		var ear := child as MeshInstance3D
		if ear == null or not String(ear.name).begins_with("ear"):
			continue
		var box := ear.mesh.get_aabb()
		var centre := box.get_center()
		var side := signf(centre.x)
		# Scaled about its inner edge, so a bigger ear grows out from the head
		# rather than into it.
		var pivot := Vector3(centre.x - side * box.size.x * 0.5, centre.y, centre.z)
		ear.scale = k
		ear.position = pivot - Vector3(pivot.x * k.x, pivot.y * k.y, pivot.z * k.z)


static func _eye_gap(root: Node3D, k: float) -> void:
	root.set_meta("eye_gap_k", k)
	SimCharacterBuilder._pose_eyes(root, SimAppearance.Face.NEUTRAL)
	SimCharacterBuilder._pose_brows(root, SimAppearance.Face.NEUTRAL)


static func _pupils(root: Node3D, k: float) -> void:
	for pupil in root.find_children("Pupil*", "MeshInstance3D", true, false):
		var p := pupil as MeshInstance3D
		var box := p.mesh.get_aabb()
		# Kept pressed onto the bead: the front of the pupil stays where it
		# was and the ball grows or shrinks back from it.
		var front: float = p.position.z + (box.position.z + box.size.z) * p.scale.z
		p.scale *= k
		p.position.z = front - (box.position.z + box.size.z) * p.scale.z


## A skin-coloured cap over the top of each bead. `high` is where the cap's
## middle sits in bead radii: lower is a heavier lid.
static func _lids(root: Node3D, a: SimAppearance, high: float) -> void:
	var mat := SimCharacterBuilder.toy_material(a.skin)
	for bead in root.find_children("Eye?", "MeshInstance3D", true, false):
		var b := bead as MeshInstance3D
		var r: float = b.mesh.get_aabb().size.y * 0.5
		var lid := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = r
		sphere.height = r * 2.0
		lid.mesh = sphere
		lid.material_override = mat
		lid.position = Vector3(0.0, r * high, r * 0.06)
		lid.scale = Vector3(1.14, 0.72, 1.32)
		b.add_child(lid)


static func _brow_k(root: Node3D, half_k: float, thick_k: float, lift_add: float) -> void:
	root.set_meta("brow_half_k", half_k)
	root.set_meta("brow_thick_k", thick_k)
	root.set_meta("brow_lift_add", lift_add)
	SimCharacterBuilder._pose_brows(root, SimAppearance.Face.NEUTRAL)


static func _monobrow(root: Node3D) -> void:
	_brow_k(root, 1.08, 1.25, -0.2)
	var left := root.find_child("BrowL", true, false) as MeshInstance3D
	var right := root.find_child("BrowR", true, false) as MeshInstance3D
	var bar_half: float = left.mesh.get_aabb().size.x * 0.5 * left.scale.x
	var inner: float = absf(left.position.x) - bar_half * 0.9
	var mid := left.duplicate() as MeshInstance3D
	mid.name = "BrowMid"
	mid.position = (left.position + right.position) * 0.5
	mid.position.z += 0.004
	mid.position.y -= 0.002
	mid.rotation = Vector3(left.rotation.x, 0.0, 0.0)
	mid.scale = Vector3(left.scale.x * (inner + bar_half * 0.25) / bar_half,
		left.scale.y * 0.8, left.scale.z)
	left.get_parent().add_child(mid)


## A point on the face patch at a place in the atlas's unit grid, in the head's
## own space, with the surface normal there.
static func face_point(root: Node3D, gx: float, gy: float) -> Array:
	var quad := root.find_child("Face", true, false) as MeshInstance3D
	var arrays := quad.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# The file writes (u, 1 - v) and glTF import flips V back, so the imported
	# UV is the grid itself.
	var w := Vector2(gx / SimFaceAtlas.GRID, gy / SimFaceAtlas.GRID)
	if true:
		for t in range(0, index.size(), 3):
			var i0 := index[t]
			var i1 := index[t + 1]
			var i2 := index[t + 2]
			var bc := _bary(w, uvs[i0], uvs[i1], uvs[i2])
			if bc.x >= -0.001 and bc.y >= -0.001 and bc.z >= -0.001:
				var p := verts[i0] * bc.x + verts[i1] * bc.y + verts[i2] * bc.z
				var n := (normals[i0] * bc.x + normals[i1] * bc.y + normals[i2] * bc.z).normalized()
				return [quad.transform * p, (quad.transform.basis * n).normalized()]
	return [Vector3.ZERO, Vector3.BACK]


static func _bary(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var v0 := b - a
	var v1 := c - a
	var v2 := p - a
	var d := v0.x * v1.y - v1.x * v0.y
	if absf(d) < 1e-9:
		return Vector3(-1, -1, -1)
	var v := (v2.x * v1.y - v1.x * v2.y) / d
	var w := (v0.x * v2.y - v2.x * v0.y) / d
	return Vector3(1.0 - v - w, v, w)


static func _blob(root: Node3D, mat: Material, gx: float, gy: float, r: float,
		k: Vector3, sink: float) -> MeshInstance3D:
	var head := root.find_child("Head", true, false) as Node3D
	var at: Array = face_point(root, gx, gy)
	var m := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = r
	sphere.height = r * 2.0
	m.mesh = sphere
	m.material_override = mat
	m.position = (at[0] as Vector3) - (at[1] as Vector3) * r * k.z * sink
	m.scale = k
	head.add_child(m)
	return m


static func _lip(root: Node3D, a: SimAppearance) -> void:
	var mat := SimCharacterBuilder.toy_material(a.skin.lerp(a.nose_colour, 0.6))
	var mouth: Dictionary = SimFaceAtlas.MOUTH_STYLES[int(root.get_meta("mouth_style", 0))]
	_blob(root, mat, 16.0, float(mouth["y"]) + 1.3, 0.02, Vector3(1.9, 0.75, 0.9), 0.45)


static func _cheeks(root: Node3D, a: SimAppearance) -> void:
	var mat := SimCharacterBuilder.toy_material(a.skin)
	for gx: float in [8.0, 24.0]:
		_blob(root, mat, gx, 20.5, 0.042, Vector3(1.0, 0.85, 0.75), 0.55)


static func _jowls(root: Node3D, a: SimAppearance) -> void:
	var mat := SimCharacterBuilder.toy_material(a.skin)
	for gx: float in [6.5, 25.5]:
		_blob(root, mat, gx, 25.0, 0.055, Vector3(0.9, 1.0, 0.75), 0.5)


static func _big_jaw(root: Node3D, a: SimAppearance) -> void:
	var head := root.find_child("Head", true, false) as Node3D
	head.scale *= Vector3(1.04, 1.0, 1.0)
	# Pushed again on top of what he has: the deform is additive on the copy.
	for name in ["skull", "Face", "Beard00", "Beard01", "Beard02"]:
		var mesh := head.find_child(name, false, false) as MeshInstance3D
		SimCharacterBuilder.deform_head(mesh, SimCharacterModel.MODEL_HEAD_R, 0.0, 0.25, 0.0)


# --- Marks on the drawn face -----------------------------------------------------


static func _marks(root: Node3D, a: SimAppearance, kind: String) -> void:
	var quad := root.find_child("Face", true, false) as MeshInstance3D
	var mat := quad.material_override as StandardMaterial3D
	var image := (mat.albedo_texture as Texture2D).get_image()
	image.clear_mipmaps()
	var eye: Dictionary = SimFaceAtlas.EYE_STYLES[int(root.get_meta("eye_style", 0))]
	var gap: float = eye["gap"]
	var ey: float = eye["y"]
	# A mark is the man's own skin with light taken out, never a colour of its
	# own -- the socket and the groove make the same argument.
	var freckle := a.skin.darkened(0.2).lerp(Color(0.78, 0.42, 0.22), 0.45)
	var crease := SimFaceAtlas.GROOVE
	var faint := Color(crease.r, crease.g, crease.b, crease.a * 0.55)
	match kind:
		"freckles":
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			for i in 60:
				var side := -1.0 if i % 2 == 0 else 1.0
				var x := 16.0 + side * rng.randf_range(2.0, 11.0)
				var y := rng.randf_range(17.4, 21.4) - absf(x - 16.0) * 0.10
				var r := rng.randf_range(0.20, 0.34)
				SimFaceAtlas._ellipse(image, x, y, r, r,
					Color(freckle.r, freckle.g, freckle.b, rng.randf_range(0.30, 0.55)))
		"ruddy":
			for side: float in [-1.0, 1.0]:
				_soft(image, 16.0 + side * (gap + 0.8), ey + 5.4, 3.6, 2.4,
					Color(0.80, 0.18, 0.15, 0.42))
			_soft(image, 16.0, ey + 4.0, 2.6, 2.0, Color(0.80, 0.18, 0.15, 0.25))
		"scar":
			var pale := a.skin.lightened(0.25)
			SimFaceAtlas._line(image, 22.5, 16.2, 25.2, 21.2, 1.0, Color(pale.r, pale.g, pale.b, 0.9))
			SimFaceAtlas._line(image, 22.8, 16.4, 25.5, 21.4, 0.45, faint)
			for t: float in [0.25, 0.5, 0.75]:
				var cx := lerpf(22.5, 25.2, t)
				var cy := lerpf(16.2, 21.2, t)
				SimFaceAtlas._line(image, cx - 0.9, cy + 0.4, cx + 0.9, cy - 0.4, 0.45, faint)
		"forehead":
			_forehead(image, faint)
		"crows":
			_crows(image, faint, gap, ey, eye)
		"old":
			_forehead(image, faint)
			_crows(image, faint, gap, ey, eye)
		"shadow":
			_soft(image, 16.0, 25.5, 9.0, 4.0, Color(0.25, 0.22, 0.25, 0.5))
	image.generate_mipmaps()
	var own := mat.duplicate() as StandardMaterial3D
	own.albedo_texture = ImageTexture.create_from_image(image)
	quad.material_override = own


static func _forehead(image: Image, colour: Color) -> void:
	for y: float in [5.4, 7.0]:
		SimFaceAtlas._arc(image, 16.0, y, 6.5 - (7.0 - y) * 0.6, false, 0.7, colour, 0.08)


static func _crows(image: Image, colour: Color, gap: float, ey: float, eye: Dictionary) -> void:
	var rx: float = eye["rx"]
	var ry: float = eye["ry"]
	for side: float in [-1.0, 1.0]:
		var ox := 16.0 + side * (gap + rx * 1.35 + 0.6)
		var thin := Color(colour.r, colour.g, colour.b, colour.a * 0.7)
		for d: float in [-0.7, 0.7]:
			SimFaceAtlas._line(image, ox, ey + d * 0.5, ox + side * 1.1, ey + d * 1.1, 0.45, thin)
		SimFaceAtlas._arc(image, 16.0 + side * gap * 1.05, ey + ry * 1.3 + 1.0, rx * 0.95,
			true, 0.55, thin, 0.22)


## A soft round patch, densest in the middle: blush, not a disc.
static func _soft(image: Image, cx: float, cy: float, rx: float, ry: float, colour: Color) -> void:
	var s := SimFaceAtlas.SCALE
	for y in range(int((cy - ry) * s) - 1, int((cy + ry) * s) + 2):
		for x in range(int((cx - rx) * s) - 1, int((cx + rx) * s) + 2):
			var dx := ((float(x) + 0.5) / s - cx) / rx
			var dy := ((float(y) + 0.5) / s - cy) / ry
			var d := sqrt(dx * dx + dy * dy)
			if d < 1.0:
				var f := (1.0 - d) * (1.0 - d)
				SimFaceAtlas._blend(image, x, y, colour, f * colour.a)
