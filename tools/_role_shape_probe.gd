extends SceneTree
## What a role does to a man's attributes. For each club level, generated
## squads are grouped by role and the mean of a handful of attributes printed,
## with the role rating and how many epithets of each kind came out. No match.
##
##   godot --headless --script res://tools/_role_shape_probe.gd
const SHOWN := ["pace", "acceleration", "tackling", "heading", "finishing", "dribbling", "passing", "first_touch", "positioning"]
const SQUADS := 60


func _initialize() -> void:
	for reputation in [0.0, 0.5, 1.0]:
		var rng := SimRng.new(1234)
		var by_role := {}
		var kinds := {}
		for s in SQUADS:
			for p in WorldGen.squad(rng, reputation, WorldNames.ENG, s * 100):
				if not by_role.has(p.role):
					by_role[p.role] = []
				by_role[p.role].append(p)
				if p.archetype != WorldNickname.NONE:
					kinds[p.archetype] = int(kinds.get(p.archetype, 0)) + 1
		print("\nreputation %.1f  (quality %.2f)" % [reputation, WorldGen.quality_for(reputation)])
		var head := "role  n    rating"
		for key in SHOWN:
			head += "  %6s" % key.substr(0, 6)
		print(head)
		for role in [SimRole.CB, SimRole.FB, SimRole.DM, SimRole.CM, SimRole.AM, SimRole.WIDE, SimRole.ST]:
			var men: Array = by_role.get(role, [])
			var line := "%-4s  %-4d %.3f " % [SimRole.name_of(role), men.size(), _mean_rating(men)]
			for key in SHOWN:
				line += "  %6.3f" % _mean(men, key)
			print(line)
		var per_squad := ""
		for k in kinds:
			per_squad += "%s %.2f  " % [k, float(kinds[k]) / SQUADS]
		print("archetypes per squad: ", per_squad)
	quit()


func _mean(men: Array, key: String) -> float:
	var t := 0.0
	for p in men:
		t += float(p.attrs.get(key))
	return t / maxf(men.size(), 1)


func _mean_rating(men: Array) -> float:
	var t := 0.0
	for p in men:
		t += p.attrs.role_rating(p.role)
	return t / maxf(men.size(), 1)
