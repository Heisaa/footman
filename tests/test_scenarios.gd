class_name TestScenarios
extends SimTestCase
## Every held mechanism check in `SimScenarioChecks`, on the same fixed trials
## `./run.sh scenario --checks` runs. A check fails only when its mechanism did
## not happen in any trial, a floor the absence of the mechanism crosses and
## tuning does not. About fifty seconds.


## Each scenario is its own piece of work; four shares of them run apart.
func pieces() -> int:
	return 4


func run() -> void:
	var all := SimScenarios.all()
	for si in all.size():
		var s := all[si]
		if s.checks.is_empty() or not in_piece(si):
			continue
		var results := ScenarioBench._results(s, ScenarioBench.CHECK_TRIALS, 0.6)
		for k in s.checks.size():
			var c: SimScenario.Check = s.checks[k]
			if c.wanted:
				continue
			var held := 0
			for r in results:
				if c.passes((r as SimScenario.Result).fired[k] == 1):
					held += 1
			check(held > 0, "%s: %s%s" % [s.name, "not: " if c.forbid else "", c.label])
