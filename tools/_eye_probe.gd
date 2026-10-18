extends SceneTree
## How far a built model's eye whites stand out of the face, in millimetres.
##
##     godot --headless --script res://tools/_eye_probe.gd
##
## Two numbers per bead, both in the head's own space, the man facing +z:
## `proud`, its pole against the face straight behind it, and `past`, its pole
## against the most forward the face gets anywhere at that height -- the second
## is what a profile shows.
##
## Neither says whether the front sees an open eye. The brow stands in front of
## the top of every bead, so how much of the white the skin covers depends on
## the dome's whole shape; that is a front view at `parade --zoom 2`, side by
## side with the last one. `SimCharacterBuilder._pose_eyes` poses the beads on
## a sphere and the head is a rounded box, so neither file can see this alone.

const SEEDS := [12345, 7, 41, 2024, 99, 314159]


func _init() -> void:
	var kit := PackedColorArray([Color.YELLOW, Color.NAVY_BLUE, Color.BLUE])
	for seed_value in SEEDS:
		var appearance := SimCharacterModel.appearance_for(seed_value)
		var root := SimCharacterModel.build(seed_value, appearance, kit, 9)
		get_root().add_child(root)
		var head := root.find_child("Head", true, false) as Node3D
		var skull := root.find_child("skull", true, false) as MeshInstance3D
		var eyes := root.find_child("Eyes", true, false)
		if head == null or skull == null or eyes == null:
			print("seed %d: no model head" % seed_value)
			continue
		var tris := _faces(_in(skull, head), skull.mesh)
		var line := "seed %-7d eye_style %d" % [seed_value, appearance.eye_style]
		for child in eyes.get_children():
			var bead := child as MeshInstance3D
			if bead == null or not bead.visible:
				continue
			var xf := _in(bead, head)
			var pole := -INF
			for v in bead.mesh.get_faces():
				pole = maxf(pole, (xf * v).z)
			var at := xf.origin
			var behind := _hit(tris, Vector3(at.x, at.y, 1.0), Vector3.FORWARD)
			var front := -INF
			for k in range(0, tris.size(), 3):
				for j in 3:
					var p: Vector3 = tris[k + j]
					if absf(p.y - at.y) < 0.012:
						front = maxf(front, p.z)
			line += "   %s proud %5.1f past %5.1f" % [bead.name,
				(pole - behind) * 1000.0, (pole - front) * 1000.0]
		print(line)
		root.queue_free()
	quit()


## `node`'s transform in `upto`'s space. Composed by hand: nothing is in a
## tree that is drawing yet, so `global_transform` has nothing to give.
func _in(node: Node3D, upto: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var at := node
	while at != null and at != upto:
		xf = at.transform * xf
		at = at.get_parent() as Node3D
	return xf


func _faces(xf: Transform3D, mesh: Mesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	for v in mesh.get_faces():
		out.append(xf * v)
	return out


## Where a ray from `from` along `dir` first meets the triangles, as a z.
func _hit(tris: PackedVector3Array, from: Vector3, dir: Vector3) -> float:
	var best := -INF
	for k in range(0, tris.size(), 3):
		var p = Geometry3D.ray_intersects_triangle(from, dir, tris[k], tris[k + 1], tris[k + 2])
		if p != null:
			best = maxf(best, (p as Vector3).z)
	return best
