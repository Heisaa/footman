extends SceneTree
## Which node of the 3D view, freed, makes the renderer report a material
## already gone: the view built, a few frames run, then each child freed in
## turn with its name printed first. For shutdown errors.
##
##   godot --headless --script res://tools/_free_order.gd -- match --world 1

var _view: Node
var _frames := 0


func _initialize() -> void:
	_view = load("res://presentation/match_3d.tscn").instantiate()
	root.add_child(_view)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 60:
		return false
	var kids := _view.get_children()
	var first := _view.find_child("Player", true, false)
	if first != null and OS.get_cmdline_user_args().has("--inside"):
		_free_inside(first)
	for c in kids:
		print("freeing %s (%s, %d below)" % [c.name, c.get_class(), _count(c)])
		c.free()
	print("freeing the view")
	_view.free()
	print("done")
	return true


## Each descendant of `n`, deepest first, freed with its path printed.
func _free_inside(n: Node) -> void:
	for c in n.get_children():
		_free_inside(c)
	if n.get_parent() != null and n.name != "Player":
		var mi := n as MeshInstance3D
		var what := ""
		if mi != null:
			what = " mesh %s override %s surface-override %s" % [mi.mesh, mi.material_override,
				mi.get_surface_override_material(0) if mi.get_surface_override_material_count() > 0 else null]
		print("freeing %s%s" % [n.get_path(), what])
		n.free()


func _count(n: Node) -> int:
	var k := 0
	for c in n.get_children():
		k += 1 + _count(c)
	return k
