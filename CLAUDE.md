# footman2

Football management roguelike. Godot 4.7, GDScript, no engine physics.
`PLAN.md` is the spec, `docs/STATUS.md` where the build is,
`docs/PLAN_MATCH.md` what is next (`docs/BACKLOG.md` is paused while it runs).
Read `docs/INVARIANTS.md` before changing `sim/`.

- `./run.sh` wraps every entry point (no argument lists them). `./run.sh check`
  compiles; most changes need nothing more.
- `presentation/` depends on `sim/`, never the reverse.
- **Judged by eye: make it look like football, then tune, once, late.** Never
  gate or soften a mechanic to protect a statistic; report a moved number as a
  result. `PLAN.md` §11.
- Measure only when the question is a quantity, at the default `clock_rate` 10;
  never `--clock-rate 1`. Usually `diagnose --seed N --minutes 10` (~15 s).
- Ask before anything that takes minutes (suite, `match`, batches). `gate` and
  `accept` are the owner's. `.claude/hooks/guard-slow-runs.sh` enforces this.
- After a behaviour change, run `./run.sh record-golden` and say so.
- Behaviour regressions: `./run.sh scenario --checks` (~2.5 min serial, ~50 s
  sharded); `--save FILE` before a change and `--against FILE` after it, or
  `tools/switch_checks.sh "Class.var=v"` for a switch (both runs side by side,
  ~4 min). Pose changes: `./run.sh pose-audit` (~35 s). Acts against the body:
  `./run.sh act-audit --minutes 20` (~25 s; a whole match ~95 s). All need no eye.
- Debugging: a value knob cannot create an option that was never generated.
  Check where the chain broke first (`docs/DIAGNOSTICS.md`).
- How well a side plays is worked on in drills, not matches: name the
  behaviour as an outcome in a set situation, score it with
  `tools/_keepball.gd` or `tools/_lane_drill.gd`, read single trials
  (`--trace`, `--draw`), audit the price against the act part by part, read
  the change against the engine before it (a switch, `--exp Class.var=value`;
  paired by trial, `tools/drill_pair.sh`, ~45 s),
  and confirm in matches last. A mechanic that makes sense goes in on, in the
  same piece of work; it does not wait off behind its switch. Retire settled ON
  switches (bake in, delete the `else` branch, verify golden bit-identical) once
  confirmed or at stage close, and delete OFF switches that did not earn their
  place. `docs/DIAGNOSTICS.md`, *The drill lab*.
- A switch's effect on the moments matches reach: `./run.sh branch --b
  Class.var=value` (paired, ~3 min), or `--at SEED:TICK` for one bookmark
  (seconds). Late ticks are cheap: `replay` and bookmarks start from saved
  states (`docs/DIAGNOSTICS.md`). A bookmark's `.json` carries its match and
  the owner's note; `./run.sh sheet --from-bookmark X` shows it as one image.
- Tests assert the mechanism, not a number downstream of it.
- Docs describe the current state in plain words. History and lab tables go in
  commit messages; summarize and trim finished stage logs in `PLAN_MATCH.md` and
  `STATUS.md` when a stage closes.
