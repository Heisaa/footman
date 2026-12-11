extends SceneTree
## How much room a drawn man takes on the pitch, measured off the built figure.
##
##     godot --headless --script res://tools/_figure_size.gd [-- --n 200]
##
## Builds `--n` figures the way the match does (`SimCharacterModel`, standing in
## the rest pose) and reads every vertex. Per man, three plan-view radii out from
## the vertical through his feet, which is where the sim's point is:
##
## - head: the skull and all that sits on it (hair, band, ears, nose);
## - trunk: shirt, neck and shorts, the arms left out;
## - all: the whole figure, arms out as they hang.
##
## The spread is printed with the heights each is at, so the sim's spacing
## between two men (`SimConsts.PLAYER_SEPARATION`, a centre to centre distance)
## can be set against the sum of two of them.

var _n := 200


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		if args[i] == "--n" and i + 1 < args.size():
			_n = int(args[i + 1])
			i += 1
		i += 1
	var kit := PackedColorArray([Color.YELLOW, Color.NAVY_BLUE, Color.BLUE])
	var heads: Array[float] = []
	var trunks: Array[float] = []
	var alls: Array[float] = []
	var per_m: Array[float] = []
	var head_y: Array[float] = []
	var sides: Array[float] = []
	var fronts: Array[float] = []
	var backs: Array[float] = []
	var skulls: Array[float] = []
	var heights: Array[float] = []
	var worst_head := 0.0
	var worst_seed := 0
	for k in _n:
		var seed_value := 1000 + k * 7919
		var appearance := SimCharacterModel.appearance_for(seed_value)
		var root := SimCharacterModel.build(seed_value, appearance, kit, 9)
		get_root().add_child(root)
		var m := _measure(root)
		if k == 0 and "--names" in args:
			_names(root)
		heads.append(m.head)
		trunks.append(m.trunk)
		alls.append(m.all)
		head_y.append(m.head_y)
		sides.append(m.side)
		fronts.append(m.front)
		backs.append(m.back)
		skulls.append(m.skull)
		heights.append(appearance.height)
		per_m.append(m.head / appearance.height)
		if m.head > worst_head:
			worst_head = m.head
			worst_seed = seed_value
		root.queue_free()
		get_root().remove_child(root)
	print("figures: %d" % _n)
	_line("height", heights)
	_line("head radius", heads)
	_line("head radius / height", per_m)
	_line("head widest at y", head_y)
	_line("head to the side", sides)
	_line("head to the front", fronts)
	_line("head to the back", backs)
	_line("skull alone", skulls)
	_line("trunk radius", trunks)
	_line("whole figure radius", alls)
	print("biggest head %.3f m (seed %d)" % [worst_head, worst_seed])
	print("two heads meet at a centre distance of: median %.3f, p90 %.3f, max %.3f"
		% [_q(heads, 0.5) * 2.0, _q(heads, 0.9) * 2.0, _q(heads, 1.0) * 2.0])
	print("sim spacing now %.3f" % SimConsts.PLAYER_SEPARATION)
	quit()


func _measure(root: Node3D) -> Dictionary:
	var axis := Vector2.ZERO
	var head_node := root.find_child("Head", true, false) as Node3D
	var head := 0.0
	var head_at := 0.0
	var trunk := 0.0
	var all := 0.0
	var side := 0.0
	var front := 0.0
	var back := 0.0
	var skull := 0.0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if not _shown(root, mesh) or mesh.mesh == null:
			continue
		var on_head := head_node != null and (head_node == mesh or head_node.is_ancestor_of(mesh))
		var stem := String(mesh.name).get_slice("_", 0).to_lower()
		var on_trunk := stem in ["shirt", "neck", "seat", "shorts", "skull"] and not on_head
		var xf := _in_root(root, mesh)
		for s in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				var w := xf * v
				var r := Vector2(w.x, w.z).distance_to(axis)
				all = maxf(all, r)
				if on_head:
					side = maxf(side, absf(w.x))
					front = maxf(front, w.z)
					back = maxf(back, -w.z)
					if stem == "skull":
						skull = maxf(skull, r)
				if on_head and r > head:
					head = r
					head_at = w.y
				elif on_trunk:
					trunk = maxf(trunk, r)
	return {"head": head, "head_y": head_at, "trunk": trunk, "all": all,
		"side": side, "front": front, "back": back, "skull": skull}


## Every shown mesh, whether it counts as head or trunk, and its own widest
## plan radius: what to read when a part moves between the two.
func _names(root: Node3D) -> void:
	var head_node := root.find_child("Head", true, false) as Node3D
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if not _shown(root, mesh) or mesh.mesh == null:
			continue
		var xf := _in_root(root, mesh)
		var r := 0.0
		var y := 0.0
		for s in mesh.mesh.get_surface_count():
			var verts: PackedVector3Array = mesh.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v in verts:
				var w := xf * v
				if Vector2(w.x, w.z).length() > r:
					r = Vector2(w.x, w.z).length()
					y = w.y
		var on_head := head_node != null and head_node.is_ancestor_of(mesh)
		print("  %-16s %s  r %.3f at y %.2f" % [mesh.name, "head" if on_head else "    ", r, y])


func _shown(root: Node3D, node: Node) -> bool:
	var up := node
	while up != null and up != root.get_parent():
		if up is Node3D and not (up as Node3D).visible:
			return false
		up = up.get_parent()
	return true


## The node's transform in the root's parent's space, read off the chain of
## parents: a script's `_init` runs before the tree is live, so the global
## transform is not there to ask for.
func _in_root(root: Node3D, node: Node3D) -> Transform3D:
	var xf := node.transform
	var up := node.get_parent()
	while up != null and up != root.get_parent():
		if up is Node3D:
			xf = (up as Node3D).transform * xf
		up = up.get_parent()
	return xf


func _line(label: String, xs: Array[float]) -> void:
	print("%-22s min %.3f  p10 %.3f  median %.3f  p90 %.3f  max %.3f" % [
		label, _q(xs, 0.0), _q(xs, 0.1), _q(xs, 0.5), _q(xs, 0.9), _q(xs, 1.0)])


func _q(xs: Array[float], q: float) -> float:
	var s := xs.duplicate()
	s.sort()
	return s[clampi(int(round(q * (s.size() - 1))), 0, s.size() - 1)]
