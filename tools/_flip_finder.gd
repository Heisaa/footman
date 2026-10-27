extends SceneTree
## Which of a match's marked moments a switch changes, played as a reel plays
## them (`tools/reel.sh` items with their own switches, the view's
## `--exp-late`): from the build's saved state, the switch turned on
## `LATE` ticks before the mark, on to `AFTER` ticks past it. Each mark is
## played both ways from the same state, and the touch the marked man makes
## nearest the mark is printed for each.
##
##   godot --headless --script res://tools/_flip_finder.gd -- --seed 2 --exp Class.var=v \
##       --marks 1200,3400,... [--minutes 30]
##
## The options are `tools/_moments.gd`'s, whose run left the saved states.

const LATE := SimConsts.TICK_HZ
const AFTER := SimConsts.TICK_HZ


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var opts := SimRunner.Options.new()
	opts.seed_value = 2
	opts.minutes = 30.0
	opts.home_quality = 1.0
	opts.away_quality = 1.0
	var spec := ""
	var marks: Array = []
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": opts.seed_value = int(v)
			"--minutes": opts.minutes = float(v)
			"--exp": spec = v
			"--marks":
				for t in v.split(","):
					marks.append(int(t))
	for mark in marks:
		var off := _play(opts, int(mark), "")
		var on := _play(opts, int(mark), spec)
		print("t%d  off: %s  |  on: %s%s" % [mark, off, on, "  FLIPS" if off != on else ""])
	quit()


## The touches from the mark on, by whoever touched at the mark under the build.
func _play(opts: SimRunner.Options, mark: int, spec: String) -> String:
	var m := ToolCheckpoints.reach(opts, mark - LATE)
	var undo := ToolExperiments.flip(spec) if spec != "" else ""
	var ev := m.ctx.telemetry.events
	var seen := ev.size()
	var out := PackedStringArray()
	while not m.finished and m.ctx.tick_index < mark + AFTER:
		m.tick()
		while seen < ev.size():
			var e: Dictionary = ev[seen]
			seen += 1
			if int(e["ev"]) == SimTelemetry.Ev.TOUCH and m.ctx.tick_index >= mark - 2:
				out.append("#%d %s" % [int(e["p"]), SimTelemetry.touch_name(int(e.get("kind", -1)))])
	if undo != "":
		ToolExperiments.flip(undo)
	return ", ".join(out.slice(0, 3))
