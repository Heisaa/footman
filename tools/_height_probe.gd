extends SceneTree
## Height in the air: of the headers won with an opponent within `CONTEST` of
## the header, the share won by the taller man, and the mean height edge.
##
##   godot --headless --script res://tools/_height_probe.gd
const CONTEST := 2.0
func _initialize() -> void:
	var taller := 0
	var n := 0
	var edge := 0.0
	for sd in [3, 7, 11]:
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var seen := 0
		while not m.finished:
			m.tick()
			while seen < ctx.telemetry.events.size():
				var e: Dictionary = ctx.telemetry.events[seen]
				seen += 1
				if int(e["ev"]) != SimTelemetry.Ev.TOUCH or int(e["kind"]) != SimTelemetry.Touch.HEADER:
					continue
				var w := ctx.players[int(e["p"])]
				var best: SimPlayer = null
				for q in ctx.players:
					if q.team != w.team and q.on_pitch and not q.is_keeper and q.dist_to(w.pos) <= CONTEST:
						if best == null or q.dist_to(w.pos) < best.dist_to(w.pos):
							best = q
				if best == null:
					continue
				n += 1
				edge += w.height - best.height
				if w.height > best.height:
					taller += 1
	print("contested headers %d: won by the taller man %.0f%%, mean edge %+.1f cm" % [n, 100.0 * taller / maxi(n, 1), 100.0 * edge / maxi(n, 1)])
	quit()
