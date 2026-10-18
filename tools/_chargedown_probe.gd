extends SceneTree
## One charged-down pass, from the decision to the deflection: every opponent's
## distance off the line the pass was chosen on, at the decision, at the strike
## and when the ball came off him -- whether the man it hit was in the lane
## when the pass was priced, or walked into it during the wind-up.
##
##   godot --headless --script res://tools/_chargedown_probe.gd -- SEED TICK PASSER
##
## TICK is a `_pass_explore_probe.gd` row's `tick` (the decision).
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var sd := int(args[0])
	var t0 := int(args[1])
	var passer := int(args[2])
	var o := SimRunner.Options.new()
	o.seed_value = sd
	var m := SimRunner.build(o)
	var ctx := m.ctx
	while ctx.tick_index < t0:
		m.tick()
	var at_decision := {}
	for oid in ctx.opponent_ids(ctx.players[passer].team):
		at_decision[oid] = ctx.players[oid].pos
	var from := ctx.players[passer].pos
	var ev: Array[Dictionary] = ctx.telemetry.events
	var seen := ev.size()
	var struck := -1
	var to := Vector3.ZERO
	var at_strike := {}
	for i in 240:
		m.tick()
		while seen < ev.size():
			var e: Dictionary = ev[seen]
			seen += 1
			if struck < 0 and int(e["ev"]) == SimTelemetry.Ev.PASS_ATTEMPT and int(e["p"]) == passer:
				struck = int(e["t"])
				to = e["to"]
				from = e["from"]
				for oid in at_decision:
					at_strike[oid] = ctx.players[oid].pos
			elif struck >= 0 and int(e["ev"]) == SimTelemetry.Ev.TOUCH and int(e.get("team", -1)) != ctx.players[passer].team:
				var who := int(e["p"])
				print("seed %d: decided t%d, struck t%d (%.2f s later), %.1f m pass; taken t%d by %d with a %s" % [
					sd, t0, struck, float(struck - t0) / 60.0, SimConsts.horizontal_length(to - from), int(e["t"]), who,
					SimTelemetry.touch_name(int(e.get("kind", -1)))])
				for oid in at_decision:
					var d0 := _off(at_decision[oid], from, to)
					var d1 := _off(at_strike[oid], from, to)
					if d0.y < 6.0 or d1.y < 6.0 or oid == who:
						print("   %s%d  off the line %.2f -> %.2f m  (along %.1f -> %.1f), moved %.2f m in the wind-up" % [
							"*" if oid == who else " ", oid, d0.y, d1.y, d0.x, d1.x,
							SimConsts.horizontal_length(at_strike[oid] - at_decision[oid])])
				quit()
				return
	print("no opposing touch found")
	quit()


static func _off(p: Vector3, from: Vector3, to: Vector3) -> Vector2:
	var line := SimConsts.horizontal(to - from)
	var u := line.normalized()
	var rel := SimConsts.horizontal(p - from)
	return Vector2(rel.dot(u), absf(rel.x * -u.z + rel.z * u.x))
