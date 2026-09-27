extends SceneTree
## The short-term store (`SimPlayer.burst`) over full matches: the share of
## outfield player-ticks it is below its knee (costing pace), the share of
## sprinting ticks it is, and how many sprints start already below it. Both
## sides on the pressing plan.
##
##   godot --headless --script res://tools/_burst_probe.gd
func _initialize() -> void:
	for sd in [3, 7]:
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		# Both sides on the pressing plan: the case the store is for.
		opts.home_tactics = SimTactics.high_press_direct()
		opts.away_tactics = SimTactics.high_press_direct()
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var ticks := 0
		var low := 0
		var sprint_ticks := 0
		var sprint_low := 0
		var starts := 0
		var starts_low := 0
		var was := {}
		while not m.finished:
			m.tick()
			if not ctx.in_play:
				continue
			for p in ctx.players:
				if not p.on_pitch or p.is_keeper:
					continue
				ticks += 1
				var below := p.burst < SimPlayer.BURST_KNEE
				if below:
					low += 1
				var sprinting := p.speed() > 0.85 * p.nominal_max_speed()
				if sprinting:
					sprint_ticks += 1
					if below:
						sprint_low += 1
					if not was.get(p.id, false):
						starts += 1
						if below:
							starts_low += 1
				was[p.id] = sprinting
		print("seed %d: below the knee %.1f%% of ticks, %.1f%% of sprinting ticks; sprints %d, started below it %d" % [
			sd, 100.0 * low / ticks, 100.0 * sprint_low / maxi(sprint_ticks, 1), starts, starts_low])
	quit()
