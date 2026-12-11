extends SceneTree
## The golden digests with experiment switches set, against the recorded
## ones: whether a switch turned off takes the engine back bit for bit.
##
##   godot --headless --script res://tools/_golden_exp.gd -- --exp "Class.var=v,..."
##
## Exits 1 if any seed differs. Records nothing.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size() - 1):
		if args[i] == "--exp":
			ToolExperiments.apply(args[i + 1])
	var kept: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TestGolden.GOLDEN_PATH))
	var differ := 0
	for seed_value in TestGolden.SEEDS:
		var digest := TestGolden.digest_for(seed_value)
		var same := String(kept.get(str(seed_value), "")) == digest
		if not same:
			differ += 1
		print("  seed %d %s" % [seed_value, "same" if same else "differs"])
	quit(1 if differ > 0 else 0)
