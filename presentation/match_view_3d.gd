class_name SimMatchView3D
extends Node3D
## The watchable match view (PLAN.md §9).
##
## Reads snapshots and draws them. It never writes to the simulation, never
## consumes from its generator, and could be deleted without the sim noticing.
##
## The look is a toy football set, not a broadcast: flat colour, a single soft
## light, a low field of view from a fixed high angle.
##
## Animation used to be quantised to ten frames a second for a stop-motion
## register (`PLAN.md` §10, Phase 6). The owner asked for smooth motion instead,
## so the pose layer now runs continuously, at the display's frame rate, and
## `--step-fps 10` puts the stepping back for a side-by-side look. Everything the
## pose layer measures over time — the gait's cadence, the turn rate — is stated
## in seconds rather than in stepped frames, so one set of code drives both.

## One camera, and it pans (§9.2).
##
## An earlier version had twenty-one authored positions — seven along the pitch
## by three across it — and cut to whichever was nearest the ball. It cut far too
## often: a ball played twenty metres sideways changed the shot, and the viewer
## spent the match re-finding play instead of watching it. Cutting is the most
## violent thing a camera can do and it was being spent on nothing. A later
## version kept three, one on the halfway line and one level with each box, and
## cut between them; even those cuts were more than the owner wanted.
##
## What is left is the main camera of a television match: one fixed position on
## the halfway line, off one touchline, panning, tilting and zooming to hold the
## ball. It never cuts, so motion inside the shot is all the eye has to follow.

## Where the camera stands, stated as an angle and a distance from the point it
## is aimed at when that point is on the halfway line.
##
## Elevation is what makes this a toy set rather than a broadcast: shallower than
## about twenty-five degrees and the pitch foreshortens to nothing, so positions
## stop reading as positions. It is the elevation *at the middle* of the pitch
## rather than a fixed one, because a panning camera has a different angle on
## every point it can look at. Twenty-seven is the owner's call, down from
## thirty-five in two steps: a lower stand, nearer the broadcast gantry.
const CAMERA_ELEVATION_DEG := 27.0
const CAMERA_RANGE := 80.0

## Frame width decides how big a player is on screen, and a player who is forty
## pixels tall has no body language: the expressions, the arm swing and the
## follow-through of a kick are all below the resolution of the shot, and the whole
## character system may as well not exist. Fifty metres across the frame put a
## player at roughly sixty pixels in 720p, which is enough to read a face, while
## still holding the ball carrier and the players around him. Fifty-eight is the
## owner's call after the world clubs went on: a bit more of the shape of play
## around the carrier, and a face still reads.
##
## Holding it fixed is what makes the lens a zoom. A camera bolted to one spot is
## three times further from the far touchline than from the near one, so at a
## fixed field of view a player's size on screen would swing by that factor as
## play crossed the pitch. `_apply_camera` solves the field of view for this
## width at whatever the range to the ball currently is, which is what a camera
## operator does with the zoom rocker and for the same reason.
const CAMERA_FRAME_WIDTH := 58.0
## How much of that range compensation the zoom actually does. One holds the
## frame width exactly and a player is the same size on either touchline; zero
## fixes the lens at the width it has on the halfway line and lets the far side
## shrink with distance. Full compensation read as the lens lunging in whenever
## play crossed to the far side, so it does half: the far touchline still comes
## in, but only halfway to size.
const CAMERA_ZOOM_FOLLOW := 0.5
## The lens tightens as the ball nears a penalty area: the frame narrows to this
## fraction of its width by the time the ball is level with the edge of the box,
## starting this many metres short of it. A chance is the moment a face and a
## follow-through matter most, and the box is where the players bunch, so the
## frame can afford to lose the width of midfield. Driven by the aim point
## rather than the ball, so the zoom is as smooth as the pan.
const CAMERA_BOX_ZOOM := 0.8
const CAMERA_BOX_ZOOM_RUN_IN := 12.0
## Degrees the lens is tilted down after it has found the ball, so the ball sits
## above the middle of the frame with more grass below it than above. Positive
## is down.
const CAMERA_TILT_DOWN_DEG := 3.0
const CAMERA_FOV_MIN := 8.0
const CAMERA_FOV_MAX := 50.0

## The pan's time constant, in *simulated* seconds so the same match is shot the
## same way at 1x and at 8x: a wall-clock pan would trail hopelessly behind a
## fast-forwarded ball.
const CAMERA_PAN_TAU := 0.35

## The ball is drawn larger than it is simulated, and only drawn.
##
## A regulation ball is 22 cm across, which in a 42-metre frame is about seven
## pixels: too small to read as a ball, too small to show which way it is
## turning, and too small to follow when it is moving quickly. The sim keeps the
## real radius, because that number is in the contact and interception geometry
## everywhere; the view inflates the sphere it draws so the object the whole
## match is about is actually visible.
##
## At 1.6 the ball is about 35 cm across: oversized, with a lower holding pose.
const BALL_VISUAL_SCALE := 1.6
const BALL_DRAW_RADIUS := SimConsts.BALL_RADIUS * BALL_VISUAL_SCALE
## Let the sole overlap to the ball's centre so holding reads as a low foot rest.
const HOLD_SOLE_OVERLAP := BALL_DRAW_RADIUS

## Spacing of the ground mesh's vertices, metres. The shortest wavelength in the
## surface is about three metres, so a metre resolves it; the whole pitch at this
## step is under twenty thousand triangles, built once.
const TURF_MESH_STEP := 1.0


## The defaults below are the compressed match, because this scene exists to be
## watched and a ninety-minute one is not. The sim, the headless runner and
## every batch now default to the same clock (DECISIONS.md, sixth amendment),
## so the view and the instruments describe one match. `--clock-rate 1
## --pitch-scale 1` puts this back to real time.
@export var match_seed := 1
## A world seed puts two generated clubs on the pitch instead of `SimSquadGen`
## squads: `world_match.tscn` sets it, `--world N` on the command line does too.
## `home_club` and `away_club` are their places in the league at that seed.
@export var world_seed := -1
@export var home_club := 0
@export var away_club := 1
@export var minutes := 90.0
## Match-clock seconds per simulated second. At 10 a full ninety is played out
## in nine minutes of football, with the scoreboard still reading 0-90.
@export var clock_rate := 10.0
## `--urgency U`: the scoring fit forced, `SimMatchConfig.urgency_override`;
## below zero, the clock rate's own.
var urgency := -1.0
## Six a side on a reduced pitch. Everything geometric in the world is built
## from `_pitch`, so this changes the markings, the goals and the stands with it.
@export var small_sided := false
## Shrinks the pitch while keeping eleven a side. Regulation by the owner's
## call after looking at a shrunk one. The knob stays because the compressed
## match still needs the football per second from somewhere, and a smaller pitch
## was one of the two places it could come from; the other is chance quality,
## which is where the work goes instead.
@export var pitch_scale := 1.0

## The squad quality each match in a session is played at, home then away, walked
## one step by N. Three matches: two even sides at 0.6, two even sides at 1.0,
## then a mismatch. Watching them back to back is the only way to see whether
## quality reads on the grass — whether the good side keeps it better, and
## whether the mismatch looks like one. The list wraps, so a fourth N is the
## first match again on a new seed.
##
## Overridden for the whole session by `--home` and `--away`, which pin one pair
## and turn the walk off.
##
## Pairs of plain floats, not `Vector2`s, which are single precision: the match
## has to be the one `./run.sh replay` builds (`docs/INVARIANTS.md`).
const QUALITY_LADDER := [[0.6, 0.6], [1.0, 1.0], [1.0, 0.6]]
## Which rung this match is on. Advanced by N, kept by R: R is this match again,
## and the same seed at a different quality is a different match.
var _quality_step := 0
## The pair pinned by `--home`/`--away`, or a negative home if the ladder is live.
var _quality_pinned: Array = [-1.0, -1.0]

var _match: SimMatch
## The match on its own thread, for plain watching (`_sync_feed`).
var _feed: MatchFeed = null
## The pitch's surface. Held separately from the match because the world — the
## ground mesh above all — is built before the match is started, and it is the
## same object either way.
var _env: SimEnv
## The dimensions the world is built to. Held for the same reason as `_env`: the
## markings are painted, the goals planted and the stands seated before there is
## a match to ask, so both come from `SimRunner` rather than from `_match`.
var _pitch: SimPitch = SimPitch.regulation()
var _prev := SimSnapshot.new()
var _curr := SimSnapshot.new()
## `--pose-audit S`: play S simulated seconds headless and check every drawn
## figure (`SimPoseAudit`), then quit.
var _audit: SimPoseAudit = null
var _accumulator := 0.0
## The set situation being watched, and the tick it is played out to. A scenario
## repeats on the next seed rather than running on into an ordinary match: the
## point of watching one is seeing the same moment many times, and five seconds
## of football followed by eighty-nine minutes of something else is not that.
var _scenario: SimScenario = null
## Each side's plan by name (`SimTactics.by_name`), or empty for the side's own.
## `./run.sh season` passes them, so the match watched is the match it scores.
var _home_plan := ""
var _away_plan := ""
## A fixed close view of the passer and receiver, repeated at quarter speed.
var _study := false
const AnimationStudy = preload("res://presentation/animation_study.gd")
var _animation_study := false
## `--hair N`: every man in cut N, so a cut can be watched moving -- a tail's
## swing is the one thing about a cut a still cannot show.
var _hair := -1
var _animation_group := 0
var _animation_time := 0.0
var _animation_clip := -1
var _animation_label: Label
var _study_aim := Vector3.ZERO
## `--aim X,Z`: the camera held on that point of the pitch, from `--range`
## metres at `--elevation`, `--frame-width` metres across there, as the
## study's is: a close look at one place, a duel at a corner. Not finite, the
## broadcast camera.
var _hold_aim := Vector3.INF
var _study_ready_at := 0.0
## The tour: `--scenario all` starts at the first scenario and repeats it on a
## new seed each play-out, like the single-scenario watch; N steps to the next
## scenario in table order, wrapping, and R replays the same seed.
var _scenario_cycle := false
var _scenario_index := 0
var _scenario_end_tick := -1
## The tick the hold after the situation resolved runs to, once it has. Held
## separately so the resolution is only noticed once: `live` goes false the
## instant the keeper has it and stays false while the hold plays out.
var _scenario_hold_end := -1
## Whether the ball has been in play yet, for `SimScenario.live`. A set piece
## starts dead and the watch would end on its first frame without it.
var _scenario_started := false
var _speed_given := false
## What a scenario runs at when nobody said. Real time: the situations start
## twenty-five to thirty metres out and the running is part of what is being
## judged, so half speed -- which was right when the striker started on the edge
## of the box and it was over in a second -- is now eight wall seconds of a man
## jogging before anything happens (owner, 2026-08-23).
const SCENARIO_SPEED := 1.0
## Seconds the ball is left alone after the situation's own clock runs out, so
## the shot arrives, the keeper saves it and the eye sees how it ended.
const SCENARIO_HOLD := 2.5
var _speed := 1.0
var _paused := false
var _players: Array[Node3D] = []
## The two kit palettes actually worn, home first. Derived here rather than taken
## from the team, because the away colour is chosen against the home one so the
## two sides can be told apart, and the scoreboard has to name the sides in the
## colours the viewer can see on the grass.
var _kits: Array = []
var _ball: Node3D
## The ball's recent flight, drawn behind it (`_update_trail`).
var _ball_trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _trail_pts: Array[Vector3] = []
var _trail_ts := PackedFloat32Array()
var _trail_clock := 0.0
## The ball's orientation, carried as a quaternion because it is integrated a
## frame at a time and a basis multiplied by itself for ninety minutes stops
## being a rotation.
var _ball_roll := Quaternion.IDENTITY
var _camera: Camera3D
## The point on the grass the camera is pointed at, chased toward the ball
## rather than snapped to it. This is the pan and the tilt: the camera body never
## moves, only what it is looking at.
var _camera_aim := Vector3.ZERO
## The tick the last frame was drawn at, which is what the camerawork is stepped
## by. Not the same as the tick the match has reached: the picture can be
## standing still, stepping a tick at a time, or somewhere in the recording.
var _drawn_tick := 0
## The most simulated time one frame of camerawork is worth. A fast-forward
## covers minutes a frame, and a pan given minutes is a cut with extra steps.
const CAMERA_DT_MAX := 1.0
var _crowd: MultiMeshInstance3D
## The grass, the paint and the goals. Everything else in the stadium stands
## still between matches; these are cut from the seed's own surface, so they are
## held together and rebuilt at every kick-off.
var _ground: Node3D
## Whether full time has been reached and said so. The match stops ticking of its
## own accord; this is only what the board is told.
var _full_time := false
## The clock and the scoreline, over the top of everything (PLAN.md §9.6).
var _scoreboard: MatchScoreboard
var _elapsed := 0.0
var _frame_width := CAMERA_FRAME_WIDTH
var _elevation_deg := CAMERA_ELEVATION_DEG
var _range := CAMERA_RANGE
var _pose_sheet := false
## Where in each one-shot arc the pose sheet freezes, 0 to 1.
var _pose_u := 0.55
## Frames a second the pose layer is quantised to; zero, the default, leaves it
## continuous. Set with `-- --step-fps 10` for the old stop-motion look.
var _step_fps := 0.0
## How far this frame sits between the two most recent snapshots. Held on the
## instance because every pose that reads a per-player quantity wants it, and
## threading it through eleven pose functions would say nothing.
var _alpha := 1.0


## Seconds to run before saving a screenshot and quitting. Set with
## `-- --shot 20 --shot-path /tmp/frame.png`, so the look can be checked from a
## virtual display without anyone having to sit and watch it.
var _shot_after := -1.0
var _shot_path := "user://frame.png"


## Everything below is the debug overlay, off unless `--debug` was passed. It
## costs nothing when it is off: the sink in the sim is one boolean test per
## decision and neither node is built.
var _debug := false
## Whether the command line asked for a clock rate. A minute of football a second
## is the view's default and is unreadable, so `--debug` drops it to real time
## unless the owner said otherwise.
var _clock_rate_given := false
var _overlay: MatchDebugOverlay
var _debug_world: MatchDebugWorld
## Annotation layers asked for on the command line, as the digits that key them.
var _layer_arg := ""

## Half a minute of snapshots, for the trails layer and for stepping back through
## what just happened. Display only, and it has to be: the sim runs forward from
## a seed and cannot be rewound, so this is a recording of what was drawn.
##
## A sample every three ticks, which is a twentieth of a second — fine enough
## that a touch is several samples, coarse enough that half a minute of football
## is six hundred of them.
const HISTORY_EVERY := 3
const HISTORY_MAX := 600
## Samples the trail layer draws, counting back from the moment on screen. The
## whole buffer is thirty seconds and would be spaghetti; ten is a move.
const TRAIL_SAMPLES := 200
## Samples one press of `,` or `.` moves, and how far the shifted keys jump.
## Half a second is roughly a pass, which is the unit of "back a bit".
const STEP_SAMPLES := 1
const STEP_BIG_SAMPLES := 10
## The keys that scrub, which are the only ones a held press repeats on.
const STEP_KEYS := [KEY_COMMA, KEY_PERIOD, KEY_LESS, KEY_GREATER]
var _history: Array[SimSnapshot] = []
## What the panels and the annotation layers said at each of those samples,
## captured alongside. Same length as `_history` and the same indices.
var _frames: Array[MatchDebugFrame] = []
## The overlay's copy of the tick on screen, taken beside it (`MatchDebugTap`),
## and what the picture has reached of the decisions and the ticker.
var _curr_frame: MatchDebugFrame = null
var _no_frame := MatchDebugFrame.new()
var _tap: MatchDebugTap = null
var _log := MatchDebugLog.new()
## What the frames and the ticks cost, for the overlay's performance panel.
var _perf := MatchPerf.new()
var _history_countdown := 0
## How many samples back the display is sitting, and the live pair to put back
## when it returns to now.
var _scrub := 0
var _scrubbing := false
var _live_prev := SimSnapshot.new()
var _live_curr := SimSnapshot.new()
var _bookmark_pending := false
## M asks what looked wrong before it writes: the prompt, the words, and
## whether the match was paused before it asked.
var _note_edit: LineEdit = null
var _bookmark_note := ""
var _note_was_paused := false
## Seconds to run before marking the moment without anyone pressing `M`. For
## checking the file the key writes, and for marking a moment from a script.
var _bookmark_after := -1.0

## Watching a marked moment again. The tick that was marked, the tick the seek is
## running to, and the tick it stopped at once it got there.
var _mark_tick := -1
## `--exp-late`: switches turned on `EXP_LATE` before the mark.
var _exp_late := ""
const EXP_LATE := SimConsts.TICK_HZ
var _exp_lead := EXP_LATE
var _seek_target := -1
var _marked_at := -1
## Whether the seek in progress is a rewind — the same match rebuilt to play on
## from a moment already watched — rather than a run-up to a mark. The two end
## differently: a mark is walked into at quarter speed, a rewind carries on at
## whatever speed the owner was watching at.
var _seek_is_rewind := false
## Whether this seek has started from the newest saved state yet
## (`_jump_toward`), and what the match was built from, which is what names
## its saved states.
var _seek_jumped := false
## `--sheet N`: N frames around the mark, `--sheet-every` seconds apart from
## `--sheet-before` seconds before it, in one image of `--sheet-cols` columns
## (`./run.sh sheet`). A moment to be looked at whole, by an eye that reads
## one picture at a time.
var _sheet_frames := 0
var _sheet_every := 0.25
var _sheet_before := 1.5
var _sheet_cols := 3
var _sheet_path := ""
var _sheet_done := 0
var _sheet_busy := false
var _sheet_mark := -1
var _sheet_image: Image = null
var _match_opts: SimRunner.Options = null
## The pinned player, held across a rewind. The overlay drops the pin whenever it
## is handed a new context, which is right for a new match and wrong for the same
## match rebuilt: it is the same eleven, and the man being watched is the reason
## the moment was worth going back to.
var _pin_held := -1
## How much of the run-up to the marked moment is played rather than skipped.
const MARK_PRELUDE := SimConsts.TICK_HZ * 5
## Milliseconds a frame may spend fast-forwarding. The seek runs across frames so
## the window stays alive and can say how far it has got: a mark late in a match
## is a hundred thousand ticks away, and the sim has no way to jump to one.
const SEEK_BUDGET_MS := 12
## `--seek-ms N`: the budget for a recorded clip, where a frame's wall time is
## not the viewer's and a long seek would otherwise be minutes of footage.
var _seek_budget_ms := SEEK_BUDGET_MS
## `--mark-speed S`: the speed the run-up to a mark plays at (a `SPEED_LADDER`
## value), quarter speed unless asked.
var _mark_speed_step := 1
## `--play-through`: the mark is not a pause; play carries on past it.
var _play_through := false

## The goal again, from behind the goal it went in (`MatchGoalReplay`). Only in
## a match watched from kick-off: off in a scenario, the studies, the audit, a
## sheet, a marked moment and with `--no-replays`. Any key or click while it
## plays goes back to the live match.
var _replay := MatchGoalReplay.new()
var _replays := true
## The live pair the replay put aside, and the board's prompt it covered.
var _replay_prev := SimSnapshot.new()
var _replay_curr := SimSnapshot.new()
var _replay_prompt := ""
## The replay camera: metres behind the goal line and up, and its lens.
const REPLAY_BEHIND := 14.0
const REPLAY_HEIGHT := 15.0
const REPLAY_FOV := 34.0

## Slow motion is worth more than any panel here: most of what looks wrong is two
## seconds long at 1x. Stepped through with `[` and `]`.
const SPEED_LADDER := [0.1, 0.25, 0.5, 1.0, 2.0, 4.0, 8.0]
var _speed_step := 3


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	# Experiment switches on `sim/` statics, as `./run.sh diagnose --exp` takes
	# them (`tools/experiments.gd`), so a flipped switch can be watched.
	var exp_at := args.find("--exp")
	if exp_at >= 0 and exp_at + 1 < args.size():
		ToolExperiments.apply(args[exp_at + 1])
	# `--exp-late`: the switches go on only `EXP_LATE` before the mark, so the
	# run-up is the build's own and only what follows is the switch's -- a
	# before and after of one situation.
	var late_at := args.find("--exp-late")
	if late_at >= 0 and late_at + 1 < args.size():
		_exp_late = args[late_at + 1]
	# `--exp-lead S`: that long before the mark instead of `EXP_LATE`, for a
	# switch whose effect builds over seconds.
	var lead_at := args.find("--exp-lead")
	if lead_at >= 0 and lead_at + 1 < args.size():
		_exp_lead = int(round(float(args[lead_at + 1]) * SimConsts.TICK_HZ))
	_play_through = args.has("--play-through")
	var seek_at := args.find("--seek-ms")
	if seek_at >= 0 and seek_at + 1 < args.size():
		_seek_budget_ms = int(args[seek_at + 1])
	var speed_at := args.find("--mark-speed")
	if speed_at >= 0 and speed_at + 1 < args.size():
		var want := float(args[speed_at + 1])
		for i in SPEED_LADDER.size():
			if is_equal_approx(float(SPEED_LADDER[i]), want):
				_mark_speed_step = i
	if args.has("--study"):
		_study = true
		_scenario = SimScenarios.plant_pass()
		_speed = 0.25
		_speed_given = true
		_frame_width = 24.0
		_elevation_deg = 22.0
		_range = 40.0
	if args.has("--animation-study"):
		_animation_study = true
		_study = true
		_scenario = null
		_speed = 0.25
		_speed_given = true
		_frame_width = 13.0
		_elevation_deg = 24.0
		_range = 20.0
	for i in args.size():
		if args[i] == "--group" and i + 1 < args.size() and _animation_study:
			_animation_group = clampi(int(args[i + 1]) - 1, 0, AnimationStudy.TITLES.size() - 1)
		elif args[i] == "--shot" and i + 1 < args.size():
			_shot_after = float(args[i + 1])
		elif args[i] == "--sheet" and i + 1 < args.size():
			_sheet_frames = int(args[i + 1])
		elif args[i] == "--sheet-every" and i + 1 < args.size():
			_sheet_every = float(args[i + 1])
		elif args[i] == "--sheet-before" and i + 1 < args.size():
			_sheet_before = float(args[i + 1])
		elif args[i] == "--sheet-cols" and i + 1 < args.size():
			_sheet_cols = maxi(int(args[i + 1]), 1)
		elif args[i] == "--sheet-path" and i + 1 < args.size():
			_sheet_path = args[i + 1]
		elif args[i] == "--mark" and i + 1 < args.size():
			_mark_tick = int(args[i + 1])
		elif args[i] == "--shot-path" and i + 1 < args.size():
			_shot_path = args[i + 1]
		elif args[i] == "--seed" and i + 1 < args.size():
			match_seed = int(args[i + 1])
		elif args[i] == "--world" and i + 1 < args.size():
			world_seed = int(args[i + 1])
		elif args[i] == "--plan" and i + 1 < args.size():
			_home_plan = args[i + 1]
		elif args[i] == "--away-plan" and i + 1 < args.size():
			_away_plan = args[i + 1]
		elif args[i] == "--home-club" and i + 1 < args.size():
			home_club = int(args[i + 1])
		elif args[i] == "--away-club" and i + 1 < args.size():
			away_club = int(args[i + 1])
		elif args[i] == "--speed" and i + 1 < args.size():
			_speed = float(args[i + 1])
			_speed_given = true
		elif args[i] == "--hair" and i + 1 < args.size():
			_hair = int(args[i + 1])
		# Framing overrides, so the three numbers that decide the composition can
		# be compared from screenshots without an edit-and-rerun cycle.
		elif args[i] == "--frame-width" and i + 1 < args.size():
			_frame_width = float(args[i + 1])
		elif args[i] == "--elevation" and i + 1 < args.size():
			_elevation_deg = float(args[i + 1])
		elif args[i] == "--range" and i + 1 < args.size():
			_range = float(args[i + 1])
		elif args[i] == "--aim" and i + 1 < args.size():
			var xz := args[i + 1].split(",")
			if xz.size() == 2:
				_hold_aim = Vector3(float(xz[0]), 0.65, float(xz[1]))
		elif args[i] == "--poses":
			_pose_sheet = true
		elif args[i] == "--pose-audit" and i + 1 < args.size():
			_audit = SimPoseAudit.new(float(args[i + 1]))
			_speed = 1.0
			_speed_given = true
		elif args[i] == "--pose-u" and i + 1 < args.size():
			_pose_u = float(args[i + 1])
		elif args[i] == "--step-fps" and i + 1 < args.size():
			_step_fps = float(args[i + 1])
		elif args[i] == "--clock-rate" and i + 1 < args.size():
			clock_rate = float(args[i + 1])
			_clock_rate_given = true
		# The format's scoring fit, as `./run.sh match --urgency`: 0 is the
		# engine without it, to watch the keeper and the strike as modelled.
		elif args[i] == "--urgency" and i + 1 < args.size():
			urgency = float(args[i + 1])
		# Either one pins both: a session watching one mismatch wants that
		# mismatch on every N, not the ladder walking away from it.
		elif args[i] == "--home" and i + 1 < args.size():
			_pin_quality(float(args[i + 1]), -1.0)
		elif args[i] == "--away" and i + 1 < args.size():
			_pin_quality(-1.0, float(args[i + 1]))
		elif args[i] == "--debug":
			_debug = true
		# The annotation layers are keyed, and a screenshot cannot press a key.
		# `--layers 1,3,4` turns them on from the command line instead, which is
		# how one gets into a report.
		elif args[i] == "--layers" and i + 1 < args.size():
			_debug = true
			_layer_arg = args[i + 1]
		elif args[i] == "--bookmark" and i + 1 < args.size():
			_debug = true
			_bookmark_after = float(args[i + 1])
		elif args[i] == "--from-bookmark" and i + 1 < args.size():
			_load_bookmark(args[i + 1])
		# A set situation instead of a match. The same `SimScenario` the table in
		# `./run.sh scenario` counts, so what is on screen and what is in the
		# row are the identical starting position -- which is the only reason
		# the eye and the numbers can usefully disagree.
		elif args[i] == "--scenario" and i + 1 < args.size():
			if args[i + 1] == "all":
				_scenario_cycle = true
				_scenario = SimScenarios.all()[0]
			else:
				_scenario = SimScenarios.by_name(args[i + 1])
				if _scenario == null:
					push_error("no scenario named '%s'; known: all, %s" % [
						args[i + 1], ", ".join(SimScenarios.names())])
		elif args[i] == "--small":
			small_sided = true
		elif args[i] == "--pitch-scale" and i + 1 < args.size():
			pitch_scale = float(args[i + 1])
	# The game runs full screen, which `display/window/size/mode` in project.godot
	# asks for at window creation. That setting beats the engine's own
	# `--windowed` flag, so the two screenshot paths cannot ask for a window on
	# the command line and have to put themselves back into one here: a
	# fullscreen window is the display's size, and a different aspect ratio is a
	# different shot from the one `--resolution` asked for.
	# `--windowed WxH` does the same for a live look at another resolution --
	# where the compositor lets a window pick its size. A tiling one does not,
	# so `--render WxH` is the one that always works: the whole frame is drawn
	# at that many pixels and stretched to whatever the window is.
	_apply_render_size(get_window())
	var windowed := _requested_size("--windowed")
	if _shot_after > 0.0 or _pose_sheet or windowed != Vector2i.ZERO:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var wanted := _requested_resolution() if windowed == Vector2i.ZERO else windowed
		if wanted != Vector2i.ZERO:
			DisplayServer.window_set_size(wanted)
	if _pose_sheet:
		_build_pose_sheet()
		return
	# A minute of football a second is the compressed clock, and nothing on the
	# overlay can be read at that rate. Debug is real time unless told otherwise.
	if _debug and not _clock_rate_given:
		clock_rate = 1.0
	if _scenario != null and not _speed_given:
		_speed = SCENARIO_SPEED
	# `--speed` sets a rate the ladder has to start from, or the first press of
	# `[` jumps somewhere unrelated to what is on screen.
	for i in SPEED_LADDER.size():
		if absf(SPEED_LADDER[i] - _speed) < absf(SPEED_LADDER[_speed_step] - _speed):
			_speed_step = i
	# The world is built to these dimensions and the match is then played on the
	# pitch the same options produce, so the two cannot drift apart.
	_pitch = SimRunner.pitch_for(_match_options(match_seed))
	_build_world()
	_start_match(match_seed)
	# `--clean`: a bookmark watched without the debug panels, for a clip reel;
	# with `--layers`, the pitch's annotations stay and only the panels go.
	if args.has("--clean"):
		_debug = _layer_arg != ""
	# A sheet names the men -- the overlay's shirt numbers, its panels hidden --
	# and frames them closer than the broadcast does: a cell is half a screen.
	if _sheet_frames > 0:
		_debug = true
		if not args.has("--frame-width"):
			_frame_width = 34.0
	if _debug:
		_build_debug()
		if args.has("--clean"):
			_overlay.visible = false
		var runs_at := args.find("--runs")
		if runs_at >= 0 and runs_at + 1 < args.size():
			for word in args[runs_at + 1].split(",", false):
				var kind := SimOffBall.KIND_NAMES.find(word.strip_edges())
				if kind > 0:
					_debug_world.run_kinds.append(kind)
	_replays = not args.has("--no-replays") and _scenario == null and not _study \
		and _audit == null and _sheet_frames <= 0 and _mark_tick < 0
	if _mark_tick >= 0:
		_seek_target = maxi(_mark_tick - MARK_PRELUDE, 0)
	# A sheet starts its first frame where it says, with no run-up to pause at.
	if _sheet_frames > 0:
		_sheet_mark = _mark_tick if _mark_tick >= 0 else 0
		_seek_target = maxi(_sheet_mark - int(_sheet_before * SimConsts.TICK_HZ), 0)
		_mark_tick = -1
		if _sheet_path == "":
			_sheet_path = "res://runs/sheets/seed%d-t%d.png" % [match_seed, _sheet_mark]


## The `--resolution WxH` the process was launched with, or zero if there was
## none. Godot applies it when it creates the window; it has to be applied again
## by hand, because that window is created full screen and the requested size
## only means anything once it is a window again.
func _requested_resolution() -> Vector2i:
	return _requested_size("--resolution")


static func _apply_render_size(window: Window) -> void:
	var size := _requested_size("--render")
	if size == Vector2i.ZERO:
		return
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	window.content_scale_size = size


## A layer for the overlay, and the node to put it under. Under `--render` the
## overlay, laid out for 1080 rows, shrinks as a display that size would draw
## it. Done on the layer, not with `content_scale_factor`, which in viewport
## mode divides the render size and undoes the point.
static func _overlay_layer(layer_index: int) -> Array:
	var size := _requested_size("--render")
	var layer := CanvasLayer.new()
	layer.layer = layer_index
	if size == Vector2i.ZERO:
		return [layer, layer]
	# Shrunk by the layer, and anchored against a control the design's size:
	# anchored to the viewport, a scoreboard centres on a 640-wide frame and is
	# then scaled towards the corner.
	var scale := float(size.y) / 1080.0
	layer.scale = Vector2.ONE * scale
	var root := Control.new()
	root.size = Vector2(size) / scale
	layer.add_child(root)
	return [layer, root]


static func _requested_size(flag: String) -> Vector2i:
	# `--resolution` is an engine flag and comes before the `--`; the game's own
	# flags come after it, and the two are different lists.
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] != flag or i + 1 >= args.size():
			continue
		var parts := args[i + 1].split("x")
		if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			return Vector2i(int(parts[0]), int(parts[1]))
	return Vector2i.ZERO


## The one description of the match this view is showing. Both the world build
## and the match itself go through it, so the pitch painted on the ground is the
## pitch the ball is played on.
func _match_options(seed_value: int) -> SimRunner.Options:
	var opts := SimRunner.Options.new()
	opts.seed_value = seed_value
	opts.world_seed = world_seed
	opts.home_club = home_club
	opts.away_club = away_club
	opts.minutes = minutes
	opts.clock_rate = clock_rate
	opts.urgency = urgency
	opts.small_sided = small_sided
	opts.pitch_scale = pitch_scale
	var quality := _quality()
	opts.home_quality = quality[0]
	opts.away_quality = quality[1]
	opts.scenario = _scenario
	if _home_plan != "":
		opts.home_tactics = SimTactics.by_name(_home_plan)
	if _away_plan != "":
		opts.away_tactics = SimTactics.by_name(_away_plan)
	return opts


## This match's squad quality, home then away.
func _quality() -> Array:
	if _quality_pinned[0] >= 0.0:
		return _quality_pinned
	return QUALITY_LADDER[_quality_step % QUALITY_LADDER.size()]


## Pins one pair for the session. A negative side is the one that was not given
## on the command line, and keeps whatever the first rung has for it.
func _pin_quality(home: float, away: float) -> void:
	var current: Array = _quality_pinned if _quality_pinned[0] >= 0.0 else QUALITY_LADDER[0]
	_quality_pinned = [
		home if home >= 0.0 else current[0],
		away if away >= 0.0 else current[1],
	]


func _quality_text() -> String:
	var quality := _quality()
	return "quality %.2f v %.2f" % [quality[0], quality[1]]


## What N is about to play, for the full-time board.
func _next_quality_text() -> String:
	if _quality_pinned[0] >= 0.0:
		return ""
	var next: Array = QUALITY_LADDER[(_quality_step + 1) % QUALITY_LADDER.size()]
	return "%.2f v %.2f" % [next[0], next[1]]


## The tour's step: the next scenario in table order, wrapping.
func _advance_scenario() -> void:
	var list := SimScenarios.all()
	_scenario_index = (_scenario_index + 1) % list.size()
	_scenario = list[_scenario_index]


## Kicks off a match, and clears everything the last one left behind.
##
## Everything below the match itself is state carried on this node or on a tool
## that outlives the match: the recorded snapshots the trails and the step-back
## read, the scoreboard's running score, the decision sink. A new match that
## inherits any of them shows the previous one's football, which is worse than
## showing none.
##
## The ground is rebuilt too. The turf is cut from `SimEnv.surface_height` and
## the seed picks the phase of its undulations, so grass built for the last seed
## is grass the new match's ball does not roll on: a ball buried in one hollow
## and floating over the next.
func _start_match(seed_value: int) -> void:
	match_seed = seed_value
	# The old match's thread is joined before the new one is built: both would
	# be ticking through the same `sim/` statics.
	if _feed != null:
		_feed.stop()
	var opts := _match_options(seed_value)
	_match_opts = opts
	_seek_jumped = false
	_match = SimRunner.build(opts)
	_feed = MatchFeed.new(_match)
	_feed.perf = _perf
	_feed.opts = opts
	# Names its saved states here rather than first on the match's thread.
	ToolCheckpoints.nearest(opts, 0)
	_env = _match.ctx.env
	_match.write_snapshot(_curr)
	_prev.copy_from(_curr)
	_drawn_tick = _curr.tick
	_ball_roll = Quaternion.IDENTITY
	_accumulator = 0.0
	_paused = false
	_full_time = false
	_scenario_end_tick = -1
	_scenario_hold_end = -1
	_scenario_started = false
	_study_ready_at = _elapsed + 1.0
	_study_aim = _curr.ball_pos
	if _study:
		for p in _match.ctx.players:
			if p.strike_at >= 0:
				var c: Dictionary = p.strike_act["c"]
				_study_aim = p.pos.lerp(SimExecution.strike_target(c), 0.5)
				break
		_study_aim.y = 0.65
	if _animation_study:
		_animation_time = 0.0
		_animation_clip = -1
		_study_aim = Vector3(0.0, 0.65, 0.0)
		AnimationStudy.sample(_curr, _animation_group, 0)
		_prev.copy_from(_curr)
	if _scenario != null:
		_scenario_end_tick = int((_scenario.seconds + (0.0 if _study else SCENARIO_HOLD)) / SimConsts.DT)
		var tour := (" (%d/%d, N next, R again)" % [_scenario_index + 1,
			SimScenarios.all().size()]) if _scenario_cycle else ""
		print("scenario %s%s, seed %d: %s" % [_scenario.name, tour, seed_value, _scenario.title])
		print("  expect: %s" % _scenario.expect)
		if _scoreboard != null:
			_scoreboard.subtitle = _scenario.name.to_upper() + (
				"  %d/%d" % [_scenario_index + 1, SimScenarios.all().size()]
				if _scenario_cycle else "")
			_scoreboard.note = _scenario.expect
	_build_ground()
	_build_players()
	if _scoreboard != null:
		var home: SimTeam = _match.ctx.teams[0]
		var away: SimTeam = _match.ctx.teams[1]
		_scoreboard.reset()
		_scoreboard.home_name = home.short_name
		_scoreboard.away_name = away.short_name
		_scoreboard.home_kit = _kits[0][0]
		_scoreboard.away_kit = _kits[1][0]
	if _animation_study:
		_scoreboard.hide()
		if _animation_label == null:
			_animation_label = Label.new()
			_animation_label.position = Vector2(20.0, 18.0)
			_animation_label.add_theme_font_size_override("font_size", 20)
			_animation_label.add_theme_color_override("font_shadow_color", Color.BLACK)
			_animation_label.add_theme_constant_override("shadow_offset_x", 1)
			_animation_label.add_theme_constant_override("shadow_offset_y", 2)
			_scoreboard.get_parent().add_child(_animation_label)
	# A new match kicks off from the centre spot, and the camera starts on it.
	if _camera != null:
		_place_camera()
	_history.clear()
	_frames.clear()
	_scrubbing = false
	_scrub = 0
	_replay.reset()
	_log.reset()
	_curr_frame = null
	_tap = null
	# The sink is static, so it outlives the match that filled it. Cleared here
	# rather than left to its own roll-over, which only fires on the new match's
	# first decision — until then the panel would be latched on a man who is no
	# longer on the pitch.
	if _debug:
		SimDebug.reset()
		# The first match's is attached by `_build_debug`, which `--clean` can
		# still call off after the match is built.
		if _overlay != null:
			_attach_tap()
	if _debug_world != null:
		_debug_world.env = _env
	_debug_kits()
	print("kick-off: seed %d, %s" % [seed_value, _quality_text()])


## The next match: the seed after this one, so the sequence is still reproducible
## and every bookmark, replay command and printed line names a match that can be
## opened again with `--seed`.
##
## The mark state goes with the old match. A bookmark is a tick of one seed, and
## seeking to it in a different one lands somewhere unrelated.
##
## `quality_step` walks the quality ladder with it. N takes the next rung, R
## stays on this one: the point of R is the same football again.
func _go_to_match(seed_value: int, quality_step: int = -1) -> void:
	if quality_step >= 0:
		_quality_step = quality_step
	_mark_tick = -1
	_seek_target = -1
	_seek_is_rewind = false
	_marked_at = -1
	_bookmark_pending = false
	_start_match(seed_value)


# --- World ------------------------------------------------------------------


## Everything that outlives a match: the light, the camera, the stands, the crowd
## and the ball. The grass and the goals are not here — they are cut from the
## seed's own surface, so `_start_match` builds them.
func _build_world() -> void:
	var backdrop := SimPalette.BACKDROPS[0]
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = backdrop
	# Flat ambient, no bloom and no screen-space reflections -- those do fight the
	# hand-made register. Crease shading is the exception and this comment used to
	# rule it out with the rest: the owner's vinyl reference is full of it, and
	# without it a flat-coloured figure is a set of shapes rather than an object.
	# `SimCharacterBuilder.add_crease_shading` has the reasoning and the cost.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	# Down from 0.55, and the fill light below is what it paid for. Flat ambient
	# is the thing that flattens: it lights the shadow side evenly and a figure
	# stops being round.
	env.ambient_light_energy = 0.30
	SimCharacterBuilder.add_crease_shading(env)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58.0, -35.0, 0.0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	# Past the point the camera looks at, with the fade band left over. The
	# camera stands `CAMERA_RANGE` from that point and Godot fades a directional
	# shadow out over the last fifth of this range, so at 70 the man in the
	# middle of the frame was 10 m beyond his own shadow's end and the ones
	# nearer the touchline stood in the fade. `soften_shadow` scales the bias
	# with the range, which is what let it go this far without the crosshatch.
	SimCharacterBuilder.soften_shadow(sun, 110.0)
	add_child(sun)
	SimCharacterBuilder.add_fill_light(self, -35.0)

	_camera = Camera3D.new()
	add_child(_camera)
	_place_camera()

	_build_stands()
	_build_crowd()

	_ball = _build_ball()
	add_child(_ball)
	_ball_trail = _build_trail()
	add_child(_ball_trail)

	_build_scoreboard()


## The grass, the paint and the goals, all cut from this seed's surface. Held
## under one node so a new match can throw the last one's away in a line.
func _build_ground() -> void:
	if _ground != null:
		_ground.queue_free()
	_ground = Node3D.new()
	add_child(_ground)
	_build_pitch()
	_build_goals()


## The interface sits on a CanvasLayer of its own so it is drawn over the match
## at a fixed size, whatever the camera is doing underneath it.
func _build_scoreboard() -> void:
	var made := _overlay_layer(10)
	add_child(made[0])
	_scoreboard = MatchScoreboard.new()
	made[1].add_child(_scoreboard)


## The debug overlay: panels on their own canvas layer above the scoreboard, and
## the annotation layers in the world. Both read the context and neither writes
## to it. Nothing here is built unless `--debug` was passed.
func _build_debug() -> void:
	var made := _overlay_layer(11)
	add_child(made[0])
	_overlay = MatchDebugOverlay.new()
	made[1].add_child(_overlay)
	_debug_world = MatchDebugWorld.new()
	add_child(_debug_world)
	_debug_world.env = _env
	# On by default, alone among the layers. Everything else answers a question;
	# this one is what makes the answers usable, because every panel names men by
	# a number the pitch does not otherwise carry.
	_debug_world.toggle(MatchDebugWorld.L_NAMES)
	for digit in _layer_arg.split(",", false):
		var index := int(digit) - 1
		if index >= 0 and index < MatchDebugWorld.LAYER_KEYS.size():
			_debug_world.toggle(MatchDebugWorld.LAYER_KEYS[index])
	_debug_kits()
	# The sink is enabled after the match is built and before it is stepped, so
	# the first decision of the match is already in it.
	SimDebug.enabled = true
	SimDebug.reset()
	_attach_tap()


## Starts copying out what the overlay reads, beside every tick from the next.
## Only while the thread is stopped. The frame taken now stands for the picture
## until the first of those lands, which, if the thread had ticks queued, is a
## moment a little ahead of it.
func _attach_tap() -> void:
	_tap = MatchDebugTap.new(_match.ctx)
	_feed.tap = _tap
	_curr_frame = _tap.take(_match.ctx)


func _debug_kits() -> void:
	if _overlay == null or _kits.size() < 2:
		return
	_overlay.home_kit = _kits[0][0]
	_overlay.away_kit = _kits[1][0]
	_debug_world.set_kits(_kits[0][0], _kits[1][0])
	_build_name_tags()


## Shirt numbers over the players' heads.
##
## Every panel, every bookmark and every replay line names a player by his shirt,
## and until this there was no way to tell which body that was: the 3D players
## carry kits and faces and no numbers. It is the difference between "the one on
## the left" and "#4 again", which is the difference between a complaint that can
## be investigated and one that cannot.
##
## The tag is a child of the player node rather than a thing drawn at a snapshot
## position, so it inherits the interpolated body and never lags it.
const NAME_TAG_HEIGHT := 2.2
const NAME_TAG_FONT := 44
const NAME_TAG_OUTLINE := 12
## With `fixed_size` on, this is what decides how big the number is on screen. It
## wants to be readable and no larger: a tag the size of the player is a tag that
## hides the football.
const NAME_TAG_PIXELS := 0.00022


func _build_name_tags() -> void:
	for i in _players.size():
		if _players[i].has_node("name_tag"):
			continue
		var tag := Label3D.new()
		tag.name = "name_tag"
		tag.text = "%d" % _match.ctx.players[i].shirt
		tag.position = Vector3(0.0, NAME_TAG_HEIGHT, 0.0)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		# Fixed size, so a number is as readable at the far touchline as at the
		# near one — which is where the men you cannot identify tend to be.
		tag.fixed_size = true
		tag.pixel_size = NAME_TAG_PIXELS
		tag.no_depth_test = true
		tag.font_size = NAME_TAG_FONT
		tag.outline_size = NAME_TAG_OUTLINE
		tag.modulate = SimPalette.PAPER
		tag.outline_modulate = SimPalette.INK
		tag.render_priority = 3
		tag.outline_render_priority = 2
		_players[i].add_child(tag)
	_show_name_tags(_debug and _debug_world.layer_on(MatchDebugWorld.L_NAMES))


func _show_name_tags(shown: bool) -> void:
	for node in _players:
		var tag := node.get_node_or_null("name_tag")
		if tag != null:
			(tag as Label3D).visible = shown


func _build_pitch() -> void:
	var hl := _pitch.half_length
	var hw := _pitch.half_width
	# The ground the whole stadium stands on. Without it the grass runs out from
	# under the stands and the crowd floats over the backdrop. Not green: in the
	# pitch colours it reads as more pitch beyond the stand, which is worse than
	# no apron at all. Follows the turf like everything else, or the twenty
	# centimetres the pitch falls by the touchline would leave it standing proud
	# of the grass it is supposed to sit under.
	var ground := MeshInstance3D.new()
	ground.mesh = _turf_mesh(Vector2(hl * 2.0 + 60.0, hw * 2.0 + 50.0), 0.0, -0.03, 3.0)
	ground.material_override = SimCharacterBuilder.flat_material(SimPalette.SLATE)
	_ground.add_child(ground)

	# Mowing stripes as flat colour bands, which is all they ever are.
	var bands := 12
	for i in bands:
		var x0: float = lerpf(-hl, hl, float(i) / float(bands))
		var x1: float = lerpf(-hl, hl, float(i + 1) / float(bands))
		var strip := MeshInstance3D.new()
		strip.mesh = _turf_mesh(Vector2(x1 - x0, hw * 2.0 + 14.0), (x0 + x1) * 0.5, 0.0, TURF_MESH_STEP)
		strip.material_override = SimCharacterBuilder.flat_material(
			SimPalette.GRASS if i % 2 == 0 else SimPalette.PINE
		)
		_ground.add_child(strip)

	# Painted lines: one of the two places a texture is allowed.
	var lines := MeshInstance3D.new()
	lines.mesh = _turf_mesh(Vector2(hl * 2.0, hw * 2.0), 0.0, 0.02, TURF_MESH_STEP)
	var line_mat := SimCharacterBuilder.flat_material(Color.WHITE)
	line_mat.albedo_texture = _pitch_line_texture()
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# A painted line seen down a shallow ground plane is the worst case there is
	# for point sampling: without mipmaps and anisotropy the far lines break into
	# dots and the centre circle crawls as the camera cuts.
	line_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	lines.material_override = line_mat
	_ground.add_child(lines)


## The turf as geometry, following the same surface the simulation integrates the
## ball over (SimEnv.surface_height).
##
## The pitch was three flat planes, which was right while the ground under the
## ball was a plane. It is not any more: there is a camber, and the ball rides it.
## A flat mesh under a ball that follows the grass is a ball buried to the waist
## by the touchline and floating over the middle, and the bob over the small
## undulations cannot show at all, because there is nothing for it to be relative
## to.
##
## Normals come from the analytic gradient rather than from the triangles, so the
## light reads the surface as the smooth thing it is instead of faceting it.
func _turf_mesh(size: Vector2, centre_x: float, y_offset: float, step: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := centre_x - size.x * 0.5
	var z0 := -size.y * 0.5
	var nx: int = maxi(1, int(ceil(size.x / step)))
	var nz: int = maxi(1, int(ceil(size.y / step)))
	for ix in nx:
		for iz in nz:
			var xa := x0 + size.x * float(ix) / float(nx)
			var xb := x0 + size.x * float(ix + 1) / float(nx)
			var za := z0 + size.y * float(iz) / float(nz)
			var zb := z0 + size.y * float(iz + 1) / float(nz)
			# Wound so the face looks up. The other way round the whole pitch
			# renders as a hole with the players floating over the backdrop.
			_turf_vertex(st, xb, zb, y_offset, x0, z0, size)
			_turf_vertex(st, xa, zb, y_offset, x0, z0, size)
			_turf_vertex(st, xa, za, y_offset, x0, z0, size)
			_turf_vertex(st, xb, za, y_offset, x0, z0, size)
			_turf_vertex(st, xb, zb, y_offset, x0, z0, size)
			_turf_vertex(st, xa, za, y_offset, x0, z0, size)
	return st.commit()


func _turf_vertex(st: SurfaceTool, x: float, z: float, y_offset: float, x0: float, z0: float, size: Vector2) -> void:
	st.set_uv(Vector2((x - x0) / size.x, (z - z0) / size.y))
	if _env != null:
		var slope := _env.surface_slope(x, z)
		st.set_normal(Vector3(-slope.x, 1.0, -slope.z).normalized())
	else:
		st.set_normal(Vector3.UP)
	st.add_vertex(Vector3(x, _turf(x, z) + y_offset, z))


## Height of the grass at a point. Zero before there is a match to ask.
func _turf(x: float, z: float) -> float:
	return _env.surface_height(x, z) if _env != null else 0.0


## Draws the markings once into a texture rather than as geometry.
##
## Twenty pixels to the metre. At ten the lines were thinner than a texel by the
## time they reached the far end of the frame and broke into dots, and the
## centre circle — plotted as a ring of points rather than filled — was gappy
## even close up.
const LINE_PX_PER_M := 20.0
const LINE_WIDTH_M := 0.24


func _pitch_line_texture() -> Texture2D:
	var w := int(_pitch.half_length * 2.0 * LINE_PX_PER_M)
	var h := int(_pitch.half_width * 2.0 * LINE_PX_PER_M)
	var image := Image.create(w, h, true, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var white := Color(1, 1, 1, 0.9)
	var thickness := maxi(int(LINE_WIDTH_M * LINE_PX_PER_M), 1)
	var to_px := func(x: float, z: float) -> Vector2i:
		return Vector2i(
			int((x + _pitch.half_length) * LINE_PX_PER_M),
			int((z + _pitch.half_width) * LINE_PX_PER_M)
		)
	var rect := func(x0: float, z0: float, x1: float, z1: float) -> void:
		var a: Vector2i = to_px.call(x0, z0)
		var b: Vector2i = to_px.call(x1, z1)
		for t in thickness:
			_hline(image, a.x, b.x, a.y + t, white)
			_hline(image, a.x, b.x, b.y - t, white)
			_vline(image, a.y, b.y, a.x + t, white)
			_vline(image, a.y, b.y, b.x - t, white)
	rect.call(-_pitch.half_length, -_pitch.half_width, _pitch.half_length, _pitch.half_width)
	for t in thickness:
		_vline(image, 0, h - 1, w / 2 + t, white)
	_ring(image, w / 2, h / 2, _pitch.centre_circle * LINE_PX_PER_M, float(thickness), white)
	# Spots. Small, but they are what makes the markings read as a real pitch
	# rather than a diagram of one.
	_disc(image, w / 2, h / 2, LINE_WIDTH_M * LINE_PX_PER_M * 1.6, white)
	for side in [-1.0, 1.0]:
		var edge: float = side * _pitch.half_length
		var inner: float = side * (_pitch.half_length - _pitch.penalty_depth)
		rect.call(minf(edge, inner), -_pitch.penalty_half_width, maxf(edge, inner), _pitch.penalty_half_width)
		var six: float = side * (_pitch.half_length - _pitch.goal_area_depth)
		rect.call(minf(edge, six), -_pitch.goal_area_half_width, maxf(edge, six), _pitch.goal_area_half_width)
		var spot: Vector2i = to_px.call(side * (_pitch.half_length - _pitch.penalty_spot_dist), 0.0)
		_disc(image, spot.x, spot.y, LINE_WIDTH_M * LINE_PX_PER_M * 1.6, white)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _hline(image: Image, x0: int, x1: int, y: int, colour: Color) -> void:
	if y < 0 or y >= image.get_height():
		return
	for x in range(maxi(mini(x0, x1), 0), mini(maxi(x0, x1), image.get_width() - 1) + 1):
		image.set_pixel(x, y, colour)


func _vline(image: Image, y0: int, y1: int, x: int, colour: Color) -> void:
	if x < 0 or x >= image.get_width():
		return
	for y in range(maxi(mini(y0, y1), 0), mini(maxi(y0, y1), image.get_height() - 1) + 1):
		image.set_pixel(x, y, colour)


## An annulus tested per pixel, not a ring of plotted points. Plotting points
## around a circumference leaves gaps wherever the step is longer than a pixel,
## which is what made the centre circle dotted.
func _ring(image: Image, cx: int, cy: int, radius: float, thickness: float, colour: Color) -> void:
	_fill(image, cx, cy, radius + thickness, colour, func(d: float) -> bool:
		return d >= radius and d <= radius + thickness)


func _disc(image: Image, cx: int, cy: int, radius: float, colour: Color) -> void:
	_fill(image, cx, cy, radius, colour, func(d: float) -> bool: return d <= radius)


func _fill(image: Image, cx: int, cy: int, extent: float, colour: Color, inside: Callable) -> void:
	var r := int(ceil(extent)) + 1
	for y in range(maxi(cy - r, 0), mini(cy + r, image.get_height() - 1) + 1):
		for x in range(maxi(cx - r, 0), mini(cx + r, image.get_width() - 1) + 1):
			var dx := float(x - cx)
			var dy := float(y - cy)
			if inside.call(sqrt(dx * dx + dy * dy)):
				image.set_pixel(x, y, colour)


## Thick rounded tubes in a bright accent colour: they should read as pool
## noodles, not steel.
func _build_goals() -> void:
	var accent := SimCharacterBuilder.flat_material(SimPalette.AMBER)
	# The frame the ball comes off (`SimBall._meet_frame`), drawn where the
	# simulation has it: the posts' inside faces the goal's width apart and the
	# bar's underside its height up, the whole frame on the line with its back
	# at the line's outer edge, and round where post and bar meet.
	var r := SimConsts.GOAL_FRAME_RADIUS
	for side in [-1.0, 1.0]:
		var x: float = side * _pitch.half_length
		var x_frame: float = side * (_pitch.half_length - r)
		# Each post is set into the grass at its own foot rather than at y = 0.
		# The camber is nothing this close to the middle, but the undulation is
		# a couple of centimetres either way, and a post standing that far clear
		# of its own shadow is worse than one sunk the same amount.
		var base := _turf(x, 0.0) - 0.02
		var top := _pitch.goal_height + r
		for post in [-1.0, 1.0]:
			var p := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = r
			mesh.bottom_radius = r
			mesh.height = top
			mesh.radial_segments = 8
			p.mesh = mesh
			p.material_override = accent
			p.position = Vector3(x_frame, base + top * 0.5, post * (_pitch.goal_half_width + r))
			_ground.add_child(p)
			var corner := MeshInstance3D.new()
			var ball := SphereMesh.new()
			ball.radius = r
			ball.height = r * 2.0
			ball.radial_segments = 8
			ball.rings = 4
			corner.mesh = ball
			corner.material_override = accent
			corner.position = Vector3(x_frame, base + top, post * (_pitch.goal_half_width + r))
			_ground.add_child(corner)
		var bar := MeshInstance3D.new()
		var bar_mesh := CylinderMesh.new()
		bar_mesh.top_radius = r
		bar_mesh.bottom_radius = r
		bar_mesh.height = (_pitch.goal_half_width + r) * 2.0
		bar_mesh.radial_segments = 8
		bar.mesh = bar_mesh
		bar.material_override = accent
		bar.position = Vector3(x_frame, base + top, 0.0)
		bar.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_ground.add_child(bar)

		_build_net(side, base)


## How wide a mesh of the net is, in metres, and how thick its cord.
##
## Both are toys rather than measurements. A real net is a 10 cm mesh of 3 mm
## cord, which at the distance this camera watches from is a cord a fiftieth of
## a pixel wide: it mips away to nothing and the goal is empty again. A chunky
## mesh of visible cord is the same object drawn the way the rest of this is
## drawn, and it survives being looked at from the halfway line.
const NET_CELL_M := 0.22
const NET_CORD_M := 0.02
const NET_TEXTURE_PX := 64


## Nets, as four panels of a generated grid: the sloping roof off the crossbar,
## the back, and a side down each post.
##
## The one place the ball is watched most closely is the one place the goal had
## nothing in it. It is also the only structure here that has to be see-through
## and still be an object, so it is drawn the way the pitch markings are — a
## generated texture with an alpha grid in it, no image file — rather than as
## geometry per thread, which would be some thousands of tubes per goal.
##
## Depth and slope come from `SimConsts`, not from a constant here: the ball is
## left running for two seconds after it crosses the line now, and the
## simulation stops a scored one in the same netting this draws.
func _build_net(side: float, base: float) -> void:
	var hl := _pitch.half_length
	var w := _pitch.goal_half_width
	var h := _pitch.goal_height
	var x_line := side * hl
	var x_top := side * (hl + SimConsts.NET_DEPTH_TOP)
	var x_foot := side * (hl + SimConsts.NET_DEPTH_FOOT)

	# Foot vertices sit on the grass rather than at a flat zero, for the same
	# reason the posts are sunk into it: the camber is a couple of centimetres
	# here and a net hovering over its own shadow is worse than no net.
	var crossbar := func(z: float) -> Vector3: return Vector3(x_line, base + h, z)
	var back_top := func(z: float) -> Vector3: return Vector3(x_top, base + SimConsts.NET_BACK_HEIGHT, z)
	var back_foot := func(z: float) -> Vector3: return Vector3(x_foot, _turf(x_foot, z), z)
	var post_foot := func(z: float) -> Vector3: return Vector3(x_line, _turf(x_line, z), z)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_net_panel(st, crossbar.call(-w), crossbar.call(w), back_top.call(w), back_top.call(-w))
	_net_panel(st, back_top.call(-w), back_top.call(w), back_foot.call(w), back_foot.call(-w))
	for z in [-w, w]:
		_net_panel(st, post_foot.call(z), crossbar.call(z), back_top.call(z), back_foot.call(z))
	st.generate_normals()

	var net := MeshInstance3D.new()
	net.mesh = st.commit()
	net.material_override = _net_material()
	# A net is a hole in the light, not a caster: shadowing every thread of it
	# stipples the six-yard box with a grid that is not there in life.
	net.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground.add_child(net)


## One panel, wound as two triangles and UV'd off its own edge lengths so the
## mesh stays roughly square whatever shape the panel is. The sides are
## trapezoids, so their UVs are taken from the pair of edges that bound each
## axis rather than assumed equal.
func _net_panel(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	var uv := [
		Vector2(0.0, 0.0),
		Vector2(p1.distance_to(p0) / NET_CELL_M, 0.0),
		Vector2(p2.distance_to(p3) / NET_CELL_M, p2.distance_to(p1) / NET_CELL_M),
		Vector2(0.0, p3.distance_to(p0) / NET_CELL_M),
	]
	for tri in [[0, 1, 2], [0, 2, 3]]:
		for i in tri:
			st.set_uv(uv[i])
			st.add_vertex([p0, p1, p2, p3][i])


var _net_mat: StandardMaterial3D = null


func _net_material() -> StandardMaterial3D:
	if _net_mat != null:
		return _net_mat
	_net_mat = SimCharacterBuilder.flat_material(SimPalette.CHALK)
	_net_mat.albedo_texture = _net_texture()
	_net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_net_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Both faces: the camera watches the goal from in front, from behind the
	# byline and from the side, and a one-sided net disappears from two of them.
	_net_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The same worst case as the painted lines, and worse: a grid seen nearly
	# edge-on aliases into moire without mipmaps, and the far net crawls on every
	# camera move. Mipped, it settles into the haze a net is at that distance.
	_net_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _net_mat


## One cell of the mesh, tiled. The cord is drawn on two edges only — the left
## column and the top row — so that tiling it lays exactly one cord between
## neighbouring cells instead of two side by side.
func _net_texture() -> ImageTexture:
	var px := NET_TEXTURE_PX
	var cord: int = maxi(2, int(round(float(px) * NET_CORD_M / NET_CELL_M)))
	# Flat, then mipped afterwards -- the same trap the ball's panel texture
	# documents: allocating the levels up front leaves them unwritten.
	var image := Image.create(px, px, false, Image.FORMAT_RGBA8)
	image.fill(Color(1.0, 1.0, 1.0, 0.0))
	for y in px:
		for x in px:
			if x < cord or y < cord:
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## The terracing the crowd sits on.
##
## The heads alone read as heads floating over a backdrop. A raked block under
## each row, plus a back wall so the stand is not see-through, is what turns
## them into a ground — and it costs thirty-four boxes.
const STAND_ROW_RISE := 0.62
const STAND_ROW_DEPTH := 0.85
const CROWD_HEAD_RADIUS := 0.34


func _build_stands() -> void:
	var tier := SimCharacterBuilder.flat_material(SimPalette.SLATE)
	var wall := SimCharacterBuilder.flat_material(SimPalette.INK)
	var side_rows := 9
	var end_rows := 8
	var side_length := _pitch.half_length * 2.0 + 22.0
	var end_length := _pitch.half_width * 2.0 + 18.0

	for side in [-1.0, 1.0]:
		for row in side_rows:
			var z: float = side * (_pitch.half_width + 4.0 + float(row) * STAND_ROW_DEPTH)
			var top: float = 1.0 + float(row) * STAND_ROW_RISE - CROWD_HEAD_RADIUS
			_stand_block(Vector3(side_length, top, STAND_ROW_DEPTH), Vector3(0.0, top * 0.5, z), tier)
		var back_z: float = side * (_pitch.half_width + 4.0 + float(side_rows) * STAND_ROW_DEPTH)
		var back_h: float = 1.0 + float(side_rows) * STAND_ROW_RISE
		_stand_block(Vector3(side_length, back_h, 0.7), Vector3(0.0, back_h * 0.5, back_z), wall)

	for end in [-1.0, 1.0]:
		for row in end_rows:
			var x: float = end * (_pitch.half_length + 5.0 + float(row) * STAND_ROW_DEPTH)
			var top2: float = 1.0 + float(row) * STAND_ROW_RISE - CROWD_HEAD_RADIUS
			_stand_block(Vector3(STAND_ROW_DEPTH, top2, end_length), Vector3(x, top2 * 0.5, 0.0), tier)
		var back_x: float = end * (_pitch.half_length + 5.0 + float(end_rows) * STAND_ROW_DEPTH)
		var back_h2: float = 1.0 + float(end_rows) * STAND_ROW_RISE
		_stand_block(Vector3(0.7, back_h2, end_length), Vector3(back_x, back_h2 * 0.5, 0.0), wall)


## Blocks are given as a size and a centre that puts their base on y = 0. They
## are built reaching further down than that, because y = 0 is no longer the
## ground out here: the camber puts the apron twenty centimetres lower at the
## touchline than at the centre spot, and a stand that stops at zero stands on
## nothing with daylight under the front row. The tops do not move.
func _stand_block(size: Vector3, at: Vector3, material: Material) -> void:
	var sink := SimConsts.SURFACE_CAMBER + 0.1
	var block := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, size.y + sink, size.z)
	block.mesh = mesh
	block.material_override = material
	block.position = at - Vector3(0.0, sink * 0.5, 0.0)
	add_child(block)


## Instanced low-poly heads bobbing on a sine with per-instance phase offsets.
## Cheap, and the collective motion is what sells the stadium.
func _build_crowd() -> void:
	var rng := SimRng.new(99)
	var mesh := SphereMesh.new()
	mesh.radius = CROWD_HEAD_RADIUS
	mesh.height = CROWD_HEAD_RADIUS * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh

	var positions: Array[Vector3] = []
	var colours: Array[Color] = []
	# Side stands.
	for side in [-1.0, 1.0]:
		for row in 9:
			var z: float = side * (_pitch.half_width + 4.0 + float(row) * STAND_ROW_DEPTH)
			var y: float = 1.0 + float(row) * STAND_ROW_RISE
			var count := 132
			for i in count:
				var x: float = lerpf(-_pitch.half_length - 8.0, _pitch.half_length + 8.0, float(i) / float(count - 1))
				positions.append(Vector3(x + rng.range_float(-0.25, 0.25), y, z + rng.range_float(-0.2, 0.2)))
				colours.append(SimPalette.KIT_COLOURS[rng.range_int(0, SimPalette.KIT_COLOURS.size() - 1)])
	# Ends, so the ground closes rather than trailing off into the backdrop.
	for end in [-1.0, 1.0]:
		for row in 8:
			var x2: float = end * (_pitch.half_length + 5.0 + float(row) * STAND_ROW_DEPTH)
			var y2: float = 1.0 + float(row) * STAND_ROW_RISE
			var count2 := 72
			for i in count2:
				var z2: float = lerpf(-_pitch.half_width - 6.0, _pitch.half_width + 6.0, float(i) / float(count2 - 1))
				positions.append(Vector3(x2 + rng.range_float(-0.2, 0.2), y2, z2 + rng.range_float(-0.25, 0.25)))
				colours.append(SimPalette.KIT_COLOURS[rng.range_int(0, SimPalette.KIT_COLOURS.size() - 1)])
	mm.instance_count = positions.size()
	for i in positions.size():
		mm.set_instance_transform(i, Transform3D(Basis(), positions[i]))
		mm.set_instance_color(i, colours[i])

	_crowd = MultiMeshInstance3D.new()
	_crowd.multimesh = mm
	var mat := SimCharacterBuilder.flat_material(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	_crowd.material_override = mat
	_crowd.set_meta("home", positions)
	_crowd.set_meta("phases", _phases(positions.size()))
	add_child(_crowd)


func _phases(count: int) -> PackedFloat32Array:
	var rng := SimRng.new(1234)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		out[i] = rng.unit_float() * TAU
	return out


## The ball: one sphere, with the panels painted on rather than built.
##
## They used to be six small dark spheres poking through the surface at random
## points. Two things were wrong with that. Bumps are not a pattern — a rolling
## ball wobbled rather than turned, because the silhouette changed as it went —
## and a random scatter has no symmetry, so the eye cannot tell a quarter turn
## from a half one. A painted truncated icosahedron has both: it is the same
## everywhere, so any rotation reads as rotation and nothing else.
func _build_ball() -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = BALL_DRAW_RADIUS
	mesh.height = BALL_DRAW_RADIUS * 2.0
	# Faceting reads as a shape change while the ball turns, which is exactly the
	# cue the roll is being judged on, so the sphere is round enough to not lie.
	# It is one object in the scene; the triangles are free.
	mesh.radial_segments = 28
	mesh.rings = 14
	body.mesh = mesh
	var mat := SimCharacterBuilder.flat_material(SimPalette.CHALK)
	mat.albedo_texture = _ball_panel_texture()
	# A ball ten pixels across is the worst case for point sampling: without
	# mipmaps the panels flicker on and off as it rolls.
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	body.material_override = mat
	root.add_child(body)
	return root


## The trail: where a struck ball has just been, so its curve reads at the
## size a ball is on screen. A bend of a metre over twenty is a few pixels from
## the broadcast camera, and a line behind the ball shows the path bending
## where the ball alone only moves. Only a ball struck through the air -- off
## the grass and moving -- leaves one: a pass along the floor and a ball
## dropping dead are not what it is for. Measured in match seconds, so slow
## motion draws the same length of path.
const BALL_TRAIL_SECONDS := 0.5
const BALL_TRAIL_MIN_HEIGHT := 0.25
const BALL_TRAIL_MIN_SPEED := 9.0
const BALL_TRAIL_ALPHA := 0.55


func _build_trail() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	_trail_mesh = ImmediateMesh.new()
	node.mesh = _trail_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Adds where the ball is now, drops what is older than `BALL_TRAIL_SECONDS`, and
## redraws the ribbon: turned to face the camera, narrowing and fading with
## age, so it reads as a streak rather than a pipe.
func _update_trail(at: Vector3, sim_dt: float) -> void:
	if sim_dt <= 0.0:
		return
	_trail_clock += sim_dt
	var flying := at.y - _turf(at.x, at.z) - BALL_DRAW_RADIUS > BALL_TRAIL_MIN_HEIGHT \
		and SimConsts.horizontal_length(_curr.ball_vel) >= BALL_TRAIL_MIN_SPEED
	if flying:
		_trail_pts.append(at)
		_trail_ts.append(_trail_clock)
	while _trail_ts.size() > 0 and _trail_clock - _trail_ts[0] > BALL_TRAIL_SECONDS:
		_trail_pts.pop_front()
		_trail_ts.remove_at(0)
	_trail_mesh.clear_surfaces()
	var n := _trail_pts.size()
	if n < 2 or _camera == null:
		return
	var eye := _camera.global_position
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n:
		var p := _trail_pts[i]
		var along := (_trail_pts[mini(i + 1, n - 1)] - _trail_pts[maxi(i - 1, 0)])
		var side := along.cross(eye - p)
		if side.length_squared() < 1e-8:
			side = Vector3.UP
		var fresh := clampf(1.0 - (_trail_clock - _trail_ts[i]) / BALL_TRAIL_SECONDS, 0.0, 1.0)
		side = side.normalized() * (BALL_DRAW_RADIUS * lerpf(0.2, 0.9, fresh))
		var colour := Color(1.0, 1.0, 1.0, BALL_TRAIL_ALPHA * fresh)
		_trail_mesh.surface_set_color(colour)
		_trail_mesh.surface_add_vertex(p + side)
		_trail_mesh.surface_set_color(colour)
		_trail_mesh.surface_add_vertex(p - side)
	_trail_mesh.surface_end()


## The classic thirty-two-panel ball, drawn once into a texture.
##
## Twelve dark pentagons sit at the vertices of an icosahedron and the white
## hexagons are simply everything else, which is what a truncated icosahedron
## is. Each pentagon is the region cut by the five planes through its corners,
## so the edges come out straight and the five points are sharp; a distance test
## against the vertex would give a circle, and circles do not read as panels.
const BALL_TEXTURE_WIDTH := 256
const BALL_TEXTURE_HEIGHT := 128
## Half-width of the blend across a panel edge, in units of the plane test. Wide
## enough to stop the edges crawling, narrow enough that they still look cut.
const BALL_EDGE_SOFTNESS := 0.02


func _ball_panel_texture() -> ImageTexture:
	var vertices := _icosahedron_vertices()
	var planes := _pentagon_planes(vertices)
	# Created flat and mipped afterwards: `Image.create` with mipmaps on allocates
	# the smaller levels but does not fill them, and `set_pixel` only ever writes
	# the top one. The ball is small enough on screen to be sampling mip 2, so
	# what shows is not the pattern but whatever was in that memory.
	var image := Image.create(BALL_TEXTURE_WIDTH, BALL_TEXTURE_HEIGHT, false, Image.FORMAT_RGB8)
	for j in BALL_TEXTURE_HEIGHT:
		# v runs from the north pole down, the way SphereMesh lays its UVs out.
		var theta: float = (float(j) + 0.5) / float(BALL_TEXTURE_HEIGHT) * PI
		var sin_t := sin(theta)
		var cos_t := cos(theta)
		for i in BALL_TEXTURE_WIDTH:
			var phi: float = (float(i) + 0.5) / float(BALL_TEXTURE_WIDTH) * TAU
			var dir := Vector3(sin_t * cos(phi), cos_t, sin_t * sin(phi))
			image.set_pixel(i, j, SimPalette.CHALK.lerp(SimPalette.INK, _panel_ink(dir, vertices, planes)))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## How dark this direction is: 1 inside a pentagon, 0 on the hexagons, blended
## across the width of an edge.
func _panel_ink(dir: Vector3, vertices: Array, planes: Array) -> float:
	var nearest := 0
	var best := -2.0
	for i in vertices.size():
		var d: float = dir.dot(vertices[i])
		if d > best:
			best = d
			nearest = i
	# A pentagon reaches 20 degrees from its centre, so anything further out than
	# that is hexagon and the five plane tests can be skipped.
	if best < 0.92:
		return 0.0
	var outside := -2.0
	for plane in planes[nearest]:
		outside = maxf(outside, dir.dot(plane as Vector3))
	return 1.0 - smoothstep(-BALL_EDGE_SOFTNESS, BALL_EDGE_SOFTNESS, outside)


func _icosahedron_vertices() -> Array:
	var phi := (1.0 + sqrt(5.0)) * 0.5
	var out := []
	for a in [-1.0, 1.0]:
		for b in [-phi, phi]:
			out.append(Vector3(0.0, a, b).normalized())
			out.append(Vector3(a, b, 0.0).normalized())
			out.append(Vector3(b, 0.0, a).normalized())
	return out


## For each vertex, the five planes that bound its pentagon.
##
## A pentagon corner sits a third of the way along an icosahedron edge, so it is
## `2v + n` for each neighbour `n`. Two corners on the same icosahedron face
## share an edge of the pentagon, and the plane through the centre containing
## both is that edge. Normals point away from the vertex, so a direction is
## inside the pentagon when it is on the negative side of all five.
func _pentagon_planes(vertices: Array) -> Array:
	var out := []
	for i in vertices.size():
		var v: Vector3 = vertices[i]
		var neighbours: Array[Vector3] = []
		for other in vertices:
			# Adjacent vertices of an icosahedron sit at a dot product of 1/sqrt(5);
			# everything else is at 0 or below.
			if v.dot(other) > 0.3 and v.dot(other) < 0.99:
				neighbours.append(other)
		var edges: Array[Vector3] = []
		for a in neighbours.size():
			for b in range(a + 1, neighbours.size()):
				if neighbours[a].dot(neighbours[b]) < 0.3:
					continue  # Not two corners of one face.
				var ca := (v * 2.0 + neighbours[a]).normalized()
				var cb := (v * 2.0 + neighbours[b]).normalized()
				var normal := ca.cross(cb).normalized()
				if normal.dot(v) > 0.0:
					normal = -normal
				edges.append(normal)
		out.append(edges)
	return out


func _build_players() -> void:
	for node in _players:
		node.queue_free()
	_players.clear()
	# A kit clash is the one visual bug that makes a match unwatchable, so the
	# away side is chosen against the home colour rather than independently.
	var home_colour: Color = _match.ctx.teams[0].kit[0]
	_kits = [
		SimAppearance.kit_for(home_colour),
		SimAppearance.away_kit(home_colour, _match.ctx.config.seed_value),
	]
	var kits := _kits
	# Nobody could find the keeper: he wore his side's shirt. He wears a colour
	# no one else on the pitch does, and gloves.
	var keepers := SimAppearance.keeper_kits(kits)
	for p in _match.ctx.players:
		var appearance := SimCharacterModel.appearance_for(p.appearance_seed, p.height)
		if _hair >= 0:
			appearance.hair_style = _hair % SimCharacterBuilder.HAIR_LIBRARY.size()
		var team := p.id if _animation_study and p.id < 2 else p.team
		var node := SimCharacterModel.build(p.appearance_seed, appearance,
			keepers[team] if p.is_keeper else kits[team], p.shirt)
		if p.is_keeper:
			SimCharacterModel.dress_keeper(node)
		node.set_meta("appearance", appearance)
		# Who he is, for the poses that differ by it: the keeper throws
		# overarm rather than a throw-in, and no two men celebrate alike.
		node.set_meta("keeper", p.is_keeper)
		node.set_meta("variant", p.id)
		add_child(node)
		_players.append(node)


# --- Pose sheet ---------------------------------------------------------------


## Every anim state at once, on a stand, labelled.
##
## A dive, a slide and a fall happen a handful of times in ninety minutes and
## last under a second each, so watching a match is a hopeless way to check that
## their poses are right. This lays all seventeen out side by side and holds them
## at a chosen point in their arc, which turns "is the keeper's dive the right
## way round" into something a screenshot can answer.
## Two long rows seen almost side-on. A pose is a silhouette, and a silhouette
## is exactly what a steep camera destroys: from above, a leg swung forward and
## a leg swung back look the same. The rows are spaced far further apart in
## depth than across, so the back one clears the front one at a low angle.
## Rows the sheet is laid out in. Four, because the camera is **orthographic**:
## every row is drawn at one scale, so the framing is the sheet's own extent and
## a near row cannot fall out of the bottom of the frame, which is what held a
## perspective sheet to two rows -- seventeen columns across, and a man about
## seventy pixels tall. The column count follows from the number of anims, so
## adding one widens the sheet rather than starting a row nobody can see.
const POSE_SHEET_ROWS := 4
const POSE_SHEET_SPACING := 2.6
## Deep enough that a row clears the one in front of it, label included, at
## this elevation: a row stands `ROW_DEPTH * sin(ELEVATION)` above the next on
## screen, and a man with his arms up and his caption take most of that.
const POSE_SHEET_ROW_DEPTH := 7.0
const POSE_SHEET_ELEVATION := 24.0
## How far toward the camera a caption sits from a man's feet, in metres.
const POSE_SHEET_CAPTION := 1.3
## Speed each locomotion state is posed at, so the run cycle is not frozen flat.
const POSE_SHEET_SPEEDS := {
	SimConsts.Anim.IDLE: 0.0,
	SimConsts.Anim.JOG: 3.0,
	SimConsts.Anim.RUN: 5.5,
	SimConsts.Anim.SPRINT: 7.5,
	SimConsts.Anim.TURN: 4.0,
	SimConsts.Anim.SHUFFLE: 3.0,
}


func _build_pose_sheet() -> void:
	var backdrop := SimPalette.BACKDROPS[0]
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = backdrop
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	# Down from 0.55, and the fill light below is what it paid for. Flat ambient
	# is the thing that flattens: it lights the shadow side evenly and a figure
	# stops being round.
	env.ambient_light_energy = 0.30
	SimCharacterBuilder.add_crease_shading(env)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58.0, -35.0, 0.0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	SimCharacterBuilder.soften_shadow(sun)
	add_child(sun)

	var names := SimConsts.Anim.keys()
	var columns: int = int(ceil(float(names.size()) / float(POSE_SHEET_ROWS)))
	var rows: int = int(ceil(float(names.size()) / float(columns)))
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(columns * POSE_SHEET_SPACING + 8.0, rows * POSE_SHEET_ROW_DEPTH + 12.0)
	plane.orientation = PlaneMesh.FACE_Y
	ground.mesh = plane
	ground.material_override = SimCharacterBuilder.flat_material(SimPalette.GRASS)
	add_child(ground)

	_curr.resize(names.size())
	var kit := SimAppearance.kit_for(SimPalette.BLUE)
	for i in names.size():
		var col := i % columns
		var row := i / columns
		var at := Vector3(
			(float(col) - float(columns - 1) * 0.5) * POSE_SHEET_SPACING,
			0.0,
			(float(row) - float(rows - 1) * 0.5) * POSE_SHEET_ROW_DEPTH
		)
		var anim: int = SimConsts.Anim[names[i]]
		_curr.player_pos[i] = at
		_curr.player_facing[i] = 0.0
		_curr.player_vel[i] = Vector3(POSE_SHEET_SPEEDS.get(anim, 0.0), 0.0, 0.0)
		if anim == SimConsts.Anim.SHUFFLE:
			# Across the hips, which is what a shuffle is.
			_curr.player_vel[i] = Vector3(0.0, 0.0, POSE_SHEET_SPEEDS[anim])
		_curr.player_stamina[i] = 1.0
		_curr.player_anim[i] = anim
		_curr.player_on_pitch[i] = 1
		# **Through the model seam, like the match.** Built straight off
		# `SimCharacterBuilder`, this sheet renders the primitives whatever is on
		# disk -- so the one tool that shows every animation state was the one
		# tool that could not show them on the figure the game actually draws,
		# and a built model with its torso planted on its hips passed it.
		var node := SimCharacterModel.build(
			i + 11, SimCharacterModel.appearance_for(i + 11), kit)
		add_child(node)
		_players.append(node)

		var label := Label3D.new()
		label.text = String(names[i])
		label.font_size = 96
		label.pixel_size = 0.0019
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = SimPalette.INK
		label.no_depth_test = true
		# At the feet and toward the camera, not overhead: a label floating above
		# a head sits level with the row behind and captions the wrong player.
		label.position = at + Vector3(0.0, 0.1, POSE_SHEET_CAPTION)
		add_child(label)
	_prev.copy_from(_curr)

	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	add_child(_camera)
	# The sheet's extent on screen, in metres. Screen height of a point is
	# `y cos(e) - z sin(e)`: the top of a man in the back row to the bottom of a
	# caption in the front one, which sits toward the camera at his feet.
	var elevation := deg_to_rad(POSE_SHEET_ELEVATION)
	var half_depth := (rows - 1) * POSE_SHEET_ROW_DEPTH * 0.5
	var top := 2.3 * cos(elevation) + half_depth * sin(elevation)
	var bottom := -(half_depth + POSE_SHEET_CAPTION + 0.4) * sin(elevation)
	var span: float = columns * POSE_SHEET_SPACING + 0.6
	# The aspect has to be the one actually being rendered, not 16:9 assumed. A
	# virtual display hands out whatever screen it was started with, and a sheet
	# framed for another aspect cuts the outer column off both ends of every
	# row. The whole point of this sheet is that every pose is on it.
	var view := get_viewport().get_visible_rect().size
	var aspect: float = view.x / view.y if view.y > 0.0 else 16.0 / 9.0
	_camera.size = maxf(top - bottom + 0.4, span / aspect)
	var centre := Vector3(0.0, (top + bottom) * 0.5 / cos(elevation), 0.0)
	_camera.position = centre + Vector3(0.0, sin(elevation), cos(elevation)) * 60.0
	_camera.far = 200.0
	_camera.look_at(centre, Vector3.UP)


func _draw_pose_sheet() -> void:
	var clock := _anim_clock()
	_alpha = 1.0
	for i in _players.size():
		var node: Node3D = _players[i]
		node.position = _curr.player_pos[i]
		# Hold each one-shot at the requested point in its arc rather than
		# letting it play out and freeze on the last frame.
		var anim: int = _curr.player_anim[i]
		var span: float = ANIM_SECONDS.get(anim, 1.0)
		node.set_meta("anim", anim)
		node.set_meta("anim_started", _elapsed - _pose_u * span)
		_pose(node, i, clock)


# --- Frame ------------------------------------------------------------------


func _process(delta: float) -> void:
	# The audit runs at one tick a frame, whatever the machine does.
	if _audit != null:
		delta = SimConsts.DT
	_elapsed += delta
	if _pose_sheet:
		_draw_pose_sheet()
		_maybe_shoot()
		return
	if _match == null:
		return
	if _animation_study:
		_process_animation_study(delta)
		return
	if _seek_target >= 0:
		_run_seek()
		_draw_frame(1.0, 0.0)
		_update_debug(delta)
		return
	var started := Time.get_ticks_usec()
	if _sheet_frames > 0:
		_run_sheet()
		return
	if _replay.playing:
		_play_replay(delta)
		return
	_sync_feed()
	_perf.frame(delta, _feed.buffered(), _feed.running())
	var stepped := 0
	if not _paused and not _finished() and (not _study or _elapsed >= _study_ready_at):
		_accumulator += delta * _speed
		var budget := 0
		while _accumulator >= SimConsts.DT and budget < 2000:
			if not _advance():
				break
			_accumulator -= SimConsts.DT
			budget += 1
			# The replay cuts in on its tick, not a frame's worth of ticks on.
			if _replays and _replay.due(_curr.tick):
				break
		stepped = budget
	if _replays and not _paused and not _scrubbing and _replay.due(_curr.tick):
		_start_replay()
		return
	# Stop on the marked tick rather than sail past it. The five seconds before it
	# have just been played; from here it is `.` and `,`.
	if _mark_tick >= 0 and _curr.tick >= _mark_tick:
		_marked_at = _mark_tick
		_mark_tick = -1
		_paused = not _play_through
	# A scenario plays itself out and starts again on the next seed. The quality
	# ladder is deliberately not walked: the situation is the variable being
	# watched, and changing the squads under it every repeat would be a second.
	# Where it ends is `_watch_scenario`'s.
	if _scenario_end_tick >= 0 and _curr.tick >= _scenario_end_tick and not _paused:
		# On the tour the repeat stays on this scenario, a new seed each time,
		# like the single-scenario watch; only N steps to the next one.
		# For a recorded clip (`tools/reel.sh`): the frame this one ends on.
		print("scenario over at frame %d" % Engine.get_frames_drawn())
		_go_to_match(match_seed if _study else match_seed + 1)
		return
	_check_full_time()
	if _study and _scoreboard != null:
		_scoreboard.prompt = "PASS STUDY  %s%.2fx   SPACE pause   [ ] speed   . step   R replay" % [
			"PAUSED  " if _paused else "", _speed]
	# How much simulated time this frame covered, which is what the ball's roll
	# is integrated over. Not the frame delta: at 2x or 8x the sim advances
	# several ticks per frame, and a ball rolling at wall-clock speed under a
	# match running at eight times that skids across the grass.
	# Stepped back through the history there is no next snapshot to interpolate
	# toward, so the frame is drawn on the sample itself.
	var alpha := 1.0 if _scrubbing else clampf(_accumulator / SimConsts.DT, 0.0, 1.0)
	_draw_frame(alpha, float(stepped) * SimConsts.DT)
	if _audit != null and _audit.observe(self):
		var code := _audit.finish(self)
		_audit = null
		get_tree().quit(code)
		return
	_update_debug(delta)
	_maybe_shoot()
	_maybe_bookmark()
	_perf.note_view(Time.get_ticks_usec() - started)


## Watching runs the match on its own thread, the debug overlay, a scenario
## and the study included: what the overlay reads comes beside each snapshot
## (`MatchDebugTap`). The pose audit reads the live context every frame and a
## seek has to stop on a tick, so those step it here; so does anything that
## flips a `sim/` static or reads the context whole, which stops the thread
## first (`_toggle_debug`, `_maybe_bookmark`).
func _sync_feed() -> void:
	var threaded := _audit == null and _seek_target < 0
	# Half a second of the picture ahead, and never less than a second of
	# football: at 8x a second is a few frames, and one slow one drains it.
	_feed.set_ahead(int(SimConsts.TICK_HZ * maxf(1.0, _speed * 0.5)))
	if threaded:
		_feed.start()
	else:
		_feed.stop()


## One tick onto the picture: the next the thread has queued, or one stepped
## here once it is stopped and its queue drawn. False at full time.
func _advance() -> bool:
	if _feed.running():
		var queued := _feed.buffered() > 0
		var t := Time.get_ticks_usec()
		if not _feed.wait():
			return false
		if not queued:
			_perf.note_wait(Time.get_ticks_usec() - t)
	if _feed.buffered() > 0:
		_prev.copy_from(_curr)
		_landed(_feed.take(_curr))
		return true
	if _match.finished:
		return false
	_prev.copy_from(_curr)
	_tick_here()
	_landed(_tap.take(_match.ctx) if _tap != null else null)
	return true


## One tick on the main thread, the thread stopped.
func _tick_here() -> void:
	_feed.apply_late()
	var t := Time.get_ticks_usec()
	_match.tick()
	_perf.note_tick(Time.get_ticks_usec() - t)
	_match.write_snapshot(_curr)


## A tick has reached the picture, with the overlay's copy of it if one was
## taken.
func _landed(frame: MatchDebugFrame) -> void:
	_watch_scenario()
	if frame != null:
		_curr_frame = frame
		_log.add(frame)
	_record_history()
	# A seek runs through goals nobody watched; the recording starts after it.
	if _replays and _seek_target < 0:
		_replay.record(_curr)


## The goal again. The live pair is put aside and the match takes no ticks
## until the replay ends, so it carries on from the tick it stopped on.
func _start_replay() -> void:
	_replay_prev.copy_from(_prev)
	_replay_curr.copy_from(_curr)
	print("replay: the goal at t%d, live again at t%d" % [_replay.goal_tick, _curr.tick])
	_replay.start()
	_replay.show(_prev, _curr)
	_camera.position = Vector3(_replay.goal_end * (_pitch.half_length + REPLAY_BEHIND), REPLAY_HEIGHT, 0.0)
	_camera_aim = _aim_for(_curr.ball_pos)
	if _scoreboard != null:
		_replay_prompt = _scoreboard.prompt
		_scoreboard.prompt = "REPLAY   ANY KEY  LIVE"


func _play_replay(delta: float) -> void:
	if not _replay.advance(delta):
		_end_replay()
		return
	var alpha := _replay.show(_prev, _curr)
	_draw_frame(alpha, delta * MatchGoalReplay.SPEED)
	_maybe_shoot()


## Back to the live match, from where it was held.
func _end_replay() -> void:
	_replay.stop()
	_prev.copy_from(_replay_prev)
	_curr.copy_from(_replay_curr)
	_drawn_tick = _curr.tick
	_place_camera()
	if _scoreboard != null:
		_scoreboard.prompt = _replay_prompt


## The situation ending is what ends a scenario's watch, and the clock is only
## the backstop. `SimScenario.live` is the rule the table scores by, so the last
## thing on screen is the thing the row counted. Asked of every tick rather than
## of the last one in each frame, or where it ends would depend on the frame rate.
func _watch_scenario() -> void:
	if _scenario == null:
		return
	if not _scenario_started:
		_scenario_started = _curr.in_play
	if _scenario_end_tick > _scenario_hold_end \
			and not _scenario.live_at(_curr.in_play, _curr.possession_team, _scenario_started):
		_scenario_hold_end = _curr.tick + int(SCENARIO_HOLD / SimConsts.DT)
		_scenario_end_tick = mini(_scenario_end_tick, _scenario_hold_end)


## Full time on the picture, which is behind the match while the thread runs.
func _finished() -> bool:
	if _feed.running():
		return _feed.drained()
	return _feed.buffered() == 0 and _match.finished


func _exit_tree() -> void:
	if _feed != null:
		_feed.stop()


## Full time. The match stops of its own accord and the board already says so;
## what was missing was any way out of it. Without this the view sat on a still
## pitch until it was killed, and watching a second match meant relaunching.
##
## It waits to be asked rather than rolling on by itself: the last thing that
## happens in a match is usually the thing worth looking at, and a view that cut
## to a fresh kick-off after a few seconds would take it away.
func _check_full_time() -> void:
	if not _finished() or _full_time:
		return
	_full_time = true
	print("full time: seed %d, %s %d - %d %s, %s" % [
		match_seed, _match.ctx.teams[0].short_name,
		_curr.score[0], _curr.score[1], _match.ctx.teams[1].short_name,
		_quality_text(),
	])
	if _scoreboard != null:
		# The board names what N is about to show, because the next match is a
		# different pair of squads and that is the reason to press it. Pinned,
		# there is nothing to name: every match is the pair on the command line.
		var next := _next_quality_text()
		_scoreboard.prompt = "N  NEXT MATCH%s   R  AGAIN" % ("  " + next if next != "" else "")


func _maybe_shoot() -> void:
	if _shot_after <= 0.0 or _elapsed < _shot_after:
		return
	_shot_after = -1.0
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(_shot_path)
	print("saved %s at %d-%d, minute %.1f" % [
		_shot_path, _curr.score[0], _curr.score[1], _curr.clock / 60.0,
	])
	get_tree().quit()


# --- The debug overlay ------------------------------------------------------


func _process_animation_study(delta: float) -> void:
	if not _paused and _elapsed >= _study_ready_at:
		_animation_time += delta * _speed
		if _animation_time >= AnimationStudy.SECONDS:
			_animation_time = fmod(_animation_time, AnimationStudy.SECONDS)
			_animation_clip = -1
	var tick := int(floor(_animation_time / SimConsts.DT))
	var clip := int(_animation_time / 2.0) if _animation_group != 0 else 0
	var old_tick := _curr.tick
	var caption: String = AnimationStudy.sample(_curr, _animation_group, tick)
	_prev.copy_from(_curr)
	if clip != _animation_clip or tick < old_tick:
		for node in _players:
			for key in node.get_meta_list():
				if String(key).begins_with("gait_") or String(key).begins_with("turn_") \
						or String(key).begins_with("touch_support_") or String(key).begins_with("hold_") or String(key).begins_with("slide_") \
						or String(key).begins_with("tackle_") or String(key).begins_with("stumble_") or String(key).begins_with("shield_") or key == &"contact_plant":
					node.remove_meta(key)
		_animation_clip = clip
	# These samples have explicit action starts, so stepping backwards shows
	# the same phase instead of restarting a pose when its enum changes.
	for i in mini(_players.size(), _curr.player_count):
		var anim: int = _curr.player_anim[i]
		var start := float(clip) * 2.0 + 0.5
		# A sample with two touches in a clip starts each from its own.
		if _curr.player_touch_tick[i] >= 0 and anim != SimConsts.Anim.IDLE:
			start = float(_curr.player_touch_tick[i]) * SimConsts.DT
		if anim == SimConsts.Anim.FALL:
			start = float(clip) * 2.0
		elif anim == SimConsts.Anim.GET_UP:
			start = float(clip) * 2.0 + 1.2
		if _animation_group == 8 and clip >= 2 and i == 0 and anim == SimConsts.Anim.IDLE:
			var end := float(clip) * 2.0 + 1.2 - SimConsts.DT
			if _animation_time >= end and _animation_time - end < 0.4:
				_players[i].set_meta("slide_clock", end)
				_players[i].set_meta("slide_phase", 1.0 - SimConsts.DT / 0.7)
				_players[i].set_meta("slide_foot", _curr.player_foot[i])
		_players[i].set_meta("anim", anim)
		_players[i].set_meta("anim_started", start)
		_players[i].set_meta("contact_y", _curr.player_touch_pos[i].y
			if _curr.player_touch_pos[i].is_finite() else _curr.ball_pos.y)
	_animation_label.text = "1 Movement   2 Ball control   3 Contact   4 Recovery   5 Keeper   6 Cuts   7 Starts   8 Control   9 Tackles   0 Stumbles\n%s / %s  %s — %s\n%s%.2fx   SPACE pause   [ ] speed   , . step   N next   R replay\nControlled animation samples" % [
		_animation_group + 1, AnimationStudy.TITLES.size(), AnimationStudy.TITLES[_animation_group], caption,
		"PAUSED  " if _paused else "", _speed]
	_draw_frame(1.0, maxf(float(tick - old_tick) * SimConsts.DT, 0.0))
	_maybe_shoot()


func _animation_study_key(key: int) -> bool:
	if (key >= KEY_1 and key <= KEY_9) or key == KEY_0:
		_animation_group = 9 if key == KEY_0 else key - KEY_1
		_go_to_match(match_seed)
		return true
	if key == KEY_N:
		_animation_group = (_animation_group + 1) % AnimationStudy.TITLES.size()
		_go_to_match(match_seed)
		return true
	if key == KEY_PERIOD or key == KEY_COMMA:
		_paused = true
		var tick := int(floor(_animation_time / SimConsts.DT)) + (1 if key == KEY_PERIOD else -1)
		_animation_time = clampf(float(tick) * SimConsts.DT, 0.0, AnimationStudy.SECONDS - SimConsts.DT)
		_process_animation_study(0.0)
		return true
	# The football debugger reads a live simulation, which these pose samples
	# deliberately do not run.
	return key == KEY_F1


func _update_debug(delta: float) -> void:
	if _overlay == null or not _debug:
		return
	# The context for the names and shirts alone, which a match never changes.
	var ctx := _match.ctx
	if _tap != null:
		_tap.grid = _debug_world.layer_on(MatchDebugWorld.L_VALUE)
	_overlay.status_line = _status_text()
	_overlay.perf_lines = _perf.lines
	_overlay.layer_line = _debug_world.layer_help()
	_show_name_tags(_debug_world.layer_on(MatchDebugWorld.L_NAMES))
	# Everything the panels and the annotations say is about the moment on screen,
	# which is a recorded one while the picture is stepped back. The overlay is
	# handed the live snapshot as well, because the ticker goes on reading the
	# event log forward however far back the picture has been wound.
	var frame := _shown_frame()
	_overlay.show_state(ctx, _live_curr if _scrubbing else _curr, frame, _log, delta)
	_debug_world.show_state(frame, _curr, _trail(), _focus_player(frame), _overlay.latched())


## The moment being shown: a recorded frame while stepped back, otherwise the
## tick on screen's, so the annotations move with the match at every frame rate
## rather than at the sample rate.
func _shown_frame() -> MatchDebugFrame:
	if _scrubbing and not _frames.is_empty():
		return _frames[maxi(_frames.size() - 1 - _scrub, 0)]
	return _curr_frame if _curr_frame != null else _no_frame


## The trail samples, ending at the moment on screen. Drawing the whole buffer
## would draw the future over a picture that has been stepped back.
func _trail() -> Array[SimSnapshot]:
	var end := _history.size() - _scrub
	return _history.slice(maxi(end - TRAIL_SAMPLES, 0), maxi(end, 0))


## Whose head the overlay is inside: the pinned man if there is one, otherwise
## whoever had the ball at the moment on screen.
func _focus_player(frame: MatchDebugFrame) -> int:
	if _overlay != null and _overlay.pinned >= 0:
		return _overlay.pinned
	return frame.possession_player if frame.possession_player >= 0 else frame.last_touch


func _record_history() -> void:
	if not _debug:
		return
	# A seek runs through the whole match to get where it is going, and only its
	# last thirty seconds can ever be stepped back through. Capturing a frame for
	# every sample of the hour before that is an hour of copying nobody reads.
	if _seek_target >= 0 and _curr.tick < _seek_target - HISTORY_MAX * HISTORY_EVERY:
		return
	_history_countdown -= 1
	if _history_countdown > 0:
		return
	_history_countdown = HISTORY_EVERY
	var snap := SimSnapshot.new()
	snap.copy_from(_curr)
	_history.append(snap)
	# A frame is never written once taken, so the recording keeps the one drawn.
	_frames.append(_shown_frame())
	if _history.size() > HISTORY_MAX:
		_history.remove_at(0)
		_frames.remove_at(0)


func _status_text() -> String:
	if _seek_target > 0:
		var percent := 100 * _curr.tick / maxi(_seek_target, 1)
		if _seek_is_rewind:
			return "re-simulating to t%d — %d%%" % [_seek_target, percent]
		return "seeking to the marked tick %d — %d%%" % [_mark_tick, percent]
	if _mark_tick >= 0:
		return "the mark is %.1f s away" % (float(_mark_tick - _curr.tick) * SimConsts.DT)
	if _scrubbing:
		var oldest := " (earliest recorded)" if _scrub >= _history.size() - 1 else ""
		return ("STEPPED BACK %.1f s%s   , . a sample   < > half a second"
			+ "   enter play on from here   space live") % [
			float(_scrub * HISTORY_EVERY) * SimConsts.DT, oldest,
		]
	# The compressed clock cannot be changed once the match is built, so a match
	# opened with F1 rather than started with --debug is being read at 30x. Saying
	# so is the whole of the fix available from here.
	var compressed := ""
	if clock_rate > 4.0:
		compressed = "   clock %.0fx — restart with --debug to read this properly" % clock_rate
	var mark := "   AT THE MARK t%d" % _marked_at if _marked_at >= 0 else ""
	# The seed belongs on the line the moment there is more than one match in a
	# session: every bookmark and replay command names one, and by the third match
	# nobody remembers which they are watching.
	# The quality is on the line for the same reason the seed is: three matches
	# into a session the sides have changed twice and nothing else on screen says
	# which pair is playing.
	return ("seed %d   %s   %sx%.2f   space pause   [ ] speed   . step   , back   < > jump"
		+ "   M mark   N next   R again   click pin   F1 off%s%s") % [
		match_seed, _quality_text(), "PAUSED  " if _paused else "",
		_speed, mark, compressed,
	]


func _set_speed(step: int) -> void:
	_leave_scrub()
	_speed_step = clampi(step, 0, SPEED_LADDER.size() - 1)
	_speed = SPEED_LADDER[_speed_step]


## One tick, paused. The other half of slow motion: at 0.1x a touch still takes
## six frames, and some of what looks wrong happens inside one.
##
## Stepped back, it walks forward through the recording instead, `samples` at a
## time — the same jump `,` made, so a big step back is undone by a big step
## forward and the moment can be crossed and re-crossed.
func _step_forward(samples := STEP_SAMPLES) -> void:
	if _scrubbing:
		_scrub -= samples
		if _scrub <= 0:
			_leave_scrub()
		else:
			_show_scrub()
		return
	_paused = true
	if not _advance():
		return
	# A manual step displays the tick just taken, even when interpolation's
	# accumulator was zero when playback was paused.
	_prev.copy_from(_curr)
	_accumulator = 0.0


## Back through the recording, one sample or ten. The simulation is not rewound
## — it cannot be — so this moves the picture, and the panels move with it.
func _step_back(samples := STEP_SAMPLES) -> void:
	if _history.size() < 2:
		return
	if not _scrubbing:
		_live_prev.copy_from(_prev)
		_live_curr.copy_from(_curr)
		_scrubbing = true
		_paused = true
		_scrub = 0
	_scrub = mini(_scrub + samples, _history.size() - 1)
	_show_scrub()


func _show_scrub() -> void:
	var i := _history.size() - 1 - _scrub
	_curr.copy_from(_history[i])
	_prev.copy_from(_history[maxi(i - 1, 0)])


func _leave_scrub() -> void:
	if not _scrubbing:
		return
	_scrubbing = false
	_scrub = 0
	_prev.copy_from(_live_prev)
	_curr.copy_from(_live_curr)


## Play on from the moment on screen, rather than from where the match has got
## to. What the step-back is for half the time: the thing that looked wrong went
## past, and the question is what happens next if it is watched properly.
##
## The simulation cannot be rewound. Nothing in `sim/` runs backwards, and a good
## deal of what a tick reads is static — the off-ball intents, the chase
## assignment, the duel scratch — so there is no one object to put back. What
## there is instead is determinism: the same seed re-simulates the same match,
## tick for tick, which is what `./run.sh determinism` exists to check. So the
## match is built again from the seed and fast-forwarded to the tick on screen,
## and from there the football is live again — the next pass goes where the
## decision takes it, not where the recording said it went.
##
## It costs what those minutes cost the first time. The seek runs across frames
## with a percentage on the status line, so a rewind an hour into a match is a
## wait rather than a freeze. Stepping back and playing on twice in the same
## minute pays it twice; there is nothing cheaper while the sim keeps state in
## statics.
func _play_from_here() -> void:
	if not _scrubbing:
		return
	var target := _curr.tick
	_scrubbing = false
	_scrub = 0
	_marked_at = -1
	_pin_held = _overlay.pinned if _overlay != null else -1
	# Everything the recording holds is about to be simulated again, and the sink
	# with it. `_start_match` clears both.
	_start_match(match_seed)
	if target <= 0:
		return
	_seek_target = target
	_seek_is_rewind = true
	print("playing on from t%d: re-simulating seed %d from kick-off" % [target, match_seed])


## Pins the player nearest the click. The ray is dropped onto the plane the
## players stand on, which is close enough at this camera height.
func _pin_at(at: Vector2) -> void:
	if _camera == null or _overlay == null:
		return
	var origin := _camera.project_ray_origin(at)
	var dir := _camera.project_ray_normal(at)
	if absf(dir.y) < 0.0001:
		return
	var travel := -origin.y / dir.y
	if travel <= 0.0:
		return
	var point := origin + dir * travel
	var best := -1
	var best_distance := 3.0
	for i in _curr.player_count:
		if _curr.player_on_pitch[i] == 0:
			continue
		var d := SimConsts.horizontal_length(_curr.player_pos[i] - point)
		if d < best_distance:
			best_distance = d
			best = _curr.player_id[i]
	_overlay.pinned = best


# --- Bookmarks --------------------------------------------------------------


## Writes the moment to a file, with the frame beside it.
##
## This is the point of the whole overlay. "It looked like he ignored an obvious
## pass" becomes a seed, a tick and a candidate list, which re-runs identically
## and can be read by somebody who was not watching.
func _maybe_bookmark() -> void:
	if _bookmark_after > 0.0 and _elapsed >= _bookmark_after:
		_bookmark_after = -1.0
		_bookmark_pending = true
	if not _bookmark_pending:
		return
	_bookmark_pending = false
	# Written from the sink and the event log, which are the thread's while it
	# runs. `_sync_feed` starts it again next frame.
	_feed.stop()
	var folder := "res://bookmarks"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var stem := "seed%d-t%d" % [match_seed, _curr.tick]
	var file := FileAccess.open("%s/%s.md" % [folder, stem], FileAccess.WRITE)
	if file == null:
		printerr("could not write a bookmark into %s" % ProjectSettings.globalize_path(folder))
		return
	var frame := _shown_frame()
	file.store_string(_bookmark_text(frame))
	file.close()
	# The same moment as data (`ToolBookmark`): everything the match was built
	# from, so whatever reopens it reopens this match, and the note.
	var data := {
		"seed": match_seed, "tick": _curr.tick, "clock": _curr.clock,
		"score": [_curr.score[0], _curr.score[1]], "note": _bookmark_note,
		"options": ToolBookmark.options_data(_match_opts, _home_plan, _away_plan),
		"exp": ToolExperiments.changed(),
		"possession_team": frame.possession_team,
		"ball": [_curr.ball_pos.x, _curr.ball_pos.y, _curr.ball_pos.z],
		"replay": _replay_command(_curr.tick),
	}
	var json := FileAccess.open("%s/%s.json" % [folder, stem], FileAccess.WRITE)
	if json != null:
		json.store_string(JSON.stringify(data, "  "))
		json.close()
	_bookmark_note = ""
	print("bookmark: %s" % ProjectSettings.globalize_path("%s/%s.md" % [folder, stem]))
	print("  %s" % _replay_command(_curr.tick))
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, stem])


## M: the match paused, and a line to say what looked wrong. Enter writes the
## bookmark with it (empty is fine); escape writes nothing.
func _ask_note() -> void:
	if _note_edit == null:
		_note_edit = LineEdit.new()
		_note_edit.placeholder_text = "what looked wrong?   enter marks it, escape does not"
		_note_edit.custom_minimum_size = Vector2(640.0, 36.0)
		_note_edit.add_theme_font_size_override("font_size", 18)
		_note_edit.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_note_edit.position.y -= 90.0
		_note_edit.text_submitted.connect(_note_done)
		_note_edit.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
				_note_edit.accept_event()
				_close_note())
		_overlay.get_parent().add_child(_note_edit)
	_note_was_paused = _paused
	_paused = true
	_note_edit.text = ""
	_note_edit.show()
	_note_edit.grab_focus()


func _note_done(text: String) -> void:
	_bookmark_note = text.strip_edges()
	_close_note()
	_bookmark_pending = true


func _close_note() -> void:
	_note_edit.release_focus()
	_note_edit.hide()
	_paused = _note_was_paused


## The marked moment as words. Written from the frame rather than the context,
## so a moment marked after stepping back describes the picture that was marked
## and not the one the sim has since reached.
func _bookmark_text(frame: MatchDebugFrame) -> String:
	var ctx := _match.ctx
	var tick := frame.tick
	var window := SimConsts.TICK_HZ * 8
	var out := PackedStringArray()
	out.append("# seed %d, tick %d (%s), %s %d - %d %s" % [
		match_seed, tick, SimDebug.clock_text(_curr.clock),
		ctx.teams[0].short_name, _curr.score[0], _curr.score[1], ctx.teams[1].short_name,
	])
	out.append("")
	if _bookmark_note != "":
		out.append("> %s" % _bookmark_note)
		out.append("")
	out.append("    %s" % _replay_command(tick))
	out.append("")
	out.append("%s, phase %s, ball %.1f m/s at (%.1f, %.1f)" % [
		"in play" if frame.in_play else "dead ball",
		MatchDebugOverlay.PHASE_NAMES[frame.phase], _curr.ball_vel.length(),
		_curr.ball_pos.x, _curr.ball_pos.z,
	])

	out.append("\n## Around the ball\n")
	var ball := Vector3(_curr.ball_pos.x, 0.0, _curr.ball_pos.z)
	for i in frame.count:
		if frame.on_pitch[i] == 0:
			continue
		var distance := SimConsts.horizontal_length(frame.pos[i] - ball)
		if distance > 20.0:
			continue
		var p := ctx.players[i]
		out.append("- #%d %s %s (%s), %.0f m from the ball, pressure %.1f, offering %s, chase %s" % [
			p.shirt, SimRole.name_of(p.role), p.player_name, ctx.teams[p.team].short_name,
			distance, frame.pressure[i],
			SimOffBall.KIND_NAMES[frame.intent[i]],
			["none", "primary", "support"][frame.chase[i]],
		])

	out.append("\n## Decisions\n")
	out.append("```")
	for rec in SimDebug.between(tick - window, tick):
		for line in SimDebug.describe(rec):
			out.append(line)
	out.append("```")

	out.append("\n## Events\n")
	out.append("```")
	for e in ctx.telemetry.events:
		var t := int(e["t"])
		if t < tick - window or t > tick:
			continue
		var text := SimDebug.event_text(ctx, e)
		if text != "":
			out.append("t%-7d %s" % [t, text])
	out.append("```")
	return "\n".join(out) + "\n"


## Opens a marked moment: the same seed, fast-forwarded to five seconds before
## the tick, played at quarter speed, and paused on the tick itself.
##
## `./run.sh replay` reads a bookmark back as words. This watches it again, as
## many times as it takes, which is the half a description of a moment cannot
## replace. Takes `seed7-t34210`, the file name, or a path to it.
##
## The flags are read out of the file rather than assumed, because the seed alone
## does not identify the match: a compressed clock and a scaled pitch are
## different matches from the same seed, and the tick would land somewhere else.
func _load_bookmark(arg: String) -> void:
	var path := arg if arg.ends_with(".md") else arg + ".md"
	if not path.contains("/"):
		path = "res://bookmarks/".path_join(path)
	var found := RegEx.create_from_string("seed(\\d+)-t(\\d+)").search(path.get_file())
	if found == null:
		printerr("--from-bookmark wants a bookmark named seedN-tT, not %s" % arg)
		return
	match_seed = int(found.get_string(1))
	_mark_tick = int(found.get_string(2))
	_debug = true

	# Marked with its `.json`, the match is rebuilt from all of what built it.
	var b := ToolBookmark.read(path)
	if not b.is_empty():
		var o: Dictionary = b.get("options", {})
		clock_rate = float(o.get("clock_rate", clock_rate))
		_clock_rate_given = true
		pitch_scale = float(o.get("pitch_scale", pitch_scale))
		small_sided = bool(o.get("small_sided", small_sided))
		minutes = float(o.get("minutes", minutes))
		world_seed = int(o.get("world_seed", world_seed))
		home_club = int(o.get("home_club", home_club))
		away_club = int(o.get("away_club", away_club))
		_pin_quality(float(o.get("home_quality", 0.6)), float(o.get("away_quality", 0.6)))
		_home_plan = str(o.get("home_plan", ""))
		_away_plan = str(o.get("away_plan", ""))
		if str(o.get("scenario", "")) != "":
			_scenario = SimScenarios.by_name(o["scenario"])
		ToolBookmark.apply_switches(b)
		if str(b.get("note", "")) != "":
			print("marked: %s" % b["note"])
		return

	if not FileAccess.file_exists(path):
		printerr("no bookmark at %s — replaying the seed with this view's own settings, "
			% ProjectSettings.globalize_path(path)
			+ "so the tick will only line up if they match the ones it was marked under")
		return
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if not line.contains("run.sh replay"):
			continue
		var words := line.split(" ", false)
		for i in words.size():
			if words[i] == "--clock-rate" and i + 1 < words.size():
				clock_rate = float(words[i + 1])
				_clock_rate_given = true
			elif words[i] == "--urgency" and i + 1 < words.size():
				urgency = float(words[i + 1])
			# Half time is at half the match's length, so a moment marked in
			# a shorter run only replays at the same length.
			elif words[i] == "--minutes" and i + 1 < words.size():
				minutes = float(words[i + 1])
			elif words[i] == "--pitch-scale" and i + 1 < words.size():
				pitch_scale = float(words[i + 1])
			elif words[i] == "--home" and i + 1 < words.size():
				_pin_quality(float(words[i + 1]), -1.0)
			elif words[i] == "--away" and i + 1 < words.size():
				_pin_quality(-1.0, float(words[i + 1]))
			elif words[i] == "--small":
				small_sided = true
		break


## Starts a seek from the newest saved state short of `tick`, if that is
## further on than the match (`ToolCheckpoints`): a late bookmark or a rewind
## then costs the stretch since it rather than the match so far. Short of the
## recording's reach before the target, so the step-back still has its thirty
## seconds. A seek saves the states it plays past.
func _jump_toward(tick: int) -> void:
	var at := ToolCheckpoints.nearest(_match_opts, tick)
	if at <= _match.ctx.tick_index:
		return
	_feed.stop()
	_match = ToolCheckpoints.read(_match_opts, at)
	_feed = MatchFeed.new(_match)
	_feed.perf = _perf
	_feed.opts = _match_opts
	if _tap != null:
		_attach_tap()
	_match.write_snapshot(_curr)
	_prev.copy_from(_curr)
	print("seek: from the state saved at t%d" % at)


## One frame of the sheet a call: the match stepped on, drawn, read back once
## it is on screen, and laid into the sheet. Stepped here, not on the thread,
## so each frame is exactly the tick it is labelled with.
func _run_sheet() -> void:
	if _sheet_busy:
		return
	_sheet_busy = true
	var every := maxi(int(round(_sheet_every * SimConsts.TICK_HZ)), 1)
	if _sheet_done > 0:
		for _i in every:
			if not _advance():
				break
	_prev.copy_from(_curr)
	_draw_frame(1.0, float(every) * SimConsts.DT)
	if _overlay != null:
		_overlay.visible = false
	_update_debug(0.0)
	# Each frame says where it is against the mark, on the board's own line.
	_scoreboard.prompt = "%+.2f S   T%d" % [float(_curr.tick - _sheet_mark) * SimConsts.DT, _curr.tick]
	await RenderingServer.frame_post_draw
	var shot := get_viewport().get_texture().get_image()
	var cell := Vector2i(shot.get_width() / 2, shot.get_height() / 2)
	shot.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
	if _sheet_image == null:
		var rows := ceili(float(_sheet_frames) / _sheet_cols)
		_sheet_image = Image.create(cell.x * _sheet_cols, cell.y * rows, false, shot.get_format())
	var at := Vector2i((_sheet_done % _sheet_cols) * cell.x, (_sheet_done / _sheet_cols) * cell.y)
	_sheet_image.blit_rect(shot, Rect2i(Vector2i.ZERO, cell), at)
	_sheet_done += 1
	if _sheet_done >= _sheet_frames or _match.finished:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_sheet_path.get_base_dir()))
		_sheet_image.save_png(_sheet_path)
		print("sheet: %s" % ProjectSettings.globalize_path(_sheet_path))
		get_tree().quit()
		return
	_sheet_busy = false


## Fast-forwards toward the mark, a frame's worth at a time.
func _run_seek() -> void:
	if not _seek_jumped:
		_seek_jumped = true
		# A lead longer than the run-up starts inside the seek. The state
		# jumped from is the build's, so it is one from before the switches
		# go on, and nothing is saved once they are.
		var late := _exp_late != "" and not _seek_is_rewind and _exp_lead > MARK_PRELUDE
		var late_from := _seek_target + MARK_PRELUDE - _exp_lead
		_jump_toward(mini(_seek_target - HISTORY_MAX * HISTORY_EVERY, late_from) if late
			else _seek_target - HISTORY_MAX * HISTORY_EVERY)
		if late:
			_feed.late_exp = _exp_late
			_feed.late_tick = maxi(late_from, 0)
			_exp_late = ""
	var deadline := Time.get_ticks_msec() + _seek_budget_ms
	while _match.ctx.tick_index < _seek_target and not _match.finished:
		_prev.copy_from(_curr)
		_tick_here()
		if _curr.tick % ToolCheckpoints.EVERY == 0 and not (_feed.late_exp != "" and _feed.late_tick < 0):
			ToolCheckpoints.save(_match, _match_opts)
		# Copied out only for the stretch the recording can reach: an hour of
		# frames on the way there is an hour of copying nobody reads.
		var near := _curr.tick >= _seek_target - HISTORY_MAX * HISTORY_EVERY
		_landed(_tap.take(_match.ctx) if _tap != null and near else null)
		if Time.get_ticks_msec() >= deadline:
			return
	_seek_target = -1
	if _exp_late != "" and not _seek_is_rewind:
		_feed.late_exp = _exp_late
		_feed.late_tick = _match.ctx.tick_index + MARK_PRELUDE - _exp_lead
		_exp_late = ""
	# For a recorded clip (`tools/reel.sh`): the frame the run-up starts on.
	if not _seek_is_rewind:
		print("run-up from frame %d" % Engine.get_frames_drawn())
	# Quarter speed for the run-up to a mark. A rewind is not a run-up: the owner
	# has just been watching at some speed and wants the same football back.
	if not _seek_is_rewind:
		_set_speed(_mark_speed_step)
	elif _overlay != null and _pin_held >= 0:
		_overlay.pinned = _pin_held
	_seek_is_rewind = false
	_pin_held = -1
	# The camera put on the ball rather than left chasing it across the ninety
	# seconds it has just skipped.
	_place_camera()


## The command that re-simulates this moment. The flags matter: the compressed
## clock and a scaled pitch are different matches from the same seed.
func _replay_command(tick: int) -> String:
	# Always, because the replay's own default is the compressed clock and the
	# debug overlay's is real time: leaving it off is a different match.
	var extra := " --clock-rate %s" % clock_rate
	if _scenario != null:
		extra += " --scenario %s" % _scenario.name
	if pitch_scale != 1.0:
		extra += " --pitch-scale %s" % pitch_scale
	if small_sided:
		extra += " --small"
	# The squads are part of the match too: the same seed at another quality is
	# eleven other men, and the tick lands somewhere unrelated.
	var quality := _quality()
	if quality[0] != 0.6 or quality[1] != 0.6:
		extra += " --home %s --away %s" % [quality[0], quality[1]]
	# And the world's clubs, when the match is one of the world's: the seed
	# alone gives a generated squad with other men in it.
	if world_seed >= 0:
		extra += " --world %d --home-club %d --away-club %d" % [world_seed, home_club, away_club]
	if minutes != 90.0:
		extra += " --minutes %s" % minutes
	if ToolExperiments.changed() != "":
		extra += " --exp %s" % ToolExperiments.changed()
	return "./run.sh replay --seed %d --tick %d --around 6%s" % [match_seed, tick, extra]


func _draw_frame(alpha: float, sim_dt: float) -> void:
	_alpha = alpha
	var ball_pos := _prev.ball_pos.lerp(_curr.ball_pos, alpha)
	# The drawn ball is bigger than the simulated one, so on the ground its centre
	# has to sit at the drawn radius or it is buried to the waist in the grass --
	# above the grass at that point, which is not a constant. The floor used to be
	# BALL_DRAW_RADIUS flat, and it swallowed the whole of the ball's movement over
	# the bumps, since the undulation is smaller than the difference between the
	# drawn radius and the real one.
	ball_pos.y = maxf(ball_pos.y, _turf(ball_pos.x, ball_pos.z) + BALL_DRAW_RADIUS)
	ball_pos = _ball_in_hands(ball_pos)
	_spin_ball(sim_dt)
	_ball.transform = Transform3D(Basis(_ball_roll), ball_pos)
	_update_trail(ball_pos, sim_dt)

	var clock := _anim_clock()
	for i in mini(_players.size(), _curr.player_count):
		var node: Node3D = _players[i]
		if _curr.player_on_pitch[i] == 0:
			node.visible = false
			continue
		node.visible = true
		var pos := _prev.player_pos[i].lerp(_curr.player_pos[i], alpha)
		# Players stand on the grass too. The simulation has them on a plane,
		# because a player's height over the turf is not a thing it models, so the
		# view is where they meet the ground they are actually standing on.
		pos.y += _turf(pos.x, pos.z)
		node.position = pos
		# Orientation, yaw included, is `_pose`'s: it writes the whole rotation
		# in one go so a tilted pose cannot be built on a decomposed Euler.
		_pose(node, i, clock)
	_heads_give_way()

	_bob_crowd()
	_work_camera(ball_pos, _camera_dt())
	_drawn_tick = _curr.tick
	# The board stays on the live score through a replay.
	if _scoreboard != null and not _replay.playing:
		_scoreboard.show_snapshot(_curr)


## Simulated seconds between the frame drawn last and this one, however the
## picture got there: played, stepped a tick at a time, or stepped back through
## the recording.
##
## The camerawork is integrated over this — the pan is a decay toward the ball
## and the cut is on a timer — so it has to be the time the *picture* moved, not
## the time the match advanced. Given the played time alone the camera sat dead
## still while the ball jumped five seconds up the pitch, and stepping back
## through a move meant watching it from wherever the camera happened to be
## pointing when the picture stopped.
##
## Unsigned, because a camera catching up does not care which way through the
## recording the picture went, and capped, because a fast-forward hands this
## whole minutes at a time and a pan is only ever worth a second of decay.
func _camera_dt() -> float:
	return minf(float(absi(_curr.tick - _drawn_tick)) * SimConsts.DT, CAMERA_DT_MAX)


## Puts the ball in a thrower's hands while he is winding up.
##
## The simulation has no notion of a ball being held: it leaves it on the grass
## at the touchline and launches it from over the thrower's head at the moment of
## release (`SimSetPiece.THROW_HEIGHT`). That is the right model — a held ball is
## not a physical object the engine has to integrate — but drawn literally it is
## a man miming a throw over a ball lying at his feet.
##
## So the view carries it for him, over the half second the pose is winding up,
## and hands it back the instant it is moving. The two positions agree at the
## release, because the release height here and the one the sim launches from are
## the same number, so there is no jump to hide.
func _ball_in_hands(ball_pos: Vector3) -> Vector3:
	# Once it is moving it is the simulation's again, and this must not touch it.
	if _curr.ball_vel.length_squared() > 0.25:
		return ball_pos
	# Caught lying down after a dive: in his hands, not at the height he would
	# hold it standing. A frame old, like the throw.
	for i in mini(_players.size(), _curr.player_count):
		if not _players[i].get_meta("dive_catch", false):
			continue
		var left := _hand(_players[i], "L")
		var right := _hand(_players[i], "R")
		if left.is_finite() and right.is_finite() and left.lerp(right, 0.5).distance_to(ball_pos) < 2.5:
			return left.lerp(right, 0.5)
	for i in mini(_players.size(), _curr.player_count):
		if _curr.player_anim[i] != SimConsts.Anim.THROW or _curr.player_on_pitch[i] == 0:
			continue
		var at := _prev.player_pos[i].lerp(_curr.player_pos[i], _alpha)
		if SimConsts.horizontal_length(at - ball_pos) > 3.0:
			continue
		var u: float = clampf(
			_anim_phase(_players[i], SimConsts.Anim.THROW) / float(ANIM_SECONDS[SimConsts.Anim.THROW]),
			0.0, 1.0
		)
		# The same two ramps the pose swings the arms on, so the ball travels with
		# the hands rather than on its own schedule.
		var back := smoothstep(0.0, THROW_RELEASE, u)
		var whip := smoothstep(THROW_RELEASE, minf(THROW_RELEASE + 0.2, 1.0), u)
		var facing := _facing(i)
		var forward := Vector3(cos(facing), 0.0, sin(facing))
		if _players[i].get_meta("keeper", false):
			# In the throwing hand, read off the arm as last posed (a frame old,
			# since the ball is placed before the figures): from his chest into
			# the hand, and with it over the top.
			var hand := _hand(_players[i], "R")
			var chest := at + Vector3(0.0, _turf(at.x, at.z) + SimKeeper.HOLD_HEIGHT, 0.0) \
				+ forward * SimKeeper.HOLD_REACH
			return chest if not hand.is_finite() else chest.lerp(hand, smoothstep(0.0, 0.25, back))
		return at \
			+ Vector3(0.0, _turf(at.x, at.z) + lerpf(1.5, 2.1, back), 0.0) \
			+ forward * (lerpf(0.0, -0.35, back) + lerpf(0.0, 0.75, whip))
	return ball_pos


## Where a hand holds a ball: past the end of the forearm by the ball's
## radius. The forearm is taken as long as the upper arm. INF without an arm.
static func _hand(node: Node3D, tag: String) -> Vector3:
	var shoulder := _joint(node, "Shoulder" + tag)
	var elbow := _joint(node, "Elbow" + tag)
	if shoulder == null or elbow == null:
		return Vector3.INF
	var upper := shoulder.global_position.distance_to(elbow.global_position)
	var along := elbow.global_basis.orthonormalized() * Vector3.DOWN
	return elbow.global_position + along * (upper + BALL_DRAW_RADIUS * 0.8)


## Turns the ball by the simulation's own angular velocity.
##
## `SimBall` already keeps spin as a proper angular velocity vector and already
## snaps it to rolling without slipping whenever the ball is on the grass — a
## ball running along +X carries spin (0, 0, -v/r). So the roll matching the
## movement is not something the view has to derive or fake: it is what the sim
## says, integrated over the time the sim actually advanced.
##
## What the view used to do was apply two of the three components, at half rate,
## against a fixed step. That is a ball turning at half the speed it travels,
## never turning at all when it moves along Z, and running to its own clock
## rather than the match's. All three are visible as skid.
##
## The one correction the drawn ball does need is for its own size. Rolling
## without slipping is a statement about the surface at the contact point, and
## the surface being watched is the drawn one: a sphere 1.7 times too big,
## turning at the real ball's rate, has its underside going backwards over the
## grass. So the rate comes down by the same factor it was inflated by.
func _spin_ball(sim_dt: float) -> void:
	if sim_dt <= 0.0:
		return
	var spin := _curr.ball_spin / BALL_VISUAL_SCALE
	var rate := spin.length()
	if rate < 1e-4:
		return
	# Pre-multiplied: the spin is an angular velocity in world axes, not in the
	# ball's own.
	_ball_roll = (Quaternion(spin / rate, rate * sim_dt) * _ball_roll).normalized()


## How long each one-shot pose runs on screen.
##
## The simulation holds its own anim for a comparable time (`SimPlayer.play_anim`)
## but the snapshot carries only *which* anim is current, never how far through
## it is. The view times it instead, the same way it derives turn rate — so the
## sim is not asked for anything it does not already need for itself.
## Where in `_pose_dive`'s arc he comes back to the ground: the flight is
## drawn up to it and the floor after it.
const DIVE_LAND := 0.61
const ANIM_SECONDS := {
	SimConsts.Anim.KICK_LIGHT: 0.28,
	SimConsts.Anim.KICK_HARD: 0.36,
	SimConsts.Anim.VOLLEY: 0.4,
	SimConsts.Anim.TRAP: 0.35,
	SimConsts.Anim.JUMP: 0.45,
	SimConsts.Anim.STUMBLE: 0.45,
	SimConsts.Anim.PROTEST: 1.2,
	SimConsts.Anim.HEADER: 0.45,
	# As long as the ball takes to drop from his chest to his feet, near enough:
	# the pose is the whole of that, not the instant of the contact.
	SimConsts.Anim.CHEST: 0.5,
	SimConsts.Anim.TACKLE: 0.45,
	SimConsts.Anim.SLIDE: 0.7,
	SimConsts.Anim.FALL: 0.7,
	SimConsts.Anim.GET_UP: 0.6,
	SimConsts.Anim.DIVE_LEFT: 0.9,
	SimConsts.Anim.DIVE_RIGHT: 0.9,
	SimConsts.Anim.KEEPER_CATCH: 0.6,
	SimConsts.Anim.KEEPER_SPREAD: 0.7,
	SimConsts.Anim.PUNCH: 0.45,
	# The only one of these that spans two events rather than one. The wind-up
	# starts when the thrower picks the ball up and the release comes half a
	# second later (`SimSetPiece.THROW_WINDUP`), so the arc has to be long enough
	# to hold both and still have a follow-through left over.
	SimConsts.Anim.THROW: 0.9,
	SimConsts.Anim.BLOCK: 0.45,
}
## Where in that arc the ball actually leaves his hands, matching the sim's
## wind-up. Everything before it is holding the ball up; everything after is the
## whip and the follow-through.
const THROW_RELEASE := 0.55


## No root motion: the pose is driven entirely by simulated velocity and by the
## anim state the sim has already published.
##
## The locomotion cycle is the base — six joints move rather than two, because a
## figure this simple only reads as alive if the arms swing against the legs —
## and a named anim then overwrites whatever it needs on top. Everything the sim
## can say (`SimConsts.Anim`) has a pose here: without them a keeper never
## dives, a fouled player never falls over, and a goal is celebrated by twenty-two
## people continuing to jog, which is the opposite of §9.5's "big, readable body
## language is how the player reads the match without reading numbers".
func _pose(node: Node3D, index: int, clock: float) -> void:
	_cache_feet(node)
	var ground := _turf(node.position.x, node.position.z)
	var anim: int = _curr.player_anim[index]
	var t: float = _quantise(_anim_phase(node, anim))
	var touch_kind: int = _curr.player_touch_kind[index]
	var touch_age := (lerpf(float(_prev.tick), float(_curr.tick), _alpha)
		- float(_curr.player_touch_tick[index])) * SimConsts.DT
	# Repeated traps can keep the same anim enum. Time each real touch,
	# including its contact height, rather than waiting for an enum change.
	if (anim == SimConsts.Anim.TRAP and touch_kind == SimTelemetry.Touch.FIRST_TOUCH) \
			or (anim == SimConsts.Anim.HEADER and touch_kind == SimTelemetry.Touch.HEADER) \
			or (anim == SimConsts.Anim.CHEST and touch_kind == SimTelemetry.Touch.CHEST) \
			or (anim == SimConsts.Anim.TACKLE and touch_kind == SimTelemetry.Touch.TACKLE) \
			or (anim == SimConsts.Anim.KEEPER_CATCH and touch_kind == SimTelemetry.Touch.KEEPER_CATCH):
		t = _quantise(maxf(touch_age, 0.0))
		node.set_meta("contact_y", _curr.player_touch_pos[index].y)
	var span: float = ANIM_SECONDS.get(anim, 1.0)
	var u: float = clampf(t / span, 0.0, 1.0)
	var kicking: bool = anim == SimConsts.Anim.KICK_LIGHT or anim == SimConsts.Anim.KICK_HARD \
			or anim == SimConsts.Anim.VOLLEY

	var yaw: float = -_facing(index) + PI * 0.5
	_orient(node, yaw, 0.0, 0.0)
	var kick := _kick_window(index, anim, t, span)
	var locomotion := anim in [SimConsts.Anim.IDLE, SimConsts.Anim.JOG, SimConsts.Anim.RUN,
		SimConsts.Anim.SPRINT, SimConsts.Anim.TURN, SimConsts.Anim.SHUFFLE]
	var shield := _shield_weight(node, clock, locomotion and kick.x <= 0.0,
		_curr.player_shielding[index] == 1, _velocity(index).length())
	_pose_run(node, index, clock, locomotion and kick.x <= 0.0)
	# The kick is timed by the strike tick, not the anim, and blended over the
	# gait: it comes in over the last stride before the plant, while the sim
	# still shows him running, and fades out as he runs on after it.
	_observe_stumble(node, index, clock, anim == SimConsts.Anim.STUMBLE and kick.x <= 0.0)
	var named := false
	var dribbling := false
	if kick.x > 0.0:
		named = true
		var foot: int = _curr.player_foot[index]
		if touch_kind == SimTelemetry.Touch.DRIBBLE and kick.y <= 0.0:
			dribbling = true
			var push := (_curr.player_touch_out[index] - _velocity(index)).length()
			_pose_dribble(node, kick.z, foot, push)
		elif anim == SimConsts.Anim.VOLLEY and kick.y <= 0.0:
			_pose_volley(node, kick.z, foot, kick.x)
		elif _curr.player_sidefoot[index] == 1:
			_pose_pass(node, kick.y, kick.z, foot, kick.x)
		else:
			_pose_kick(node, kick.y, kick.z, kick.w, foot, kick.x, _curr.player_strike_style[index])
	elif not kicking:
		if anim == SimConsts.Anim.TACKLE:
			# Latch reach at contact: moving away during recovery must not deepen it.
			var tick: int = _curr.player_touch_tick[index]
			if int(node.get_meta("tackle_tick", -2)) != tick or touch_age <= SimConsts.DT:
				var point: Vector3 = _curr.player_touch_pos[index]
				var distance := SimConsts.horizontal_length(point - _curr.player_pos[index]) if point.is_finite() else 0.6
				node.set_meta("tackle_lunge", smoothstep(0.35, 0.95, distance))
				node.set_meta("tackle_tick", tick)
		# A dive is along the pitch's z, so its roll in the body frame depends on
		# which way the keeper faces.
		if anim == SimConsts.Anim.FALL or anim == SimConsts.Anim.GET_UP:
			node.set_meta("fall_dir", _fall_dir(node, index))
		# Read once, as he leaves the ground: read every frame, the side flipped
		# when his slide carried him level with the dive point, and he turned
		# over onto his other side in a frame.
		if (anim == SimConsts.Anim.DIVE_LEFT or anim == SimConsts.Anim.DIVE_RIGHT) \
				and node.get_meta("dive_key", -1.0) != node.get_meta("anim_started"):
			node.set_meta("dive_key", node.get_meta("anim_started"))
			var at: Vector3 = _curr.player_dive_at[index]
			node.set_meta("dive_at_y", at.y if at.is_finite() else 1.0)
			node.set_meta("dive_start", clock - t)
			# Toward the dive point across his body: +x is the L side, and a
			# negative roll lays him over toward it.
			var roll := (-1.0 if anim == SimConsts.Anim.DIVE_LEFT else 1.0) * cos(_facing(index))
			if at.is_finite():
				var across := (Basis(Vector3.UP, PI * 0.5 - _facing(index)).inverse() * (at - _curr.player_pos[index])).x
				if absf(across) > 0.05:
					roll = -signf(across)
			node.set_meta("dive_roll", roll)
		if anim == SimConsts.Anim.HEADER:
			# Where the ball was from his feet as he met it, in his own frame:
			# the head goes to it (`head_lean_to`). Latched at the touch, as
			# the tackle's reach is: he lands a stride on from it.
			var met: Vector3 = _curr.player_touch_pos[index]
			var met_tick: int = _curr.player_touch_tick[index]
			if touch_kind != SimTelemetry.Touch.HEADER or not met.is_finite():
				node.remove_meta("nod_reach")
				node.set_meta("nod_tick", -2)
			elif int(node.get_meta("nod_tick", -2)) != met_tick:
				node.set_meta("nod_tick", met_tick)
				node.set_meta("nod_reach", Basis(Vector3.UP, yaw).inverse()
					* Vector3(met.x - node.position.x, met.y, met.z - node.position.z))
			# Which way he sent it, off his facing: the nod turns to it.
			var sent := SimConsts.horizontal(_curr.player_touch_out[index])
			node.set_meta("nod_turn", 0.0 if sent.length() < 0.5
				else clampf(angle_difference(_facing(index), atan2(sent.z, sent.x)), -1.2, 1.2))
		if anim == SimConsts.Anim.PUNCH:
			# The fist on the ball's side of him. L joints sit at -x.
			var at: Vector3 = _curr.player_touch_pos[index]
			if at.is_finite() and _curr.player_touch_kind[index] == SimTelemetry.Touch.KEEPER_PARRY:
				node.set_meta("punch_side", signf((node.global_basis.inverse() * (at - node.global_position)).x))
		if anim != SimConsts.Anim.DIVE_LEFT and anim != SimConsts.Anim.DIVE_RIGHT:
			named = pose_state(node, anim, u, t, yaw, cos(_facing(index)), _curr.player_foot[index])
	if not named and shield > 0.0:
		_pose_shield(node, _shield_side(node, index), shield)
	# The dive, on the sim's clock: in the air while it has him in the air, on
	# his side while he is on the floor, getting up while he gets up, and stood
	# when it lets him go -- so a body drawn lying is a body the sim holds
	# still. A catch is taken lying, with the ball gathered in, and he gets up
	# after; `dive_catch` puts the ball in his hands (`_ball_in_hands`).
	node.set_meta("dive_catch", false)
	var dive_since := clock - float(node.get_meta("dive_start", -100.0))
	var air: int = _curr.player_air[index]
	var down: int = _curr.player_down[index]
	var diving := anim == SimConsts.Anim.DIVE_LEFT or anim == SimConsts.Anim.DIVE_RIGHT
	if dive_since >= 0.0 and (air > 0 or down > 0) and (diving or locomotion
			or anim == SimConsts.Anim.KEEPER_CATCH or anim == SimConsts.Anim.KEEPER_HOLD):
		var roll: float = node.get_meta("dive_roll", 1.0)
		var caught := anim == SimConsts.Anim.KEEPER_CATCH or anim == SimConsts.Anim.KEEPER_HOLD
		var gather := smoothstep(0.0, 0.2, t) if caught else 0.0
		# Ticks left are counted from the newest tick, which is ahead of the
		# frame by the part of a tick not yet drawn.
		var ahead := 1.0 - _alpha
		var rise: int = _curr.player_rise[index]
		if air > 0:
			node.set_meta("dive_landed", -100.0)
			var left := (float(air) + ahead) * SimConsts.DT
			_pose_dive(node, yaw, DIVE_LAND * dive_since / maxf(dive_since + left, 1e-3), roll, gather)
		elif down > rise:
			if float(node.get_meta("dive_landed", -100.0)) < 0.0:
				node.set_meta("dive_landed", clock)
			var lying := clock - float(node.get_meta("dive_landed"))
			var left := (float(down - rise) + ahead) * SimConsts.DT
			_pose_dive(node, yaw, lerpf(DIVE_LAND, 1.0, lying / maxf(lying + left, 1e-3)), roll, gather)
		else:
			_pose_dive_recover(node, yaw, 1.0 - clampf((float(down) + ahead) / float(rise), 0.0, 1.0), roll,
				1.0 if caught else 0.0)
		node.set_meta("dive_catch", caught)
		named = true
	elif dive_since < 0.0 or (air == 0 and down == 0):
		node.set_meta("dive_start", -100.0)
	if not named and locomotion and kick.x <= 0.0 and _curr.in_play and node.get_meta("keeper", false):
		var d := SimConsts.horizontal_length(_curr.ball_pos - _curr.player_pos[index])
		pose_keeper_set(node, (1.0 - smoothstep(KEEPER_SET_NEAR, KEEPER_SET_FAR, d))
			* (1.0 - smoothstep(2.0, 4.5, _velocity(index).length())))
	# A slide finishes seated, then gathers from that same side on release.
	var last_slide: float = node.get_meta("slide_clock", -100.0)
	if clock < last_slide or clock - last_slide > 0.4:
		node.set_meta("slide_clock", -100.0)
		last_slide = -100.0
	if anim == SimConsts.Anim.SLIDE:
		node.set_meta("slide_clock", clock)
		node.set_meta("slide_phase", u)
		node.set_meta("slide_foot", _curr.player_foot[index])
	elif (locomotion or anim == SimConsts.Anim.GET_UP) and clock - last_slide < 0.4 and kick.x <= 0.0:
		_pose_slide(node, yaw, float(node.get_meta("slide_phase", 1.0)),
			int(node.get_meta("slide_foot", SimAttributes.FOOT_RIGHT)), (clock - last_slide) / 0.4)
		named = true
	else:
		node.set_meta("slide_clock", -100.0)
	if locomotion and not named and kick.x <= 0.0:
		_pose_stand(node, index, clock)
	_pose_gesture(node, index, clock, locomotion and not named and kick.x <= 0.0)
	if anim != SimConsts.Anim.STUMBLE and anim != SimConsts.Anim.FALL and _bumped(index, BRACE_SECONDS):
		var age := (lerpf(float(_prev.tick), float(_curr.tick), _alpha) - float(_curr.player_bump_tick[index])) * SimConsts.DT
		var into := node.global_basis.orthonormalized().inverse() * _curr.player_bump_from[index]
		pose_brace(node, sin(clampf(age / BRACE_SECONDS, 0.0, 1.0) * PI), into.x)
	var airborne := _pose_aerial(node, index, clock, locomotion and not named and kick.x <= 0.0,
		anim == SimConsts.Anim.HEADER or anim == SimConsts.Anim.JUMP)
	_pose_look(node, index, clock, kick.x <= 0.0 and ((locomotion and not named) or anim == SimConsts.Anim.HOLD))
	_fade(node, anim * 16 + (8 if named else 0) + (4 if airborne else 0) + (2 if _curr.in_play else 0)
		+ (1 if _curr.player_aerial_tick[index] >= 0 else 0), clock)
	node.position.y += ground
	if anim == SimConsts.Anim.SLIDE or (named and clock - last_slide < 0.4 and (locomotion or anim == SimConsts.Anim.GET_UP)):
		_ground_slide(node)
	if (not named or dribbling) and not airborne:
		_pose_gait_contacts(node, clock, _side(_curr.player_foot[index]) if dribbling else "")
	else:
		# A jump, fall or kick owns its feet. The next ordinary step starts
		# fresh rather than reaching back to a plant from before the action.
		node.set_meta("gait_contacts", {})
	if not named:
		_pose_receive_contacts(node, index)
	_pose_strike_contacts(node, index, clock, kick, anim)
	_pose_touch_contacts(node, index, clock, anim, touch_age, dribbling)
	_pose_hold_contacts(node, index, clock, anim, t)
	if anim == SimConsts.Anim.STUMBLE and kick.x <= 0.0:
		_pose_stumble_contacts(node, u)
	_floor_feet(node)
	_pose_squash(node, index, anim, t, span, touch_kind, touch_age)
	pose_tail(node, clock)
	pose_cuffs(node)

	SimCharacterModel.set_expression(
		node, SimAppearance.face_for_anim(anim, _curr.player_stamina[index])
	)
	_animate_eyes(node, index, clock, touch_kind, touch_age)
	_fade_keep(node, clock, ground)


## The cross-fade between states. Every pose is computed from nothing each
## frame, so when the state changed the body jumped to the new pose's first
## frame unless that pose eased itself in: the anim changing, a named pose
## taking the body or giving it back, the feet leaving the grass, the ball going
## dead and the hands going to the hips, a ball in the air forecast for him and
## then not, the gait restarting its cycle on the foot a cut or a first stride
## wants. On a change, the last frame's pose is kept as an offset from the new
## one and eased out over `FADE_SECONDS`: the new pose plays from its first
## frame with the old one laid over it and fading, and a change during a fade
## fades from wherever the body had got to.
##
## Before the contact solvers, so they still have the legs wherever they hold a
## foot and a planted foot stays planted. It softens a snap whatever caused it,
## which where the sim publishes the snap means it hides it rather than fixing
## it. A jump in the clock or a man put on his spot for a restart starts clean.
## `pose-audit`'s "snap" counts what is left.
const FADE_SECONDS := 0.15
const FADE_JOINTS := ["Spine", "Neck", "ShoulderL", "ShoulderR", "ElbowL", "ElbowR",
	"HipL", "HipR", "KneeL", "KneeR", "AnkleL", "AnkleR"]


func _fade(node: Node3D, state: int, clock: float) -> void:
	var last: Dictionary = node.get_meta("fade_last", {})
	var was: int = node.get_meta("fade_state", state)
	node.set_meta("fade_state", state)
	if last.is_empty() or clock < float(last["clock"]) or clock - float(last["clock"]) > 0.25 \
			or SimConsts.horizontal_length(node.position - (last["at"] as Vector3)) > 1.0:
		node.set_meta("fade", {})
		return
	var fade: Dictionary = node.get_meta("fade", {})
	var spine := _joint(node, "Spine")
	# The gait's own restarts are changes of state too: a cut or a first
	# stride puts the cycle on the foot it wants in one frame, and the arms
	# went with it from one end of their swing to the other.
	var restart: bool = node.get_meta("gait_restart", false)
	node.set_meta("gait_restart", false)
	if state != was or restart:
		fade = {"start": clock, "root": (last["root"] as Quaternion) * node.quaternion.inverse(),
			"y": float(last["y"]) - node.position.y}
		# A header's first frame is its contact (`_pose_header`): his height,
		# his torso and his neck are where they put his head on the ball, and
		# laid over with the frame before, the ball had gone before his head
		# got there. The rise (`_pose_aerial`) brings them most of the way;
		# the arms and legs still ease in.
		var heading := state / 16 == SimConsts.Anim.HEADER
		if heading:
			fade["y"] = 0.0
		for joint in FADE_JOINTS:
			var j := _joint(node, joint)
			if heading and (joint == "Spine" or joint == "Neck"):
				continue
			if j != null and last.has(joint):
				fade[joint] = (last[joint] as Quaternion) * j.quaternion.inverse()
		if spine != null and not heading:
			fade["spine_y"] = float(last["spine_y"]) - spine.position.y
		node.set_meta("fade", fade)
	if fade.is_empty():
		return
	var d := 1.0 - smoothstep(0.0, FADE_SECONDS, clock - float(fade["start"]))
	if d <= 0.0:
		node.set_meta("fade", {})
		return
	node.quaternion = Quaternion.IDENTITY.slerp(fade["root"], d) * node.quaternion
	node.position.y += float(fade["y"]) * d
	for joint in FADE_JOINTS:
		if fade.has(joint):
			var j := _joint(node, joint)
			j.quaternion = Quaternion.IDENTITY.slerp(fade[joint], d) * j.quaternion
	if spine != null and fade.has("spine_y"):
		spine.position.y += float(fade["spine_y"]) * d


## What `_fade` fades from: the pose as it was drawn this frame. Called last,
## with the turf height under him, which the fade works above.
func _fade_keep(node: Node3D, clock: float, ground: float) -> void:
	var last := {"clock": clock, "at": node.position, "root": node.quaternion,
		"y": node.position.y - ground}
	for joint in FADE_JOINTS:
		var j := _joint(node, joint)
		if j != null:
			last[joint] = j.quaternion
	var spine := _joint(node, "Spine")
	last["spine_y"] = spine.position.y if spine != null else 0.0
	node.set_meta("fade_last", last)


## Squash and stretch, on `Spine` for `SQUASH_SECONDS`: down by `SQUASH` and out
## by half as much, as a header lands, a hard kick's plant foot goes in, and a
## tackle meets the ball. The register is a toy's and can take it. `_lean`
## writes only the rotation, so the scale is the only thing here that has to be
## put back every frame.
const SQUASH := 0.05
const SQUASH_SECONDS := 0.1


func _pose_squash(node: Node3D, index: int, anim: int, t: float, span: float,
		touch_kind: int, touch_age: float) -> void:
	var spine := _joint(node, "Spine")
	if spine == null:
		return
	var age := -1.0
	if anim == SimConsts.Anim.HEADER and _header_lift(node) > 0.1:
		age = t - HEADER_LAND * span
	var plant: int = _curr.player_plant[index]
	if plant >= 0 and anim == SimConsts.Anim.KICK_HARD:
		var since := (lerpf(float(_prev.tick), float(_curr.tick), _alpha) - float(plant)) * SimConsts.DT
		if since >= 0.0 and (age < 0.0 or since < age):
			age = since
	if anim == SimConsts.Anim.TACKLE and touch_kind == SimTelemetry.Touch.TACKLE \
			and touch_age >= 0.0 and (age < 0.0 or touch_age < age):
		age = touch_age
	var s := sin(age / SQUASH_SECONDS * PI) if age >= 0.0 and age < SQUASH_SECONDS else 0.0
	spine.scale = Vector3(1.0 + SQUASH * 0.5 * s, 1.0 - SQUASH * s, 1.0 + SQUASH * 0.5 * s)


## The eyes, once the expression has put the beads where they go: a blink now
## and then, and the pupils on what he is attending to.
func _animate_eyes(node: Node3D, index: int, clock: float, touch_kind: int, touch_age: float) -> void:
	# An impact shuts them: a bump, a header, a tackle, going down.
	var impact := INF
	var bumped := (lerpf(float(_prev.tick), float(_curr.tick), _alpha)
		- float(_curr.player_bump_tick[index])) * SimConsts.DT
	if bumped >= 0.0:
		impact = bumped
	if touch_kind == SimTelemetry.Touch.HEADER or touch_kind == SimTelemetry.Touch.TACKLE:
		if touch_age >= 0.0:
			impact = minf(impact, touch_age)
	var anim: int = _curr.player_anim[index]
	if anim == SimConsts.Anim.FALL or anim == SimConsts.Anim.STUMBLE:
		impact = minf(impact, clock - float(node.get_meta("anim_started", clock)))
	var shut := blink(clock, int(node.get_meta("variant", index)))
	if impact < BLINK_SECONDS:
		shut = maxf(shut, sin(impact / BLINK_SECONDS * PI))
	pose_blink(node, shut)
	# The ball, or the way he is looking when he scans: the head gets so far
	# (`pose_look`) and the eyes go the rest.
	var head := _joint(node, "Head")
	if head == null:
		return
	var from := head.global_position
	var target := _prev.ball_pos.lerp(_curr.ball_pos, _alpha)
	var scan := scan_weight((lerpf(float(_prev.tick), float(_curr.tick), _alpha)
		- float(_curr.player_scan_tick[index])) * SimConsts.DT)
	if scan > 0.0:
		var away: float = _curr.player_scan_dir[index]
		target = target.lerp(from + Vector3(cos(away), 0.0, sin(away)) * 10.0, scan)
	pose_gaze(node, target)


## Blinks: how shut his eyes are at `clock`, 0 open to 1 shut. One every
## `BLINK_EVERY` seconds give or take `BLINK_JITTER`, so two to six apart, on a
## schedule of each man's own (`variant`), and each lasts `BLINK_SECONDS`.
const BLINK_SECONDS := 0.1
const BLINK_EVERY := 4.0
const BLINK_JITTER := 1.0


static func blink(clock: float, variant: int) -> float:
	var at := clock + float(variant) * 1.37
	var beat := floori(at / BLINK_EVERY)
	var shut := 0.0
	for k in [beat - 1, beat, beat + 1]:
		var draw := float(hash(Vector2i(variant, k)) & 0xffff) / 65535.0
		var since := at - (float(k) * BLINK_EVERY + (draw * 2.0 - 1.0) * BLINK_JITTER)
		if since >= 0.0 and since < BLINK_SECONDS:
			shut = maxf(shut, sin(since / BLINK_SECONDS * PI))
	return shut


## Squashes each eye bead to a line by `shut`. `SimCharacterBuilder._pose_eyes`
## writes the bead's scale fresh with every expression, so this is laid on
## after it, never accumulated. The pupils are children and close with them.
static func pose_blink(node: Node3D, shut: float) -> void:
	if shut <= 0.0:
		return
	var eyes := _joint(node, "Eyes")
	if eyes == null:
		return
	for child in eyes.get_children():
		var bead := child as Node3D
		if bead != null and bead.visible:
			bead.scale.y *= 1.0 - 0.9 * shut


## The pupils on `target`, a point in the world. Each pupil is a child of its
## bead and sits on the bead's front; it is turned about the bead's middle
## toward the target, as far as `PUPIL_TURN` sideways and `PUPIL_LIFT` up or
## down, so it never leaves the white. Its rest -- in towards the nose,
## `SimCharacterBuilder.PUPIL_IN` -- is kept and turned from, as a whole
## transform: the procedural pupil is placed by its node, the model's sits at
## the bead's middle with the offset in its mesh, and turning the transform
## about that middle moves either.
const PUPIL_TURN := 0.45
const PUPIL_LIFT := 0.3


static func pose_gaze(node: Node3D, target: Vector3) -> void:
	var eyes := _joint(node, "Eyes")
	if eyes == null:
		return
	for child in eyes.get_children():
		var bead := child as Node3D
		if bead == null or not bead.visible:
			continue
		for grand in bead.get_children():
			var pupil := grand as Node3D
			if pupil == null or not String(pupil.name).begins_with("Pupil"):
				continue
			if not pupil.has_meta("gaze_rest"):
				pupil.set_meta("gaze_rest", pupil.transform)
			var to := bead.global_basis.orthonormalized().inverse() \
				* (target - bead.global_position)
			var yaw := clampf(atan2(to.x, maxf(to.z, 0.05)), -PUPIL_TURN, PUPIL_TURN)
			var lift := clampf(atan2(to.y, Vector2(to.x, to.z).length()), -PUPIL_LIFT, PUPIL_LIFT)
			pupil.transform = Transform3D(Basis.from_euler(Vector3(-lift, yaw, 0.0)), Vector3.ZERO) \
				* (pupil.get_meta("gaze_rest") as Transform3D)


## The man who won a contest or made a foul leans into the one he met: the
## shoulder on that side dropped and driven at him, the other arm out. Over
## whatever he was doing, for `BRACE_SECONDS`. `side` is where the other man
## is across his body (+x is the L side, `art/figure/rig.py`).
const BRACE_SECONDS := 0.35


static func pose_brace(node: Node3D, w: float, side: float) -> void:
	if w <= 0.0:
		return
	var s := signf(side) if absf(side) > 0.2 else 1.0
	var near := "L" if s < 0.0 else "R"
	var far := "R" if near == "L" else "L"
	var spine := _joint(node, "Spine")
	if spine != null:
		spine.rotation.z += -s * 0.22 * w
		spine.rotation.x += 0.12 * w
	_blend(node, "Shoulder" + near, 0.15, s * 0.25, w)
	_blend(node, "Elbow" + near, -0.9, 0.0, w)
	_blend(node, "Shoulder" + far, -0.3, -s * 0.7, w)
	node.position.y -= 0.03 * w


## Which way he goes down, in his own frame (x across, y forward): away from
## the man who fouled him when the sim says who (`_bumped`), else on with his
## own momentum, else forward. Latched for the fall and the getting up.
func _fall_dir(node: Node3D, index: int) -> Vector2:
	var anim_start: float = node.get_meta("anim_started", 0.0)
	if int(node.get_meta("fall_latched", -1)) == int(anim_start * 1000.0) or _curr.player_anim[index] == SimConsts.Anim.GET_UP:
		return node.get_meta("fall_dir", Vector2(0.0, 1.0))
	node.set_meta("fall_latched", int(anim_start * 1000.0))
	var push := Vector3.ZERO
	if _bumped(index, 1.0):
		push = -_curr.player_bump_from[index]
	push += SimConsts.horizontal(_prev.player_vel[index]) * 0.15
	if push.length_squared() < 0.01:
		return Vector2(0.0, 1.0)
	var local := Basis(Vector3.UP, PI * 0.5 - _facing(index)).inverse() * push.normalized()
	return Vector2(local.x, local.z).normalized()


## Before a ball in the air reaches him (`SimSnapshot.player_aerial_*`): at
## head height he loads, takes off `TAKEOFF_SECONDS` before it arrives and is
## at the top of his leap as it gets there, which is where `_pose_header` and
## `_pose_jump` pick him up; at chest height he gets the chest out and the arms
## wide, where `_pose_chest` starts. If the ball goes to someone else and no
## act follows, he comes back down under gravity rather than out of the air
## in a frame (`air_y`).
const TAKEOFF_SECONDS := 0.2
const LOAD_SECONDS := 0.2
## How long before the ball arrives his head starts for it.
const HEAD_THROW_SECONDS := 0.1
## Above this far under his head's centre, a ball is a header; below, the chest.
const HEAD_BAND := 0.1


func _pose_aerial(node: Node3D, index: int, clock: float, allowed: bool, airborne_act: bool) -> bool:
	var tick: int = _curr.player_aerial_tick[index]
	var point: Vector3 = _curr.player_aerial_pos[index]
	var now := lerpf(float(_prev.tick), float(_curr.tick), _alpha)
	var r := (float(tick) - now) * SimConsts.DT if tick >= 0 else -1.0
	var air: float = node.get_meta("air_y", 0.0)
	var last: float = node.get_meta("air_clock", clock)
	node.set_meta("air_clock", clock)
	node.set_meta("head_throw", 0.0)
	if clock < last or clock - last > 0.25 or airborne_act:
		air = 0.0
	if allowed and r > 0.0 and r <= SimMatch.AERIAL_LEAD and point.is_finite():
		var head := _head_height(node)
		if point.y > head - HEAD_BAND:
			var reach := Basis(Vector3.UP, node.rotation.y).inverse() \
				* Vector3(point.x - node.position.x, point.y, point.z - node.position.z)
			var lift := leap_to(node, reach)
			var load := smoothstep(TAKEOFF_SECONDS + LOAD_SECONDS, TAKEOFF_SECONDS, r)
			var t := clampf(r / TAKEOFF_SECONDS, 0.0, 1.0)
			# Fast off the grass, slowing into the top: a thrown body.
			var rise := 1.0 - t * t if r < TAKEOFF_SECONDS else 0.0
			air = lift * rise
			pose_takeoff(node, load * (1.0 - rise), rise)
			# The arch is the wind-up: over the last tenth of a second his
			# head is thrown at the ball, and is on it as it arrives.
			var throw := smoothstep(HEAD_THROW_SECONDS, 0.0, r) if head_on_ball else 0.0
			node.set_meta("head_throw", throw)
			if throw > 0.0:
				var lean := head_lean_to(node, reach, lift)
				_blend_lean(node, lean.x, lean.y, 0.0, throw)
			# Off the grass he is out of his stance: the leap is from
			# standing height, where a ready man's bent knees had the top
			# of it a tenth of a metre under the ball.
			node.position.y = (lerpf(node.position.y, 0.0, rise) if head_on_ball else node.position.y) + air
		else:
			var prep := smoothstep(0.35, 0.05, r)
			_blend_lean(node, -0.12, 0.0, 0.0, prep)
			_blend(node, "ShoulderL", -0.35, -0.95, prep)
			_blend(node, "ShoulderR", -0.35, 0.95, prep)
			_blend(node, "ElbowL", -0.45, 0.0, prep)
			_blend(node, "ElbowR", -0.45, 0.0, prep)
			_blend(node, "Neck", -0.3, 0.0, prep)
			air = 0.0
	elif air > 0.0:
		# Nobody's header after all: down again at about gravity.
		air = maxf(air - maxf(clock - last, 0.0) * 2.5, 0.0)
		node.position.y += air
	node.set_meta("air_y", air)
	# Loading or off the ground, his feet are the leap's, not the gait's.
	return air > 0.0 or (allowed and r > 0.0 and r < TAKEOFF_SECONDS + LOAD_SECONDS
		and point.is_finite() and point.y > _head_height(node) - HEAD_BAND)


## The load and the leap before a header, as weights: `load` crouched with the
## arms back, `rise` in the air with the header's shape (`_pose_header` at its
## top), legs tucking, arms wide.
static func pose_takeoff(node: Node3D, load: float, rise: float) -> void:
	for tag in ["L", "R"]:
		var hip := _joint(node, "Hip" + tag)
		var knee := _joint(node, "Knee" + tag)
		if hip != null:
			hip.rotation.x -= 0.45 * load
		if knee != null:
			knee.rotation.x += 0.8 * load
	node.position.y -= 0.1 * load
	_blend(node, "ShoulderL", 0.7, -0.3, load)
	_blend(node, "ShoulderR", 0.7, 0.3, load)
	_blend_lean(node, 0.2, 0.0, 0.0, load)
	_blend(node, "ShoulderL", 0.9, -1.35, rise)
	_blend(node, "ShoulderR", 0.9, 1.35, rise)
	_blend(node, "ElbowL", -0.4, 0.0, rise)
	_blend(node, "ElbowR", -0.4, 0.0, rise)
	_blend(node, "HipL", 0.75, 0.0, rise)
	_blend(node, "HipR", -0.3, 0.0, rise)
	_blend(node, "KneeL", 1.3, 0.0, rise)
	_blend(node, "KneeR", 0.35, 0.0, rise)
	_blend_lean(node, -0.3, 0.0, 0.0, rise)
	_blend(node, "Neck", -0.2, 0.0, rise)


## What his arms say, over whatever his legs are doing. The sim's
## `SimSnapshot.Gesture` -- the run in behind with an arm up for it, the back
## line's arm up for offside, the wall's hands covering, the taker's arm up,
## the keeper pointing his wall into place -- and two reactions read here off
## the snapshot: disbelief from a man whose shot was saved or missed
## (`SHOT_REACT`), and both arms up from the teammates of a man fouled near
## them (`APPEAL_*`). Eased in and out at `GESTURE_EASE`.
const GESTURE_EASE := 4.0
const SHOT_REACT := Vector2(0.6, 3.0)
const APPEAL_RANGE := 18.0
const APPEAL_SECONDS := 1.4
enum React { NONE = 100, DISBELIEF, APPEAL }


func _pose_gesture(node: Node3D, index: int, clock: float, allowed: bool) -> void:
	var kind := _reaction(node, index)
	if kind == React.NONE:
		kind = _curr.player_gesture[index]
	var previous: float = node.get_meta("gesture_clock", -1.0)
	node.set_meta("gesture_clock", clock)
	var w: float = node.get_meta("gesture_w", 0.0)
	var shown: int = node.get_meta("gesture_kind", SimSnapshot.Gesture.NONE)
	var target := 1.0 if allowed and kind != SimSnapshot.Gesture.NONE else 0.0
	if kind != SimSnapshot.Gesture.NONE and kind != shown:
		# A new gesture comes in from nothing rather than morphing from the old.
		if w <= 0.05 or previous < 0.0:
			shown = kind
		target = 0.0
	var dt := clock - previous
	if previous < 0.0 or dt < 0.0 or dt > 0.25:
		w = target
		shown = kind if kind != SimSnapshot.Gesture.NONE else shown
	else:
		w = move_toward(w, target, dt * GESTURE_EASE)
	node.set_meta("gesture_w", w)
	node.set_meta("gesture_kind", shown)
	if w > 0.0:
		pose_gesture(node, shown, clock + float(index) * 0.7, w, int(node.get_meta("variant", 0)))


## Whether the snapshot says he should be reacting: a shot of his saved or
## missed (no goal, and play stopped or the keeper had it), or a teammate
## fouled near him.
func _reaction(node: Node3D, index: int) -> int:
	var now := lerpf(float(_prev.tick), float(_curr.tick), _alpha)
	if _curr.player_touch_kind[index] == SimTelemetry.Touch.SHOT:
		var shot: int = _curr.player_touch_tick[index]
		var score: int = _curr.score[0] + _curr.score[1]
		if int(node.get_meta("shot_tick", -1)) != shot:
			node.set_meta("shot_tick", shot)
			node.set_meta("shot_score", score)
		var age := (now - float(shot)) * SimConsts.DT
		if age > SHOT_REACT.x and age < SHOT_REACT.y and score == int(node.get_meta("shot_score", score)):
			var stopped := not _curr.in_play
			for j in _curr.player_count:
				if _curr.player_team[j] != _curr.player_team[index] and _curr.player_touch_tick[j] > shot \
						and _curr.player_touch_kind[j] in [SimTelemetry.Touch.KEEPER_CATCH, SimTelemetry.Touch.KEEPER_PARRY]:
					stopped = true
			if stopped:
				return React.DISBELIEF
	for j in _curr.player_count:
		if j == index or _curr.player_team[j] != _curr.player_team[index] or _curr.player_anim[j] != SimConsts.Anim.FALL:
			continue
		var age := (now - float(_curr.player_bump_tick[j])) * SimConsts.DT
		if age >= 0.0 and age < APPEAL_SECONDS \
				and _curr.player_pos[j].distance_to(_curr.player_pos[index]) < APPEAL_RANGE:
			return React.APPEAL
	return React.NONE


static func pose_gesture(node: Node3D, kind: int, t: float, w: float, variant: int) -> void:
	match kind:
		SimSnapshot.Gesture.CALL:
			# One arm up and forward: in behind, play it.
			_blend(node, "ShoulderR", -2.7, 0.2, w)
			_blend(node, "ElbowR", -0.15, 0.0, w)
		SimSnapshot.Gesture.TRAP, SimSnapshot.Gesture.TAKER:
			# Straight up: offside, or the signal before the kick.
			_blend(node, "ShoulderR", -3.0, 0.1, w)
			_blend(node, "ElbowR", -0.05, 0.0, w)
		SimSnapshot.Gesture.WALL:
			# Hands low and crossed in front, a little hunched.
			_blend(node, "ShoulderL", -0.5, 0.3, w)
			_blend(node, "ShoulderR", -0.5, -0.3, w)
			_blend(node, "ElbowL", -0.6, 0.0, w)
			_blend(node, "ElbowR", -0.6, 0.0, w)
			var spine := _joint(node, "Spine")
			if spine != null:
				spine.rotation.x += 0.12 * w
		SimSnapshot.Gesture.ORGANISE:
			# An arm out to the side, pushed out again every second or so.
			var push := 0.5 + 0.5 * sin(t * 5.0)
			_blend(node, "ShoulderL", -0.2, -lerpf(1.2, 1.55, push), w)
			_blend(node, "ElbowL", -0.1, 0.0, w)
		React.APPEAL:
			_blend(node, "ShoulderL", -2.9, -0.55, w)
			_blend(node, "ShoulderR", -2.9, 0.55, w)
			_blend(node, "ElbowL", -0.2, 0.0, w)
			_blend(node, "ElbowR", -0.2, 0.0, w)
		React.DISBELIEF:
			if variant % 2 == 0:
				# Arms out, palms up, head back: how was that not in.
				_blend(node, "ShoulderL", -0.4, -0.85, w)
				_blend(node, "ShoulderR", -0.4, 0.85, w)
				_blend(node, "ElbowL", -0.7, 0.0, w)
				_blend(node, "ElbowR", -0.7, 0.0, w)
				var neck := _joint(node, "Neck")
				if neck != null:
					neck.rotation.x -= 0.35 * w
			else:
				for tag in ["L", "R"]:
					var shoulder := _joint(node, "Shoulder" + tag)
					if shoulder != null:
						shoulder.quaternion = shoulder.quaternion.slerp(hands_on_hips(tag), w)
				_blend(node, "ElbowL", -1.7, 0.0, w)
				_blend(node, "ElbowR", -1.7, 0.0, w)
				var neck := _joint(node, "Neck")
				if neck != null:
					neck.rotation.x += 0.4 * w


## A man standing is not a statue. His weight drifts from foot to foot on a
## slow clock of his own; with the ball near and play on he sets, knees soft
## and chest over his feet; at a stoppage some men put their hands on their
## hips. Weighted by how still he is, so none of it survives a step.
const STAND_READY_NEAR := 6.0
const STAND_READY_FAR := 16.0


func _pose_stand(node: Node3D, index: int, clock: float) -> void:
	var still := 1.0 - smoothstep(0.1, 0.6, _velocity(index).length())
	if still <= 0.0:
		return
	var d := SimConsts.horizontal_length(_curr.ball_pos - _curr.player_pos[index])
	var ready := 0.0
	var rest := 0.0
	if _curr.in_play:
		ready = 1.0 - smoothstep(STAND_READY_NEAR, STAND_READY_FAR, d)
	elif index % 3 != 1 and _curr.player_gesture[index] == SimSnapshot.Gesture.NONE:
		rest = 1.0
	pose_stand(node, clock + float(index) * 2.3, still, ready, rest * still)


static func pose_stand(node: Node3D, t: float, still: float, ready: float, rest: float) -> void:
	# The weight goes over one foot and back, a cycle every seven seconds or so.
	var shift := sin(t * 0.9) * still * (1.0 - ready)
	for tag in ["L", "R"]:
		var side := -1.0 if tag == "L" else 1.0
		var hip := _joint(node, "Hip" + tag)
		var knee := _joint(node, "Knee" + tag)
		# The unweighted leg's knee gives; the weighted one stays straight.
		var off := maxf(-shift * side, 0.0)
		if hip != null:
			hip.rotation.x -= (0.12 * off + 0.3 * ready) * still
		if knee != null:
			knee.rotation.x += (0.2 * off + 0.45 * ready) * still
	node.position.y -= (0.012 * absf(shift) + 0.06 * ready) * still
	var spine := _joint(node, "Spine")
	if spine != null:
		spine.rotation.z += shift * 0.035
		spine.rotation.x += 0.18 * ready * still
	var neck := _joint(node, "Neck")
	if neck != null:
		neck.rotation.x -= 0.1 * ready * still
	_blend(node, "ShoulderL", -0.15, -0.3, ready * still)
	_blend(node, "ShoulderR", -0.15, 0.3, ready * still)
	_blend(node, "ElbowL", -0.6, 0.0, ready * still)
	_blend(node, "ElbowR", -0.6, 0.0, ready * still)
	if rest > 0.0:
		for tag in ["L", "R"]:
			var shoulder := _joint(node, "Shoulder" + tag)
			if shoulder != null:
				shoulder.quaternion = shoulder.quaternion.slerp(hands_on_hips(tag), rest)
			var elbow := _joint(node, "Elbow" + tag)
			if elbow != null:
				elbow.quaternion = elbow.quaternion.slerp(Quaternion(Vector3.RIGHT, -1.7), rest)


## Hands on hips, as a shoulder rotation. It needs the upper arm turned on its
## own length first, which no Euler order `_rotate` writes: twisted a quarter
## turn so the elbow's bend folds the forearm in toward the waist rather than
## forward, then drawn a little back, then out from the side. The L joints sit
## at -x (`art/figure/rig.py`).
static func hands_on_hips(tag: String) -> Quaternion:
	var out := -1.0 if tag == "L" else 1.0
	return Quaternion(Vector3.BACK, 0.75 * out) * Quaternion(Vector3.RIGHT, 0.35) \
		* Quaternion(Vector3.UP, -PI * 0.5 * out)


## Where his head is: on the ball, and over his shoulder when he scans.
##
## Attention is the view's: the sim has no gaze but the scan, and every man in
## it is reading the ball. Twenty-two heads that face their hips read as
## twenty-two men watching nothing; turned to the ball, they read as one match.
## The head gets there at `LOOK_RATE`, not in a frame, and lets go of a ball
## behind him (`LOOK_BEHIND`) rather than swinging across his back. Off while
## an act owns the body, and eased in and out (`LOOK_EASE`).
const LOOK_RATE := 5.0
const LOOK_EASE := 4.0
const LOOK_BEHIND := 2.3
## The most the head turns on the ball: neck and chest together. A scan turns
## further, because a scan is the man choosing to look behind him.
const LOOK_TURN_MAX := 1.25


func _pose_look(node: Node3D, index: int, clock: float, allowed: bool) -> void:
	var previous: float = node.get_meta("look_clock", -1.0)
	node.set_meta("look_clock", clock)
	var ball := _prev.ball_pos.lerp(_curr.ball_pos, _alpha)
	var to := ball - node.global_position
	var facing := PI * 0.5 - node.rotation.y
	var turn := angle_difference(facing, atan2(to.z, to.x))
	var behind := 1.0 - smoothstep(LOOK_BEHIND, LOOK_BEHIND + 0.4, absf(turn))
	var target_weight := behind if allowed else 0.0
	var target_turn := clampf(turn, -LOOK_TURN_MAX, LOOK_TURN_MAX)
	# Down at a ball at his feet, up at one in the air; the eyes do the rest.
	var target_pitch := clampf(atan2(_head_height(node) - ball.y,
		maxf(SimConsts.horizontal_length(to), 0.1)) * 0.7, -0.35, 0.45)
	var weight: float = node.get_meta("look_weight", 0.0)
	var head_turn: float = node.get_meta("look_turn", 0.0)
	var pitch: float = node.get_meta("look_pitch", 0.0)
	var dt := clock - previous
	if previous < 0.0 or dt < 0.0 or dt > 0.25:
		weight = target_weight
		head_turn = target_turn
		pitch = target_pitch
	else:
		weight = move_toward(weight, target_weight, dt * LOOK_EASE)
		head_turn = move_toward(head_turn, target_turn, dt * LOOK_RATE)
		pitch = move_toward(pitch, target_pitch, dt * LOOK_RATE * 0.5)
	node.set_meta("look_weight", weight)
	node.set_meta("look_turn", head_turn)
	node.set_meta("look_pitch", pitch)
	var scan_age := _quantise((lerpf(float(_prev.tick), float(_curr.tick), _alpha)
		- float(_curr.player_scan_tick[index])) * SimConsts.DT)
	if not allowed:
		scan_age = -1.0
	# **A look over the shoulder keeps the shoulder it started over.** A scan is
	# 137 degrees off the hips, so a man turning while he looks takes it past
	# straight behind, where the angle changes sign: his chest and his head
	# swung from one shoulder to the other in a frame, which was the largest
	# jump left in a jog.
	var scan_turn := angle_difference(_facing(index), _curr.player_scan_dir[index])
	var scan_tick: int = _curr.player_scan_tick[index]
	if int(node.get_meta("scan_latched", -1)) != scan_tick:
		node.set_meta("scan_latched", scan_tick)
		node.set_meta("scan_side", 1.0 if scan_turn >= 0.0 else -1.0)
	var side: float = node.get_meta("scan_side", 1.0)
	if signf(scan_turn) != side and absf(scan_turn) > PI * 0.5:
		scan_turn += side * TAU
	# Thrown at a ball in the air (`_pose_aerial`), the head goes to it, not
	# up at it: looking up tips this head back off its chin, a seventh of a
	# metre away from the ball it is about to meet.
	pitch *= 1.0 - float(node.get_meta("head_throw", 0.0))
	pose_look(node, head_turn, pitch, weight, scan_age, scan_turn)


## `turn` and `pitch` are where attention puts the head, `attend` how much of
## it applies; a scan `scan_age` seconds old takes the head from it toward
## `scan_turn` and gives it back. Turns are world angles off his facing.
static func pose_look(node: Node3D, turn: float, pitch: float, attend: float,
		scan_age: float, scan_turn: float) -> void:
	var w := scan_weight(scan_age)
	var total := lerpf(turn * attend, scan_turn, w)
	var nod := pitch * attend * (1.0 - w)
	# World angles run the other way round from the figure's yaw.
	var local := -total
	var chest := signf(local) * minf(absf(local) * SCAN_CHEST_SHARE, SCAN_CHEST_MAX)
	var neck_yaw := signf(local) * minf(absf(local) - absf(chest), SCAN_NECK_MAX)
	var spine := _joint(node, "Spine")
	if spine != null:
		spine.rotation.y += chest
	var neck := _joint(node, "Neck")
	if neck != null:
		neck.rotation.y += neck_yaw
		neck.rotation.x += nod


## The scan (`SimPerception._consider_scan`): his look over the shoulder, drawn
## when and where the sim took it, over whatever gait or hold he is in.
##
## The sim looks `SCAN_TURN` off the hips, 137 degrees, and no neck turns that
## far. A player checking behind him turns his head about seventy degrees and
## his chest some of the rest, and his eyes do the remainder, so the chest
## takes a share up to `SCAN_CHEST_MAX` and the neck the rest up to
## `SCAN_NECK_MAX`. The chest carries the arms with it, which is most of what
## reads from the touchline: a head is a few pixels, a turned pair of shoulders
## is not.
##
## The look is one tick in the sim. The head gets there over
## `SCAN_TURN_SECONDS`, stays `SCAN_HOLD_SECONDS` and comes back over
## `SCAN_BACK_SECONDS`, pointing at the world direction he looked in, so a man
## turning while he looks keeps his eyes where they were.
##
## It turns the neck's yaw. The holds that used to fake a scan swung its roll,
## which tips the head from ear to shoulder and reads as a wobble.
##
## `age` is seconds since the look, negative before it; `turn` is the look's
## direction less his facing, as a world angle.
const SCAN_TURN_SECONDS := 0.12
const SCAN_HOLD_SECONDS := 0.2
const SCAN_BACK_SECONDS := 0.25
const SCAN_NECK_MAX := 1.3
const SCAN_CHEST_MAX := 0.5
const SCAN_CHEST_SHARE := 0.3


static func pose_scan(node: Node3D, age: float, turn: float) -> void:
	pose_look(node, 0.0, 0.0, 0.0, age, turn)


## The part of a cut that hangs on a node of its own -- a ponytail, the fall of
## a long cut (`art/toy/hair.py`, `TailNN`) -- trails the head instead of being
## bolted to it. Its end is a weight on a damped spring back to where the head
## holds it, in world space: it lags a turn of the head or the body, swings on
## when a man stops, and bounces on the gait's bob because it hangs a little
## back from the point it is tied at. Under-damped on purpose, so it has weight.
##
## The swing is clamped, and softly, so it eases into its limit rather than
## stopping dead there: the part is a rigid moulding whose top is hidden inside
## the hair, and swung far enough it would come out of it. The spring itself is
## let run to twice the limit before it is held, so a hard turn still has its
## follow-through.
##
## Called last, once the head is where it is going to be this frame. `clock` is
## the view's animation clock; a jump in it (a rewind, a stall) puts the end
## back where the head holds it rather than flinging it.
const TAIL_STIFFNESS := 70.0
const TAIL_DAMPING := 9.0
const TAIL_SWING_MAX := 0.45
const TAIL_STEP := 1.0 / 120.0


static func pose_tail(node: Node3D, clock: float) -> void:
	var tail := _tail(node)
	if tail == null:
		return
	var head := tail.get_parent() as Node3D
	tail.quaternion = Quaternion.IDENTITY
	var rest: Vector3 = tail.get_meta("tail_rest")
	var basis := head.global_basis
	var target := tail.global_position + basis * rest
	var last: float = node.get_meta("tail_clock", -1.0)
	var dt := clock - last
	node.set_meta("tail_clock", clock)
	if last < 0.0 or dt <= 0.0 or dt > 0.25:
		node.set_meta("tail_end", target)
		node.set_meta("tail_vel", Vector3.ZERO)
		node.set_meta("tail_target", target)
		return
	var end: Vector3 = node.get_meta("tail_end")
	var vel: Vector3 = node.get_meta("tail_vel")
	var was: Vector3 = node.get_meta("tail_target")
	node.set_meta("tail_target", target)
	# Damped against the target's own motion, so a man running steadily does
	# not trail his hair behind him and one who stops does swing it on.
	var carried := (target - was) / dt
	var steps := ceili(dt / TAIL_STEP)
	var h := dt / float(steps)
	for k in steps:
		var aim := was.lerp(target, float(k + 1) / float(steps))
		vel += (TAIL_STIFFNESS * (aim - end) - TAIL_DAMPING * (vel - carried)) * h
		end += vel * h
	var local := basis.inverse() * (end - tail.global_position)
	if local.length_squared() < 1e-8:
		return
	var swing := Quaternion(rest.normalized(), local.normalized())
	var angle := swing.get_angle()
	if angle < 1e-5:
		tail.quaternion = Quaternion.IDENTITY
	else:
		if angle > 2.0 * TAIL_SWING_MAX:
			end = tail.global_position + basis * (Quaternion(swing.get_axis().normalized(), 2.0 * TAIL_SWING_MAX) * rest)
			vel = carried
		tail.quaternion = Quaternion(swing.get_axis().normalized(), TAIL_SWING_MAX * tanh(angle / TAIL_SWING_MAX))
	node.set_meta("tail_end", end)
	node.set_meta("tail_vel", vel)


## The visible `TailNN`, found once, with where its weight hangs from its pivot
## at rest, in the head's frame: the file's `hang` node under it, or the middle
## of its mesh for a file that has none.
static func _tail(node: Node3D) -> Node3D:
	if not node.has_meta("tail_found"):
		node.set_meta("tail_found", true)
		for child in node.find_children("Tail*", "MeshInstance3D", true, false):
			var tail := child as MeshInstance3D
			if tail.visible:
				var rest := tail.get_aabb().get_center()
				for mark in tail.get_children():
					if mark is Node3D and String(mark.name).begins_with("hang"):
						rest = (mark as Node3D).position
				tail.set_meta("tail_rest", rest)
				node.set_meta("tail", tail)
				break
	return node.get_meta("tail") if node.has_meta("tail") else null


## The cuffs (`CuffL`, `CuffR`, `art/toy/figure.py`): a ring of the shorts at
## each hip, on a node of its own off the figure's root, turned half way between
## the seat and the leg. The seat is on `Spine` and the leg on the hip, and in a
## hard kick or a full sprint the two swing apart and skin shows between them;
## the cuff is the cloth between, the usual answer for a figure made of rigid
## parts. It goes half way in place as well as in angle, between the hip pivot
## and where the spine has carried that point of the seat.
##
## Called last, once the contact solvers have had the hips. A figure without
## cuffs -- the procedural one -- is left alone.
static func pose_cuffs(node: Node3D) -> void:
	var spine := _joint(node, "Spine")
	if spine == null:
		return
	for tag in ["L", "R"]:
		var cuff := _joint(node, "Cuff" + tag)
		var hip := _joint(node, "Hip" + tag)
		if cuff == null or hip == null:
			continue
		if not cuff.has_meta("cuff_rest"):
			cuff.set_meta("cuff_rest", cuff.position)
		var rest: Vector3 = cuff.get_meta("cuff_rest")
		var carried := spine.transform * (rest - Vector3(0.0, _spine_base(node), 0.0))
		cuff.position = rest.lerp(carried, 0.5)
		cuff.quaternion = spine.quaternion.slerp(hip.quaternion, 0.5)


## How far into the look he is: 0 facing his front, 1 turned.
static func scan_weight(age: float) -> float:
	if age < 0.0:
		return 0.0
	var back := SCAN_TURN_SECONDS + SCAN_HOLD_SECONDS
	return smoothstep(0.0, SCAN_TURN_SECONDS, age) * (1.0 - smoothstep(back, back + SCAN_BACK_SECONDS, age))


## Cache the rig's own ankle height and boot tip before the first pose. Both
## the imported toy and the procedural figure use the same named leg chain.
static func _cache_feet(node: Node3D) -> void:
	if node.has_meta("feet_rest"):
		return
	var feet := {}
	for tag in ["L", "R"]:
		var ankle := _joint(node, "Ankle" + tag)
		if ankle == null:
			continue
		var tip := Vector3(0.0, 0.0, 0.1)
		var low := Vector3.INF
		var high := -Vector3.INF
		for child in ankle.find_children("*", "MeshInstance3D", true, false):
			var mesh := child as MeshInstance3D
			var box := mesh.get_aabb()
			for corner in 8:
				var point := ankle.to_local(mesh.to_global(box.get_endpoint(corner)))
				low = low.min(point)
				high = high.max(point)
				if point.z > tip.z:
					tip.z = point.z
		var inside := Vector3(0.045 if tag == "L" else -0.045, 0.0, 0.04)
		if low.is_finite():
			inside = (low + high) * 0.5
			inside.x = high.x if tag == "L" else low.x
		var sole_tip := Vector3(0.0, -node.to_local(ankle.global_position).y, tip.z)
		if low.is_finite():
			sole_tip = Vector3((low.x + high.x) * 0.5, low.y, high.z)
		feet[tag] = {"ankle": node.to_local(ankle.global_position), "tip": tip,
			"inside": inside, "sole_tip": sole_tip,
			"sole": Vector3(sole_tip.x, sole_tip.y, (low.z + high.z) * 0.5 if low.is_finite() else 0.04),
			"underside": _underside(ankle)}
	node.set_meta("feet_rest", feet)


## The boot's real underside, in the ankle's frame: every distinct vertex within
## 5 cm of its lowest, thinned to about two dozen. The cached `sole` point is a
## bounding-box corner and sits centimetres off the drawn boot once it rotates;
## these are what the grass actually meets.
static func _underside(ankle: Node3D) -> PackedVector3Array:
	var to_ankle := ankle.global_transform.affine_inverse()
	var unique := {}
	for m in ankle.find_children("*", "MeshInstance3D", true, false):
		var mesh := m as MeshInstance3D
		if mesh.mesh == null:
			continue
		var into := to_ankle * mesh.global_transform
		for v in mesh.mesh.get_faces():
			unique[(into * v).snappedf(0.005)] = true
	var low := INF
	for v in unique:
		low = minf(low, (v as Vector3).y)
	var under: Array = unique.keys().filter(func(v: Vector3) -> bool: return v.y <= low + 0.05)
	var out := PackedVector3Array()
	for i in under.size():
		if i % maxi(1, under.size() / 24) == 0:
			out.append(under[i])
	return out


## Last thing each frame: any boot below the turf is lifted onto it, keeping
## its angle. The gait's swing leg is forward kinematics under a body that dips
## and bobs, so without this the swinging boot passed through the grass.
func _floor_feet(node: Node3D) -> void:
	var feet: Dictionary = node.get_meta("feet_rest", {})
	for tag in ["L", "R"]:
		if not feet.has(tag):
			continue
		var ankle := _joint(node, "Ankle" + tag)
		if ankle == null:
			continue
		var xf := ankle.global_transform
		var under: float = INF
		for p in (feet[tag]["underside"] as PackedVector3Array):
			var at := xf * p
			under = minf(under, at.y - _turf(at.x, at.z))
		if under < -0.005:
			_solve_leg(node, tag, ankle.global_position + Vector3.UP * -under, ankle.global_basis, 1.0)


## Ground contact is solved after the gait and kick have been blended. It
## changes joint rotations only; neither foot can pull the simulated body.
func _pose_strike_contacts(node: Node3D, index: int, clock: float, kick: Vector4, anim: int) -> void:
	var old_clock: float = node.get_meta("contact_clock", clock)
	node.set_meta("contact_clock", clock)
	var plant: int = _curr.player_plant[index]
	var strike: int = _curr.player_strike[index]
	var now := lerpf(float(_prev.tick), float(_curr.tick), _alpha)
	var since_plant := (now - float(plant)) * SimConsts.DT
	var since_strike := (now - float(strike)) * SimConsts.DT
	var feet: Dictionary = node.get_meta("feet_rest", {})
	var support := _side(SimAttributes.other_foot(_curr.player_foot[index]))
	var kicking := _side(_curr.player_foot[index])
	if clock < old_clock or clock - old_clock > 0.25 or kick.x <= 0.0 \
			or plant < 0 or since_plant < 0.0 or anim == SimConsts.Anim.VOLLEY:
		node.set_meta("contact_plant", -1)
		return
	if not feet.has(support) or not feet.has(kicking):
		return
	if int(node.get_meta("contact_plant", -1)) != plant \
			or String(node.get_meta("contact_support", "")) != support:
		var rest: Vector3 = feet[support]["ankle"]
		var anchor := node.to_global(rest)
		# Land ahead of the moving hips so they can pass over the foot.
		var step := _velocity(index) * clampf(-since_strike * 0.5, 0.0, 0.08)
		anchor += step.limit_length(0.15)
		anchor.y = _turf(anchor.x, anchor.z) + (node.global_basis * rest).y
		node.set_meta("contact_anchor", anchor)
		node.set_meta("contact_basis", node.global_basis)
		node.set_meta("contact_plant", plant)
		node.set_meta("contact_support", support)
	var weight := smoothstep(0.0, 0.05, since_plant) \
		* (1.0 - smoothstep(0.04, 0.16, since_strike)) * kick.x
	# Sink into the support knee, then rise into the recovery step.
	node.position.y -= 0.035 * weight
	var contact: Vector3 = _curr.player_contact[index]
	var line: Vector3 = _curr.player_strike_line[index]
	if not contact.is_finite() or line.length_squared() < 0.01:
		_solve_leg(node, support, node.get_meta("contact_anchor"),
			node.get_meta("contact_basis"), weight)
		return
	# Reach for a ball the leg cannot get to standing, before either leg is
	# solved, so the support foot is placed under the lunging body.
	var reach_meet := (1.0 - smoothstep(0.0, 0.12, absf(since_strike))) * kick.x
	var reach_at := contact + Vector3(0.0, _turf(contact.x, contact.z), 0.0) \
		- line * BALL_DRAW_RADIUS - node.global_basis * Vector3(feet[kicking]["tip"])
	_lunge_toward(node, kicking, reach_at, reach_meet)
	_solve_leg(node, support, node.get_meta("contact_anchor"),
		node.get_meta("contact_basis"), weight)
	# Meet the back of the drawn ball with the boot tip at the strike. A
	# short window preserves the authored backswing and follow-through.
	var meet := (1.0 - smoothstep(0.0, 0.07, absf(since_strike))) * kick.x
	contact.y += _turf(contact.x, contact.z)
	contact.y = maxf(contact.y, _turf(contact.x, contact.z) + BALL_DRAW_RADIUS)
	var tip: Vector3 = feet[kicking]["tip"]
	var foot_basis := node.global_basis
	var knee_direction := Vector3.ZERO
	if _curr.player_sidefoot[index] == 1:
		var m := _out(_curr.player_foot[index])
		# Turn the toe out so the boot's inside faces along the pass. Meet
		# the ball with the broad side of the shoe, not its old toe target.
		var yaw := -atan2(line.z, line.x) + PI * 0.5 + m * PI * 0.5
		foot_basis = Basis(Vector3.UP, yaw).scaled_local(node.global_basis.get_scale())
		tip = feet[kicking]["inside"]
		knee_direction = foot_basis.z
	var target := contact - line * SimConsts.BALL_RADIUS * BALL_VISUAL_SCALE \
		- foot_basis * tip
	_solve_leg(node, kicking, target, foot_basis, meet, knee_direction)


## Lunges the figure toward a contact its leg cannot reach standing: sinks,
## then tilts about the feet toward the ball, both capped and both scaled by
## `weight`. The sim's reach (`SimConsts.CONTROL_RANGE`, 0.9 m) was fitted to a
## leg of 0.46 of height; the drawn toy's is 0.26, so standing it reaches about
## 0.6 m, and a ball struck at the sim's reach was kicked by a boot half a metre
## short of it. Rotation and height only: where he stands is the sim's.
func _lunge_toward(node: Node3D, tag: String, ankle_target: Vector3, weight: float) -> void:
	if weight <= 0.0:
		return
	var hip := _joint(node, "Hip" + tag)
	var knee := _joint(node, "Knee" + tag)
	var ankle := _joint(node, "Ankle" + tag)
	if hip == null or knee == null or ankle == null:
		return
	var reach := (hip.global_position.distance_to(knee.global_position)
		+ knee.global_position.distance_to(ankle.global_position)) * 0.97
	var across := SimConsts.horizontal_length(hip.global_position - ankle_target)
	var height := hip.global_position.y - ankle_target.y
	if hip.global_position.distance_to(ankle_target) <= reach:
		return
	var sink := LUNGE_SINK
	if across < reach:
		sink = minf(height - sqrt(reach * reach - across * across), LUNGE_SINK)
	node.position.y -= maxf(sink, 0.0) * weight
	var short := hip.global_position.distance_to(ankle_target) - reach
	var direction := SimConsts.horizontal(ankle_target - node.global_position)
	if short <= 0.0 or direction.length_squared() < 1e-6:
		return
	var tall := maxf(hip.global_position.y - node.global_position.y, 0.2)
	var tilt := minf(asin(minf(short / tall, 1.0)), LUNGE_TILT) * weight
	node.global_rotate(Vector3.UP.cross(direction.normalized()).normalized(), tilt)


const LUNGE_SINK := 0.12
const LUNGE_TILT := 0.45


## Two rigid leg segments, with the knee bending toward the figure's front.
## Clamp reach before solving so a distant ball cannot stretch the model.
static func _solve_leg(node: Node3D, tag: String, target: Vector3, foot_basis: Basis, weight: float,
		knee_direction := Vector3.ZERO) -> void:
	if weight <= 0.0:
		return
	var hip := _joint(node, "Hip" + tag)
	var knee := _joint(node, "Knee" + tag)
	var ankle := _joint(node, "Ankle" + tag)
	if hip == null or knee == null or ankle == null:
		return
	var origin := hip.global_position
	var upper := origin.distance_to(knee.global_position)
	var lower := knee.global_position.distance_to(ankle.global_position)
	if minf(upper, lower) < 0.001:
		return
	var end := ankle.global_position.lerp(target, weight)
	var axis := end - origin
	var distance := clampf(axis.length(), absf(upper - lower) + 0.001, (upper + lower) * 0.995)
	if axis.length_squared() < 1e-8:
		return
	axis = axis.normalized()
	end = origin + axis * distance
	var bend := node.global_basis.z.normalized() if knee_direction == Vector3.ZERO else knee_direction.normalized()
	bend -= axis * bend.dot(axis)
	if bend.length_squared() < 1e-6:
		bend = node.global_basis.x.cross(axis)
	bend = bend.normalized()
	var along := (upper * upper + distance * distance - lower * lower) / (2.0 * distance)
	var knee_at := origin + axis * along + bend * sqrt(maxf(upper * upper - along * along, 0.0))
	var turn := Quaternion((knee.global_position - origin).normalized(), (knee_at - origin).normalized())
	_set_joint_world_rotation(hip, turn * hip.global_basis.orthonormalized().get_rotation_quaternion())
	turn = Quaternion((ankle.global_position - knee.global_position).normalized(),
		(end - knee.global_position).normalized())
	_set_joint_world_rotation(knee, turn * knee.global_basis.orthonormalized().get_rotation_quaternion())
	var rotation := ankle.global_basis.orthonormalized().get_rotation_quaternion()
	var goal := foot_basis.orthonormalized().get_rotation_quaternion()
	_set_joint_world_rotation(ankle, rotation.slerp(goal, weight))


## Contact changes rotation, never the model's proportions. Repeated global
## basis writes introduced tiny scale errors through the parent transforms;
## reading that scale back on the next frame eventually stretched the boots.
static func _set_joint_world_rotation(joint: Node3D, rotation: Quaternion) -> void:
	if not joint.has_meta("contact_rest_scale"):
		joint.set_meta("contact_rest_scale", joint.scale)
	var parent := joint.get_parent() as Node3D
	var parent_rotation := parent.global_basis.orthonormalized().get_rotation_quaternion()
	var local := (parent_rotation.inverse() * rotation).normalized()
	var rest_scale: Vector3 = joint.get_meta("contact_rest_scale")
	joint.basis = Basis(local).scaled_local(rest_scale)


## The body sinks over a planted foot that has trailed out of reach, rather than
## the foot being let go. The leg is nearly straight at rest and the gait's bob
## lifts the hips highest just as the stance foot trails furthest, so without
## this the reach ran out mid-stance on most strides and the foot was released
## early -- a slide, or a pop of up to half a metre. Vertical only, and capped:
## the simulation owns where he is, the view only how he bends.
func _sink_to_reach(node: Node3D, contacts: Dictionary, dt: float) -> void:
	var drop := 0.0
	for tag in contacts:
		var contact: Dictionary = contacts[tag]
		var weight: float = contact.get("weight", 0.0)
		if weight <= 0.0 or contact.has("settle_clock"):
			continue
		var hip := _joint(node, "Hip" + tag)
		var knee := _joint(node, "Knee" + tag)
		var ankle := _joint(node, "Ankle" + tag)
		if hip == null or knee == null or ankle == null:
			continue
		var reach := (hip.global_position.distance_to(knee.global_position)
			+ knee.global_position.distance_to(ankle.global_position)) * CONTACT_REACH
		var anchor: Vector3 = contact["anchor"]
		var across := SimConsts.horizontal_length(hip.global_position - anchor)
		if across >= reach:
			continue
		var height := hip.global_position.y - anchor.y
		drop = maxf(drop, (height - sqrt(reach * reach - across * across)) * weight)
	# Eased into the most it may sink rather than stopped dead at it: met as
	# a wall, the leg still wanting more threw the body back up the moment
	# the cap held it.
	drop = CONTACT_SINK * tanh(maxf(drop, 0.0) / CONTACT_SINK)
	# Then followed on a spring, down and back up. Taken in a frame, the sink
	# threw the body up its full depth between two frames at every toe-off:
	# the jolt seen in slow motion as each foot pushed off. Down is the
	# quicker, as a leg that cannot reach its spot pulls the foot off it.
	var sunk: float = node.get_meta("sink", 0.0)
	var rate: float = node.get_meta("sink_rate", 0.0)
	# A gap of more than a few frames is a man coming back to his feet from
	# a kick or a jump, or the picture jumping: what the sink was then is
	# nothing to ease out of.
	if dt <= 0.0 or dt > 0.05:
		sunk = drop
		rate = 0.0
	else:
		# Critically damped, so it settles without overshooting; stepped
		# exactly, so a frame covering several ticks does not throw it.
		var w := SINK_DROP_RATE if drop > sunk else SINK_RISE_RATE
		var off := sunk - drop
		var fade := exp(-w * dt)
		var carry := rate + w * off
		off = (off + carry * dt) * fade
		rate = (rate - w * carry * dt) * fade
		sunk = maxf(drop + off, 0.0)
	node.set_meta("sink", sunk)
	node.set_meta("sink_rate", rate)
	node.position.y -= sunk


## How much of the leg's length a planted stance may use, and how far the body
## may sink to keep it there.
const CONTACT_REACH := 0.92
const CONTACT_SINK := 0.09
## How fast the body follows that sink, as a spring's rate in 1/s: back up
## at 40, the full sink made up in about a tenth of a second; down at 60, in
## about a fifteenth. Slower up, and the body still low as the foot swings
## through drags the toe along the grass (`pose-audit`'s foot slides).
const SINK_RISE_RATE := 40.0
const SINK_DROP_RATE := 60.0


## Seconds a planted foot takes to hand back from its anchor to the gait.
const CONTACT_RELEASE := 0.1


## Keep a supporting foot in world space from touchdown to toe-off. Swing
## feet still follow the gait. Each foot samples its own patch of the turf.
func _pose_gait_contacts(node: Node3D, clock: float, skip := "") -> void:
	var feet: Dictionary = node.get_meta("feet_rest", {})
	var contacts: Dictionary = node.get_meta("gait_contacts", {})
	var previous: float = node.get_meta("gait_contact_clock", clock)
	# A restart puts him on his spot in one tick; his planted feet go with him.
	var root: Vector3 = node.get_meta("gait_contact_root", node.global_position)
	if clock < previous or clock - previous > 0.25 \
			or SimConsts.horizontal_length(node.global_position - root) > 1.0:
		contacts.clear()
	node.set_meta("gait_contact_clock", clock)
	node.set_meta("gait_contact_root", node.global_position)
	var phase: float = node.get_meta("gait_phase", 0.0)
	var speed: float = node.get_meta("gait_speed", 0.0)
	_sink_to_reach(node, contacts, clock - previous)
	for tag in ["L", "R"]:
		if tag == skip:
			contacts.erase(tag)
			continue
		if not feet.has(tag):
			continue
		var ankle := _joint(node, "Ankle" + tag)
		if ankle == null:
			continue
		# Sprint support is shorter, leaving flight between footfalls. A
		# half-cycle plant at full speed would outlast the leg's reach.
		# Half a cycle on each foot is a walk: one foot always down. A jog has
		# flight between footfalls, so the stance shortens from walking pace,
		# and shortens again toward a sprint.
		var half_stance := lerpf(lerpf(PI * 0.5, GAIT_JOG_HALF_STANCE, smoothstep(1.3, 2.6, speed)),
			0.85, smoothstep(2.6, 6.5, speed))
		var angle := wrapf(phase + (PI if tag == "R" else 0.0), -PI, PI)
		var stance := (angle + half_stance) / (2.0 * half_stance)
		var standing := speed < 0.08
		var rest: Vector3 = feet[tag]["ankle"]
		var contact: Dictionary = contacts.get(tag, {})
		var outside: bool = not standing and (stance < 0.0 or stance >= 1.0)
		if outside and float(contact.get("weight", 0.0)) <= 0.0:
			contacts.erase(tag)
			continue
		# A stepped frame can skip the swing. A new touchdown is the leg having
		# come round through mid-swing since the last frame, which is the phase
		# passing angle pi -- not the stance share falling, which it also does
		# when a change of pace moves the edges of the stance window, and which
		# re-planted a standing foot a third of a metre away in one frame.
		if not contact.is_empty() and not standing and contact.has("angle"):
			var advanced := fposmod(angle - float(contact["angle"]), TAU)
			if float(contact["angle"]) + advanced > PI:
				contact.clear()
		if contact.is_empty():
			if outside:
				continue
			var anchor := ankle.global_position
			anchor.y = _turf(anchor.x, anchor.z) + (node.global_basis * rest).y
			contact = {"anchor": anchor, "basis": node.global_basis,
				"phase": stance, "clock": clock}
		contact["phase"] = stance
		contact["angle"] = angle
		contacts[tag] = contact
		var anchor: Vector3 = contact["anchor"]
		var basis: Basis = contact["basis"]
		# Once stopped, gather the feet under the hips one at a time. Keep
		# the destination fixed for the step instead of chasing a moving root.
		if standing:
			var stance_rest := rest
			stance_rest.x += (-1.0 if tag == "L" else 1.0) * _leg_length(node) * 0.18 * float(node.get_meta("shield_weight", 0.0))
			var rest_at := node.to_global(stance_rest)
			rest_at.y = _turf(rest_at.x, rest_at.z) + (node.global_basis * rest).y
			var other: Dictionary = contacts.get("R" if tag == "L" else "L", {})
			var turning := basis.orthonormalized().get_rotation_quaternion().angle_to(
				node.global_basis.orthonormalized().get_rotation_quaternion())
			if not contact.has("settle_clock") and not other.has("settle_clock") \
					and (anchor.distance_to(rest_at) > 0.08 or turning > 0.2):
				contact["settle_clock"] = clock
				contact["settle_target"] = rest_at
				contact["settle_basis"] = node.global_basis
			if contact.has("settle_clock"):
				var u := clampf((clock - float(contact["settle_clock"])) / 0.2, 0.0, 1.0)
				var target: Vector3 = contact["settle_target"]
				var target_basis: Basis = contact["settle_basis"]
				var step := anchor.lerp(target, smoothstep(0.0, 1.0, u))
				step.y += sin(u * PI) * 0.055
				var rotation := basis.orthonormalized().get_rotation_quaternion().slerp(
					target_basis.orthonormalized().get_rotation_quaternion(), smoothstep(0.0, 1.0, u))
				_solve_leg(node, tag, step, Basis(rotation).scaled_local(basis.get_scale()), 1.0)
				if u >= 1.0:
					contact["anchor"] = target
					contact["basis"] = target_basis
					contact.erase("settle_clock")
				continue
		else:
			contact.erase("settle_clock")
		var weight := smoothstep(0.0, 0.045, clock - float(contact["clock"]))
		if outside:
			weight = 0.0
		elif not standing:
			weight *= 1.0 - smoothstep(0.82, 1.0, stance)
		# An interruption or sudden change of direction may leave an old
		# plant behind. Release it before it could lock the knee straight.
		var hip := _joint(node, "Hip" + tag)
		var knee := _joint(node, "Knee" + tag)
		if hip == null or knee == null:
			continue
		var reach := hip.global_position.distance_to(knee.global_position) \
			+ knee.global_position.distance_to(ankle.global_position)
		var distance := hip.global_position.distance_to(anchor)
		weight *= 1.0 - smoothstep(reach * 0.94, reach * 1.04, distance)
		# And never faster than `CONTACT_RELEASE`: a foot comes off the grass,
		# it does not jump off it.
		weight = maxf(weight, float(contact.get("weight", 0.0)) - maxf(clock - previous, 0.0) / CONTACT_RELEASE)
		if weight <= 0.0 and outside:
			contacts.erase(tag)
			continue
		# Roll off the toe while its contact point stays fixed. The ankle
		# rises around that point, rather than dragging a flat boot away.
		var push := 0.0 if standing else smoothstep(0.6, 0.94, stance) \
			* 0.45 * clampf(speed / 4.0, 0.0, 1.0)
		var pushed := (basis.orthonormalized() * Basis(Vector3.RIGHT, push)).scaled_local(basis.get_scale())
		var toe: Vector3 = feet[tag]["sole_tip"]
		anchor += basis * toe - pushed * toe
		contact["weight"] = weight
		_solve_leg(node, tag, anchor, pushed, weight)
	node.set_meta("gait_contacts", contacts)


## Present the inside before a named pass arrives. The forecast is a receiving
## attempt; the actual touch solver takes over only if contact really happens.
func _pose_receive_contacts(node: Node3D, index: int) -> void:
	var tick: int = _curr.player_receive_tick[index]
	var contact: Vector3 = _curr.player_receive_pos[index]
	var now := lerpf(float(_prev.tick), float(_curr.tick), _alpha)
	var seconds := (float(tick) - now) * SimConsts.DT
	if tick < 0 or seconds < 0.0 or seconds > 0.4 or not contact.is_finite():
		return
	var weight := 1.0 - smoothstep(0.08, 0.4, seconds)
	var foot: int = _curr.player_receive_foot[index]
	var tag := _side(foot)
	var feet: Dictionary = node.get_meta("feet_rest", {})
	if not feet.has(tag):
		return
	var line := -SimConsts.horizontal(_curr.player_receive_in[index]).normalized()
	if line.length_squared() < 0.01:
		return
	var yaw := -atan2(line.z, line.x) + PI * 0.5 + _out(foot) * PI * 0.5
	var basis := Basis(Vector3.UP, yaw).scaled_local(node.global_basis.get_scale())
	contact.y += _turf(contact.x, contact.z)
	var target := contact - line * BALL_DRAW_RADIUS - basis * Vector3(feet[tag]["inside"])
	# Reach toward arrival, without placing the boot against a ball still away.
	target -= line * 0.08 * smoothstep(0.0, 0.4, seconds)
	_solve_leg(node, tag, target, basis, weight, basis.z)
	_blend_lean(node, 0.12, -_out(foot) * 0.08, 0.0, weight)
	_blend(node, "ShoulderL", -0.12, -0.3, weight)
	_blend(node, "ShoulderR", -0.12, 0.3, weight)
	var contacts: Dictionary = node.get_meta("gait_contacts", {})
	contacts.erase(tag)


## Actual contacts for actions with no queued plant. Keep these separate from
## the forecast used during a pass's wind-up. Never move the ball to the boot.
## Footed strikes. A planned one is met by `_pose_strike_contacts`; one with no
## wind-up -- first time, or struck the moment it was reached -- is met here, at
## the touch, or nothing takes the boot to the ball at all.
const FOOTED_STRIKES := [
	SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.LOFTED_PASS,
	SimTelemetry.Touch.THROUGH_BALL, SimTelemetry.Touch.CROSS,
	SimTelemetry.Touch.SHOT, SimTelemetry.Touch.CLEARANCE,
]


func _pose_touch_contacts(node: Node3D, index: int, clock: float, anim: int, age: float, dribbling: bool) -> void:
	var unplanned := anim in [SimConsts.Anim.KICK_LIGHT, SimConsts.Anim.KICK_HARD] \
		and FOOTED_STRIKES.has(_curr.player_touch_kind[index]) \
		and int(node.get_meta("contact_plant", -1)) < 0
	var active := dribbling or unplanned or anim in [SimConsts.Anim.TRAP, SimConsts.Anim.TACKLE, SimConsts.Anim.VOLLEY]
	# The drawn frame trails the snapshot by up to a tick, so the touch tick
	# itself is drawn at an age of about minus one tick.
	if not active or age < -SimConsts.DT or age > 0.3:
		node.set_meta("touch_support_tick", -1)
		return
	var contact: Vector3 = _curr.player_touch_pos[index]
	if not contact.is_finite():
		return
	var feet: Dictionary = node.get_meta("feet_rest", {})
	var foot: int = _curr.player_foot[index]
	var kicking := _side(foot)
	var support := _side(SimAttributes.other_foot(foot))
	if not feet.has(kicking) or not feet.has(support):
		return
	var previous: float = node.get_meta("touch_support_clock", clock)
	node.set_meta("touch_support_clock", clock)
	var tick: int = _curr.player_touch_tick[index]
	if int(node.get_meta("touch_support_tick", -1)) != tick \
			or clock < previous or clock - previous > 0.25:
		var rest: Vector3 = feet[support]["ankle"]
		var anchor := node.to_global(rest)
		anchor.y = _turf(anchor.x, anchor.z) + (node.global_basis * rest).y
		node.set_meta("touch_support_anchor", anchor)
		node.set_meta("touch_support_basis", node.global_basis)
		node.set_meta("touch_support_tick", tick)
	var line := SimConsts.horizontal(_curr.player_touch_out[index]).normalized()
	var basis := node.global_basis
	var point: Vector3 = feet[kicking]["tip"]
	var meet := 1.0 - smoothstep(0.0, 0.09, age)
	var knee_direction := Vector3.ZERO
	if unplanned and _curr.player_sidefoot[index] == 1:
		var yaw := -atan2(line.z, line.x) + PI * 0.5 + _out(foot) * PI * 0.5
		basis = Basis(Vector3.UP, yaw).scaled_local(node.global_basis.get_scale())
		point = feet[kicking]["inside"]
		knee_direction = basis.z
	if anim == SimConsts.Anim.TRAP and contact.y > THIGH_FROM:
		# On the thigh: the boot stays off the ball; only the support plants.
		_solve_leg(node, support, node.get_meta("touch_support_anchor"),
			node.get_meta("touch_support_basis"), 1.0 - smoothstep(0.06, 0.22, age))
		return
	if anim == SimConsts.Anim.TRAP:
		# Present the inside to the arriving ball, then give in its direction.
		var incoming := SimConsts.horizontal(_curr.player_touch_in[index]).normalized()
		if incoming.length_squared() > 0.01:
			line = -incoming
			var yaw := -atan2(line.z, line.x) + PI * 0.5 + _out(foot) * PI * 0.5
			basis = Basis(Vector3.UP, yaw).scaled_local(node.global_basis.get_scale())
			point = feet[kicking]["inside"]
			knee_direction = basis.z
			contact += incoming * 0.12 * smoothstep(0.0, 0.16, age)
		meet = 1.0 - smoothstep(0.08, 0.22, age)
	contact.y = maxf(contact.y, BALL_DRAW_RADIUS) + _turf(contact.x, contact.z)
	var target := contact - line * BALL_DRAW_RADIUS - basis * point
	if unplanned:
		_lunge_toward(node, kicking, target, meet)
	# The support leg after the lunge, so it is placed under the body that is
	# actually there.
	if not dribbling:
		_solve_leg(node, support, node.get_meta("touch_support_anchor"),
			node.get_meta("touch_support_basis"), 1.0 - smoothstep(0.06, 0.22, age))
	_solve_leg(node, kicking, target, basis, meet, knee_direction)


## A hold is still a moving ball in the simulation. Follow its top only while
## it is within reach, then let the boot roll off and return to the turf.
func _pose_hold_contacts(node: Node3D, index: int, clock: float, anim: int, t: float) -> void:
	if anim != SimConsts.Anim.HOLD:
		node.set_meta("hold_support", {})
		return
	var feet: Dictionary = node.get_meta("feet_rest", {})
	var tag := _side(_curr.player_foot[index])
	var support := _side(SimAttributes.other_foot(_curr.player_foot[index]))
	if not feet.has(tag) or not feet.has(support):
		return
	var ball := _prev.ball_pos.lerp(_curr.ball_pos, _alpha)
	ball.y = maxf(ball.y, _turf(ball.x, ball.z) + BALL_DRAW_RADIUS)
	var gap := SimConsts.horizontal_length(ball - _curr.player_pos[index])
	var weight := smoothstep(0.0, HOLD_PLANT_SECONDS, t) * (1.0 - smoothstep(0.65, 1.0, gap))
	weight *= 1.0 - smoothstep(0.25, 0.45, ball.y - _turf(ball.x, ball.z))
	var state: Dictionary = node.get_meta("hold_support", {})
	if state.is_empty() or state.get("tag", "") != support or clock < float(state.get("clock", clock)) or clock - float(state.get("clock", clock)) > 0.25:
		var rest: Vector3 = feet[support]["ankle"]
		var anchor := node.to_global(rest)
		anchor.y = _turf(anchor.x, anchor.z) + (node.global_basis * rest).y
		state = {"tag": support, "anchor": anchor, "basis": node.global_basis}
	state["clock"] = clock
	node.set_meta("hold_support", state)
	_solve_leg(node, support, state["anchor"], state["basis"], weight)
	var basis := node.global_basis * Basis(Vector3.RIGHT, -0.2 * smoothstep(0.5, 0.9, gap))
	var target := ball + Vector3.UP * (BALL_DRAW_RADIUS - HOLD_SOLE_OVERLAP) - basis * Vector3(feet[tag]["sole"])
	# Fade toward the planted rest boot once the ball has rolled away.
	var rest: Vector3 = feet[tag]["ankle"]
	var floor_at := node.to_global(rest)
	floor_at.y = _turf(floor_at.x, floor_at.z) + (node.global_basis * rest).y
	_solve_leg(node, tag, floor_at.lerp(target, weight), basis, smoothstep(0.0, HOLD_PLANT_SECONDS, t))


## The kick shape's window, timed by the strike tick the snapshot carries
## (`SimSnapshot.player_strike`: the queued strike's tick while he winds up,
## his last strike's after). Returns (weight, seconds to the strike, phase of
## the follow-through, force): the weight is how much of the kick pose is laid
## over the gait -- rising over the last stride before contact, whatever the
## anim says, and falling away over the end of the follow-through -- and zero
## when there is no kick to show. Before the strike the sim still shows the
## run to the spot, so the shape is not the anim's to start; after it, the
## anim is the one clock the follow-through has.
func _kick_window(index: int, anim: int, t: float, span: float) -> Vector4:
	var kicking: bool = anim == SimConsts.Anim.KICK_LIGHT or anim == SimConsts.Anim.KICK_HARD \
			or anim == SimConsts.Anim.VOLLEY
	var force := 1.2
	if anim == SimConsts.Anim.KICK_HARD:
		force = 1.45
	elif anim == SimConsts.Anim.KICK_LIGHT:
		force = 1.0
	var strike: int = _curr.player_strike[index]
	var now: float = lerpf(float(_prev.tick), float(_curr.tick), _alpha)
	var r: float = (float(strike) - now) * SimConsts.DT
	if r > 0.0:
		if r > KICK_LEAD:
			return Vector4.ZERO
		return Vector4(1.0 - smoothstep(KICK_SET, KICK_LEAD, r), r, 0.0, force)
	if not kicking:
		return Vector4.ZERO
	var since: float = -r
	# A strike older than the anim is not this anim's: a kick pose that was
	# started by something else is timed by its own clock.
	if since > t + 0.1:
		since = t
	var u: float = _quantise(since) / span
	if u >= 1.0:
		return Vector4.ZERO
	return Vector4(1.0 - smoothstep(KICK_FADE, 1.0, u), r, u, force)


## The kick's timing, in seconds before contact and share of the follow-through.
## The shape starts coming in `KICK_LEAD` before contact and is all there by
## `KICK_SET`: the last stride, the one the plant foot lands on. The leg goes
## back over the last `KICK_DRAW`, is at the top `KICK_TOP` before contact and
## comes through from there -- never held. After contact the shape fades over
## the last share of the follow-through from `KICK_FADE` into the run on.
const KICK_LEAD := 0.45
const KICK_SET := 0.25
const KICK_DRAW := 0.22
const KICK_TOP := 0.08
const KICK_FADE := 0.55


## Every named state on top of the gait: the ones that are a function of the
## figure and the phase alone (`pose_anim`), then the ones that turn the whole
## figure over -- a slide, a fall, a dive -- which need its yaw to do it about.
## `dive_roll` is the sign a rightward dive rolls the body, in the body frame.
## `foot` is the one the sim says struck the ball (`SimSnapshot.player_foot`).
## Returns whether the state was a named pose at all.
static func pose_state(node: Node3D, anim: int, u: float, t: float, yaw: float, dive_roll: float, foot := SimAttributes.FOOT_RIGHT) -> bool:
	if pose_anim(node, anim, u, t, foot):
		return true
	match anim:
		SimConsts.Anim.SLIDE:
			_pose_slide(node, yaw, u, foot)
		SimConsts.Anim.FALL:
			_pose_fall(node, yaw, u)
		SimConsts.Anim.GET_UP:
			_pose_get_up(node, yaw, u)
		SimConsts.Anim.DIVE_LEFT:
			_pose_dive(node, yaw, u, float(node.get_meta("dive_roll", -dive_roll)))
		SimConsts.Anim.DIVE_RIGHT:
			_pose_dive(node, yaw, u, float(node.get_meta("dive_roll", dive_roll)))
		SimConsts.Anim.STUMBLE:
			_pose_stumble(node, yaw, u)
		_:
			return false
	return true


## The half of the anim table whose shape is a function of the figure and the
## phase alone, and nothing else. Returns whether it handled the state.
##
## Split out so `parade` can play the **same** poses rather than a second set
## written to look like them: a figure judged standing still is half judged, and
## two tables would drift the first time one of them was tuned.
##
## What stays behind is what genuinely needs the match. A slide, a fall and a
## keeper's dive are posed off the player's own heading, and a parade has none.
static func pose_anim(node: Node3D, anim: int, u: float, t: float, foot := SimAttributes.FOOT_RIGHT) -> bool:
	match anim:
		SimConsts.Anim.KICK_LIGHT:
			_pose_kick(node, 0.0, u, 1.0, foot)
		SimConsts.Anim.KICK_HARD:
			_pose_kick(node, 0.0, u, 1.45, foot)
		SimConsts.Anim.HEADER:
			_pose_header(node, u)
		SimConsts.Anim.CELEBRATE:
			_pose_celebrate(node, t)
		SimConsts.Anim.DEJECTED:
			_pose_dejected(node, t)
		SimConsts.Anim.EXHAUSTED:
			_pose_exhausted(node, t)
		SimConsts.Anim.KEEPER_CATCH:
			_pose_catch(node, u)
		SimConsts.Anim.KEEPER_SPREAD:
			_pose_spread(node, u)
		SimConsts.Anim.THROW:
			if node.get_meta("keeper", false):
				_pose_keeper_throw(node, u)
			else:
				_pose_throw(node, u)
		SimConsts.Anim.KEEPER_HOLD:
			_pose_keeper_hold(node, t)
		SimConsts.Anim.HOLD:
			_pose_hold(node, t, foot)
		SimConsts.Anim.CHEST:
			_pose_chest(node, u)
		SimConsts.Anim.TACKLE:
			_pose_tackle(node, u, foot)
		SimConsts.Anim.PUNCH:
			_pose_punch(node, u)
		SimConsts.Anim.VOLLEY:
			_pose_volley(node, u, foot)
		SimConsts.Anim.TRAP:
			_pose_trap(node, u, foot)
		SimConsts.Anim.JUMP:
			_pose_jump(node, u)
		SimConsts.Anim.PROTEST:
			_pose_protest(node, t)
		SimConsts.Anim.BLOCK:
			_pose_block(node, u)
		_:
			return false
	return true


## The gait is geared to the ground, not to the clock.
##
## The run cycle used to advance by a fixed amount every stepped frame, so every
## player took 3.3 steps a second whatever their speed and only the size of the
## swing changed. Two things follow from that, and both are why a match read as
## twenty-two people walking.
##
## The first is that the legs never keep up with the pitch. Foot travel per step
## is about `2 * leg * sin(hip swing)`, so at the old amplitudes the gait was
## worth 1.4 m/s at a jog and 4.5 m/s at a sprint, against ground speeds of 2 and
## 7.5. Everyone skated forward, hardest exactly when they were running hardest.
##
## The second is that cadence is most of what says *how fast* — a sprint is
## visibly quicker feet, not just a longer stride. With one cadence for every
## speed, the only thing separating a shape-holding jog from a counter-attack was
## limb amplitude, which at match framing is a few pixels.
##
## So the phase advances by the distance actually covered, divided by the step
## length the current swing implies. Amplitude saturates and distance does not,
## which makes the cadence climb on its own: about 1.0 Hz at walking pace and
## 3.1 Hz flat out. Standing still, amplitude is zero and the cycle stops rather
## than freezing mid-stride.
const GAIT_SATURATION_SPEED := 7.0
const GAIT_SWING_MAX := 0.95
## Below 1 the swing fills out quickly and then saturates, so the low end of the
## speed range is spent lengthening the stride and the top end quickening it.
const GAIT_SWING_CURVE := 0.4
## Ceiling on the cycle, in Hz. It exists because a drawn frame rate cannot show
## a cycle faster than a few times it without the legs aliasing into a blur or a
## reversal; at 3.1 a sprinter's feet are quick and still legible, and the
## stepped mode drops it to the quarter of its frame rate the old value was.
const GAIT_MAX_CYCLE_HZ := 3.1


func _max_cycle_hz() -> float:
	if _step_fps <= 0.0:
		return GAIT_MAX_CYCLE_HZ
	return minf(GAIT_MAX_CYCLE_HZ, _step_fps * 0.24)


## Advances this player's gait phase over however much animation time has passed.
##
## Kept per node rather than derived from the clock, because a phase computed
## from `elapsed * frequency` jumps the moment the frequency changes, and here
## the frequency changes every time the player speeds up or slows down.
func _gait_phase(node: Node3D, index: int, clock: float, speed: float, amplitude: float) -> float:
	var phase: float = node.get_meta("gait_phase", -1.0)
	if phase < 0.0:
		# Staggered, so a team does not march in lockstep.
		phase = fmod(float(index) * 1.29, TAU)
		node.set_meta("gait_clock", clock)
		node.set_meta("gait_phase", phase)
		return phase
	var dt: float = clock - float(node.get_meta("gait_clock", clock))
	if dt < 0.0 or dt > 0.25:
		phase = fposmod(float(index) * 1.29, TAU)
		node.set_meta("gait_clock", clock)
		node.set_meta("gait_phase", phase)
		return phase
	if dt <= 0.0:
		return phase
	node.set_meta("gait_clock", clock)
	var step_length: float = 2.0 * _leg_length(node) * sin(amplitude)
	if step_length > 0.01:
		# Two steps to the cycle, so a cycle covers twice the step length.
		var cycle_hz: float = minf(speed / (2.0 * step_length), _max_cycle_hz())
		phase = fposmod(phase + TAU * cycle_hz * dt, TAU)
		node.set_meta("gait_phase", phase)
	return phase


## Hip height, which is the length of the leg the gait is geared to. Cached off
## the node: it is fixed at build time and varies per player with their height.
static func _leg_length(node: Node3D) -> float:
	if not node.has_meta("leg_length"):
		var hip := _joint(node, "HipL")
		node.set_meta("leg_length", hip.position.y if hip != null else 0.83)
	return node.get_meta("leg_length")


## What each leg does over one cycle, and why the shape of it is what it is.
##
## The hip is a pendulum: `sin(phase)`, positive swinging the leg *back*. So
## phase 0 is mid-stance with the leg underneath, phase π/2 is toe-off with it
## fully trailing, phase π is mid-swing with it passing under the body again on
## the way through, and phase 3π/2 is touchdown with it reaching forward.
##
## Everything else hangs off that timing. The old cycle had the hips and nothing
## else — the knee bent a little, but on the wrong half, and the boot was welded
## flat to the shin — so each leg swung through as a straight rod with the foot
## grazing the turf the whole way. That is the shuffle: no part of the figure
## ever leaves the ground, so the legs read as pushed along it rather than
## carrying the body over it.
##
## A run is the knee, not the hip. The knee folds hard just *after* toe-off,
## while the thigh is still trailing — heel toward the backside, foot lifted
## clear — and then extends again as the leg reaches forward, so it is nearly
## straight by the time it plants. Hence the lead: the flexion peak sits a little
## before mid-swing rather than on it. A second, much smaller bend at mid-stance
## is the leg taking the body's weight, which is what stops the stride looking
## stilted.
##
## The ankle is the other half of leaving the ground. It points hard at toe-off,
## which is the push, and comes up through the swing so the boot clears the grass
## and lands toes-first-ish rather than dragging.
const GAIT_KNEE_SWING := 2.1
const GAIT_KNEE_LEAD := 0.45
const GAIT_KNEE_STANCE := 0.5
const GAIT_ANKLE_PUSH := 0.75
const GAIT_ANKLE_LIFT := 0.45
## The share of the push a jog keeps, and how much of the knee's fold the ankle
## takes back in swing.
const GAIT_ANKLE_PUSH_JOG := 0.35
const GAIT_ANKLE_FOLD := 0.3
## How far the whole figure rides up between footfalls. Higher at mid-swing on
## each side and lowest at mid-stance, so it is twice a cycle — the second thing
## after the knees that separates running from gliding.
const GAIT_BOB := 0.12
## The bob is a jogger's: a sprinter drives along the ground rather than up off
## it, so it eases to this share of `GAIT_BOB` flat out.
const GAIT_SPRINT_BOB := 0.55
## Each foot's share of the cycle at a jog, as half its angle: about 40% on
## the grass and the rest of it in the air.
const GAIT_JOG_HALF_STANCE := 1.25
## And how far it sinks over the planted foot. This is not decoration: bending
## the stance knee lifts that foot off the grass by about the same three
## centimetres, so without the dip the figure runs on tiptoe at exactly the
## moment it should be carrying its own weight.
const GAIT_DIP := 0.035
## How round the bottom of the bob is, as a share of its height: the `e` in
## `sqrt(sin^2 + e^2) - e`. Rounder is smoother over the planted foot but
## holds the body lower as the foot leaves the grass, where the toe drags.
const GAIT_BOB_ROUND := 0.5


## How far the shoulders turn against the legs, per radian of hip swing: about
## seven degrees each way flat out, where the swing is `GAIT_SWING_MAX`, and
## three or four at a jog.
const GAIT_TWIST := 0.13
const GAIT_TWIST_JOG := 0.07


## A backpedal shortens the stride by this share, and pitches the lean back by
## `GAIT_BACKPEDAL_LEAN`: a man running backwards is upright and short-stepping.
const GAIT_BACKPEDAL_SHORTEN := 0.4
const GAIT_BACKPEDAL_LEAN := 0.15


## One leg, `tag` being "L" or "R" and `phase` already offset for the side.
## `along` and `across` are the shares of the travel in the body frame: the
## sagittal swing is scaled by the first and the hip is abducted by the second,
## so a side-step scissors the legs out and in instead of swinging them forward.
static func _pose_leg(node: Node3D, tag: String, phase: float, amplitude: float, along := 1.0, across := 0.0) -> void:
	var lift: float = maxf(-cos(phase + GAIT_KNEE_LEAD), 0.0)
	var planted: float = maxf(cos(phase), 0.0)
	var knee: float = amplitude * (
		GAIT_KNEE_SWING * pow(lift, 0.75) + GAIT_KNEE_STANCE * planted * planted
	)
	# Positive points the toe down, negative lifts it. The push is a sprinter's:
	# at a jog the foot leaves the grass nearly flat, and a toe pointed at the
	# turf behind a jogger is a man on tiptoe. It is also over by early swing,
	# and the folding knee brings the toe up with it (`GAIT_ANKLE_FOLD`), or
	# the shin swings the boot round until it points straight down.
	var push: float = lerpf(GAIT_ANKLE_PUSH_JOG, 1.0, smoothstep(0.5, 0.9, amplitude / GAIT_SWING_MAX))
	var ankle: float = amplitude * (
		GAIT_ANKLE_PUSH * push * pow(maxf(sin(phase), 0.0), 4.0)
		- GAIT_ANKLE_LIFT * maxf(-sin(phase), 0.0)
		- GAIT_ANKLE_FOLD * GAIT_KNEE_SWING * pow(lift, 0.75)
	)
	var lateral := sin(phase) * amplitude * across
	# A shuffle closes the feet and opens them again; it must not sweep a
	# boot through the other shin on the inward half of the step.
	lateral = minf(lateral, 0.1) if tag == "L" else maxf(lateral, -0.1)
	_rotate(node, "Hip" + tag, sin(phase) * amplitude * along, lateral)
	_rotate(node, "Knee" + tag, knee)
	_rotate(node, "Ankle" + tag, ankle)


func _pose_run(node: Node3D, index: int, clock: float, allow_cut := true) -> void:
	var v := _velocity(index)
	var speed: float = v.length()
	var turn := clampf(_turn_rate(node, index, clock), -1.0, 1.0)
	var acceleration := _gait_acceleration(node, v, clock)
	var f := _facing(index)
	var chase := _gait_chase(node, v, f, clock, allow_cut and _curr.player_body_slaved[index] == 1)
	if not allow_cut:
		chase = 0.0
		node.set_meta("gait_chase_offset", 0.0)
	f += chase
	_orient(node, -f + PI * 0.5, 0.0, 0.0)
	var forward := Vector3(cos(f), 0.0, sin(f))
	var drive := clampf(acceleration.dot(forward) / 6.0, -1.0, 1.0)
	var braking := clampf(-acceleration.dot(v.normalized()) / 6.0, 0.0, 1.0)
	# The travel in the body frame. The hips may be held off the run
	# (`SimPlayer.look_target`), and the legs go where the body goes, not
	# where the hips point: sideways is a shuffle, backwards a backpedal.
	var across := 0.0
	var back := 0.0
	if speed > 0.08:
		var along: float = (v.x * cos(f) + v.z * sin(f)) / speed
		across = (-v.x * sin(f) + v.z * cos(f)) / speed
		back = maxf(-along, 0.0)
	# A stationary turn still needs steps. A small presentation-only cadence
	# lifts and replants the feet while the simulation turns the body.
	var pivot := smoothstep(0.04, 0.22, absf(turn)) * (1.0 - smoothstep(0.08, 0.6, speed))
	speed = maxf(speed, pivot * 0.5)
	across = lerpf(across, signf(turn) * 0.8, pivot)
	var launch := _gait_launch(node, v.length(), clock, allow_cut)
	var shield: float = node.get_meta("shield_weight", 0.0)
	var amplitude := _gait_swing(speed, across, back, braking) * (1.0 - launch * 0.3) * (1.0 - shield * 0.3)
	var cut := _gait_cut(node, v, acceleration, clock, allow_cut)
	var phase := _gait_phase(node, index, clock, speed, amplitude)
	node.set_meta("gait_speed", speed)
	pose_gait(node, speed, phase, turn, across, back, drive, braking, launch, shield)
	pose_tired(node, 1.0 - smoothstep(STAMINA_TIRED_EMPTY, STAMINA_TIRED_FROM, _curr.player_stamina[index]),
		clampf(speed / GAIT_SATURATION_SPEED, 0.0, 1.0))
	var spine := _joint(node, "Spine")
	if spine != null:
		spine.rotation += Vector3(0.0, chase * 0.65, 0.0)
	if cut.y > 0.0:
		# Load the outside leg, then let the ordinary gait carry the push-off.
		var tag := "L" if cut.x < 0.0 else "R"
		var hip := _joint(node, "Hip" + tag)
		var knee := _joint(node, "Knee" + tag)
		if hip != null:
			hip.rotation.z += cut.x * 0.18 * cut.y
		if knee != null:
			knee.rotation.x += 0.3 * cut.y
		node.position.y -= 0.055 * cut.y
		_blend_lean(node, 0.15, cut.x * 0.22, -cut.x * 0.15, cut.y)
		_blend(node, "ShoulderL", -0.15, -0.45, cut.y)
		_blend(node, "ShoulderR", -0.15, 0.45, cut.y)


## Tiredness in the run (§9.5), from `SimSnapshot.player_stamina`: none above
## `STAMINA_TIRED_FROM`, all of it at `STAMINA_TIRED_EMPTY`. The sim's own
## fatigue knee is 0.4 (`SimConsts.STAMINA_FATIGUE_KNEE`); the body shows it a
## little before the legs lose pace, so it can be read before it costs him.
const STAMINA_TIRED_FROM := 0.5
const STAMINA_TIRED_EMPTY := 0.15


## A tired man runs heavy: the knees lift less, the arms hang and barely swing,
## the shoulders round and the head drops. `effort` is his pace's share of flat
## out, which is how much of it shows.
static func pose_tired(node: Node3D, tired: float, effort: float) -> void:
	if tired <= 0.0:
		return
	for tag in ["L", "R"]:
		var knee := _joint(node, "Knee" + tag)
		if knee != null:
			knee.rotation.x *= 1.0 - 0.25 * tired
		var shoulder := _joint(node, "Shoulder" + tag)
		if shoulder != null:
			shoulder.rotation.x *= 1.0 - 0.45 * tired
		var elbow := _joint(node, "Elbow" + tag)
		if elbow != null:
			elbow.rotation.x = lerpf(elbow.rotation.x, -0.2, 0.5 * tired)
	node.position.y -= 0.02 * tired * effort
	var spine := _joint(node, "Spine")
	if spine != null:
		spine.rotation.x += 0.12 * tired
	var neck := _joint(node, "Neck")
	if neck != null:
		neck.rotation.x += 0.12 * tired


## First strides start on a support leg, then lengthen as the body rises.
## A fresh replay sample is not evidence of a start; observe rest first.
static func _gait_launch(node: Node3D, speed: float, clock: float, allowed: bool) -> float:
	var previous: float = node.get_meta("gait_launch_clock", -1.0)
	node.set_meta("gait_launch_clock", clock)
	if previous < 0.0 or clock < previous or clock - previous > 0.25 or not allowed:
		node.set_meta("gait_launch_ready", allowed and speed < 0.12)
		node.set_meta("gait_launch_start", -1.0)
		return 0.0
	if speed < 0.12:
		node.set_meta("gait_launch_ready", true)
	var start: float = node.get_meta("gait_launch_start", -1.0)
	if speed > 0.25 and bool(node.get_meta("gait_launch_ready", false)):
		start = clock
		node.set_meta("gait_launch_start", start)
		node.set_meta("gait_launch_ready", false)
		var phase: float = node.get_meta("gait_phase", 0.0)
		node.set_meta("gait_phase", 0.0 if cos(phase) >= 0.0 else PI)
		node.set_meta("gait_clock", clock)
		node.set_meta("gait_restart", true)
	if start < 0.0:
		return 0.0
	return smoothstep(0.0, 0.07, clock - start) \
		* (1.0 - smoothstep(0.3, 0.85, clock - start)) * smoothstep(0.12, 0.5, speed)


## Lead the pelvis into a chase once the simulation releases the held look.
## Keep some shoulder attention on play while the feet open toward the run.
static func _gait_chase(node: Node3D, velocity: Vector3, facing: float, clock: float, slaved: bool) -> float:
	var previous: float = node.get_meta("gait_chase_clock", clock)
	var dt := clock - previous
	node.set_meta("gait_chase_clock", clock)
	var offset: float = node.get_meta("gait_chase_offset", 0.0)
	if dt < 0.0 or dt > 0.25:
		offset = 0.0
		dt = 0.0
	var target := 0.0
	if slaved and velocity.length() > 0.1:
		target = clampf(wrapf(atan2(velocity.z, velocity.x) - facing, -PI, PI), -0.5, 0.5) \
			* smoothstep(1.5, 3.5, velocity.length())
	offset = move_toward(offset, target, maxf(dt, 0.0) * 3.0)
	node.set_meta("gait_chase_offset", offset)
	return offset


## A sharp change in travel loads the outside boot. Facing alone can change
## while running straight, so it cannot select the plant. Re-arm only after
## the bend eases; a sustained curve must not restart the cut every stride.
static func _gait_cut(node: Node3D, velocity: Vector3, acceleration: Vector3,
		clock: float, allowed: bool) -> Vector2:
	var previous: float = node.get_meta("gait_cut_clock", -1.0)
	node.set_meta("gait_cut_clock", clock)
	if previous < 0.0 or clock < previous or clock - previous > 0.25 or not allowed:
		node.set_meta("gait_cut_start", -1.0)
		node.set_meta("gait_cut_armed", true)
		return Vector2.ZERO
	var speed := velocity.length()
	var lateral := acceleration - velocity.normalized() * acceleration.dot(velocity.normalized())
	var rate := lateral.length() / maxf(speed, 0.1)
	if rate < 0.65 or speed < 1.2:
		node.set_meta("gait_cut_armed", true)
	var start: float = node.get_meta("gait_cut_start", -1.0)
	if speed > 1.2 and lateral.length() > 3.5 and rate > 1.3 \
			and bool(node.get_meta("gait_cut_armed", true)) and (start < 0.0 or clock - start > 0.45):
		var side := -signf(lateral.dot(node.global_basis.x.normalized()))
		if side != 0.0:
			start = clock
			node.set_meta("gait_cut_start", start)
			node.set_meta("gait_cut_side", side)
			node.set_meta("gait_cut_armed", false)
			# Begin just inside stance, with the other foot in swing. The normal
			# contact solver anchors this boot and releases it at its reach limit.
			node.set_meta("gait_phase", fposmod(-0.7 + (PI if side > 0.0 else 0.0), TAU))
			node.set_meta("gait_clock", clock)
			node.set_meta("gait_contacts", {})
			node.set_meta("gait_restart", true)
	if start < 0.0:
		return Vector2.ZERO
	var age := clock - start
	var weight := smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(0.12, 0.3, age))
	return Vector2(float(node.get_meta("gait_cut_side", 0.0)), weight)


## Read acceleration over a short window, then smooth it. Differencing every
## rendered frame would amplify the small corrections in player separation.
static func _gait_acceleration(node: Node3D, velocity: Vector3, clock: float) -> Vector3:
	var previous: float = node.get_meta("gait_motion_clock", -1.0)
	var dt := clock - previous
	if previous < 0.0 or dt < 0.0 or dt > 0.25:
		node.set_meta("gait_motion_clock", clock)
		node.set_meta("gait_velocity_clock", clock)
		node.set_meta("gait_velocity", velocity)
		node.set_meta("gait_acceleration", Vector3.ZERO)
		node.set_meta("gait_acceleration_target", Vector3.ZERO)
		return Vector3.ZERO
	var acceleration: Vector3 = node.get_meta("gait_acceleration")
	if dt <= 0.0:
		return acceleration
	var window: float = clock - float(node.get_meta("gait_velocity_clock"))
	if window >= 0.1:
		var old_velocity: Vector3 = node.get_meta("gait_velocity")
		node.set_meta("gait_acceleration_target", ((velocity - old_velocity) / window).limit_length(8.0))
		node.set_meta("gait_velocity", velocity)
		node.set_meta("gait_velocity_clock", clock)
	var toward: Vector3 = node.get_meta("gait_acceleration_target")
	acceleration = acceleration.lerp(toward, 1.0 - exp(-dt / 0.12))
	node.set_meta("gait_motion_clock", clock)
	node.set_meta("gait_acceleration", acceleration)
	return acceleration


## Shorter steps for braking and lateral travel. Phase and pose must use the
## same stride length or the feet slip as soon as the body changes direction.
static func _gait_swing(speed: float, across: float, back: float, braking: float) -> float:
	return gait_amplitude(speed) * (1.0 - back * GAIT_BACKPEDAL_SHORTEN) \
		* (1.0 - absf(across) * 0.25) * (1.0 - braking * 0.25)


## How far the hips swing at this speed, and therefore how long a step is. Grows
## fast at walking pace and saturates, which is what makes the cadence climb.
static func gait_amplitude(speed: float) -> float:
	return GAIT_SWING_MAX * pow(
		clampf(speed / GAIT_SATURATION_SPEED, 0.0, 1.0), GAIT_SWING_CURVE)


## The run, as a shape: everything about it that is a function of the figure and
## the phase, and nothing that is a function of the match.
##
## Split out so the parade can run the **same** gait rather than a second one
## written to look like it. What the match keeps is where the phase comes from
## -- a real speed over a real leg length, quantised to the sim's step -- and
## that is a clock, not a pose.
## `across` is the share of the travel across the hips, signed, and `back` the
## share against them; both zero is the plain run, which is what the parade
## asks for.
static func pose_gait(node: Node3D, speed: float, phase: float, turn: float, across := 0.0, back := 0.0,
		drive := 0.0, braking := 0.0, launch := 0.0, shield := 0.0) -> void:
	var effort: float = clampf(speed / GAIT_SATURATION_SPEED, 0.0, 1.0)
	var along: float = sqrt(maxf(1.0 - across * across, 0.0))
	if back > 0.0:
		along = -along
	var amplitude: float = _gait_swing(speed, across, back, braking) * (1.0 - launch * 0.3) * (1.0 - shield * 0.3)
	var swing := sin(phase) * amplitude * along
	var opposite := -swing

	_pose_leg(node, "L", phase, amplitude, along, across)
	_pose_leg(node, "R", phase + PI, amplitude, along, across)
	# Braking lands the feet ahead of the hips. A lateral step keeps a wider
	# base, so the feet open and close without scissoring through each other.
	for tag in ["L", "R"]:
		var hip := _joint(node, "Hip" + tag)
		var knee := _joint(node, "Knee" + tag)
		if hip != null:
			hip.rotation.x -= braking * along * 0.16
			hip.rotation.z += (-1.0 if tag == "L" else 1.0) * (absf(across) * 0.12 + shield * 0.18)
		if knee != null:
			knee.rotation.x += braking * 0.18 + absf(across) * 0.1 + shield * 0.3
	# Arms swing against the legs — left arm forward with the right leg — and
	# drive harder the faster the player runs. The elbow closes up with effort:
	# a sprinter carries his hands high and his arms folded, a jogger does not.
	_rotate(node, "ShoulderL", opposite * 0.78)
	_rotate(node, "ShoulderR", swing * 0.78)
	# Both elbows carry the same bend: the two arms are half a cycle apart, so
	# the size of the swing is the same on each side however it is measured.
	var elbow: float = -0.3 - effort * 0.5 - absf(swing) * 0.35 - launch * 0.25
	_rotate(node, "ElbowL", elbow)
	_rotate(node, "ElbowR", elbow)

	# Lean into the run, and bank into a turn. Positive x pitches the torso
	# forward: this was negative, so runners leaned back as they accelerated.
	# And the shoulders turn against the legs, with the arms: the side whose
	# arm is forward comes forward. `swing` positive is `ShoulderL`'s arm
	# forward, and it sits at -x, so a positive yaw. At the match camera a limb
	# is a few pixels and a pair of shoulders is not.
	var twist := swing * lerpf(GAIT_TWIST_JOG, GAIT_TWIST, effort)
	_lean(node, effort * 0.22 * maxf(along, 0.0) - back * GAIT_BACKPEDAL_LEAN + drive * 0.18 + launch * 0.22,
		turn * 0.25, twist)
	var spine := _joint(node, "Spine")
	if spine != null:
		spine.position.y = _spine_base(node) + absf(swing) * 0.02
	var neck := _joint(node, "Neck")
	if neck != null:
		# The head stays up while the torso pitches, and turns back against the
		# shoulders' twist, so the face keeps facing where the player is going.
		neck.rotation = Vector3(-effort * 0.1, -twist, 0.0)
	# The whole figure rides up and down as it runs: up between footfalls, down
	# over the planted foot, twice a cycle. The swing's own size, `|sin|`,
	# comes to a point over the planted foot, and in slow motion the body was
	# seen to stop sinking and start rising in the same instant; this is it
	# with the point rounded off (`GAIT_BOB_ROUND`), the same everywhere else.
	var planted := cos(phase)
	var up := sin(phase)
	up = (sqrt(up * up + GAIT_BOB_ROUND * GAIT_BOB_ROUND) - GAIT_BOB_ROUND) \
		/ (sqrt(1.0 + GAIT_BOB_ROUND * GAIT_BOB_ROUND) - GAIT_BOB_ROUND) * amplitude * absf(along)
	var bob := GAIT_BOB * lerpf(1.0, GAIT_SPRINT_BOB, smoothstep(3.5, GAIT_SATURATION_SPEED, speed))
	node.position.y = up * bob - amplitude * planted * planted * GAIT_DIP \
		- shield * _leg_length(node) * 0.1 - launch * 0.045 - braking * 0.045 - absf(drive) * 0.02 - absf(across) * 0.025 \
		- absf(turn) * minf(speed / 3.0, 1.0) * 0.035


## A standard pass: open the hip and toe, a short swing through the inside
## of the boot, then a low follow-through into the next step. Mirrored by foot.
static func _pose_pass(node: Node3D, r: float, u: float, foot: int, w: float) -> void:
	var k := _side(foot)
	var s := _side(SimAttributes.other_foot(foot))
	var m := _out(foot)
	var hip := -0.32
	var knee := 0.25
	var opening := 1.0
	if r > 0.0:
		var draw := 1.0 - smoothstep(KICK_TOP, KICK_DRAW, r)
		var through := 1.0 - smoothstep(0.0, KICK_TOP, r)
		hip = lerpf(0.35 * draw, hip, through)
		knee = lerpf(0.25 + 0.35 * draw, knee, through)
		opening = 1.0 - smoothstep(KICK_TOP, KICK_LEAD, r)
	else:
		var rise := smoothstep(0.0, 0.25, u)
		var recover := smoothstep(0.25, 1.0, u)
		hip = lerpf(lerpf(-0.32, -0.65, rise), 0.0, recover)
		knee = lerpf(0.25, 0.45, recover)
		opening = 1.0 - smoothstep(0.25, 1.0, u)
	_blend_rotation(node, "Hip" + k, Vector3(hip, m * 1.1 * opening, m * 0.12 * opening), w)
	_blend(node, "Knee" + k, knee, 0.0, w)
	_blend_rotation(node, "Ankle" + k,
		Vector3(-hip - knee, m * (PI * 0.5 - 1.1) * opening, 0.0), w)
	_blend(node, "Hip" + s, 0.08, 0.0, w)
	_blend(node, "Knee" + s, 0.22, 0.0, w)
	_blend(node, "Shoulder" + k, 0.2 * opening, m * 0.4, w)
	_blend(node, "Shoulder" + s, -0.3 * opening, -m * 0.5, w)
	_blend(node, "ElbowL", -0.4, 0.0, w)
	_blend(node, "ElbowR", -0.4, 0.0, w)
	_blend_lean(node, 0.08, -m * 0.10, -m * 0.12 * opening, w)


## The kick, timed to contact and laid over the gait by `w` (`_kick_window`).
## `r` is seconds to contact, `u` the share of the follow-through after it.
## Before contact: the load -- weight back on the standing leg, knees soft,
## arms out wide, the torso back and banked away from the ball -- then the
## kicking leg drawn back over the last `KICK_DRAW`, its knee folded and the
## opposite arm forward, and brought through from the top in the last
## `KICK_TOP` into the contact shape. After it: the leg through the ball and
## up across the body, highest a little after contact, the torso back and
## turning on the hips toward the standing side, arms wide, easing out as he
## runs on. Mirrored onto the foot the sim struck it with. No squash and
## stretch.
## The strike's shape by how the boot meets the ball (`SimTouch.StrikeStyle`):
##   lean   the torso at contact, and through the follow-through, per force
##   ankle  the kicking ankle at contact: pointed for the laces, cocked up to
##          get under a chip
##   draw   how far back the backswing goes
##   follow how high the leg carries on after the ball
##   across how far the leg swings across the body after it, and the torso
##          turns with it
## A drive is over the ball and through it low; a lofted ball leans back and
## lifts; a cross wraps round across the body; a chip is a short stab that
## stops; a clearance is all of it, as hard as he can.
const KICK_STYLES := [
	{"lean": 0.1, "lean_f": 0.12, "ankle": 0.55, "draw": 1.0, "follow": 0.85, "across": 0.35},
	{"lean": -0.32, "lean_f": -0.32, "ankle": 0.2, "draw": 1.0, "follow": 1.15, "across": 0.35},
	{"lean": -0.22, "lean_f": -0.18, "ankle": 0.15, "draw": 0.9, "follow": 1.0, "across": 1.0},
	{"lean": -0.2, "lean_f": -0.15, "ankle": -0.35, "draw": 0.6, "follow": 0.55, "across": 0.2},
	{"lean": -0.4, "lean_f": -0.42, "ankle": 0.3, "draw": 1.1, "follow": 1.35, "across": 0.5},
]


static func _pose_kick(node: Node3D, r: float, u: float, force: float, foot: int, w := 1.0,
		style := SimTouch.StrikeStyle.LOFT) -> void:
	var k := _side(foot)
	var s := _side(SimAttributes.other_foot(foot))
	var m := _out(foot)
	var shape: Dictionary = KICK_STYLES[clampi(style, 0, KICK_STYLES.size() - 1)]
	var ankle_c: float = shape["ankle"]
	# The contact shape, the one frame both halves meet at.
	var c_hip_k := -1.15 * force * lerpf(0.65, 1.0, float(shape["draw"]))
	var c_knee_k := 0.12
	var c_hip_s := 0.3 * force
	var c_knee_s := 0.35 * force
	var c_sh_s := -0.8 * force
	var c_sh_k := 0.55 * force
	var c_lean := float(shape["lean"]) * force
	if r > 0.0:
		var draw: float = (1.0 - smoothstep(KICK_TOP, KICK_DRAW, r)) * float(shape["draw"])
		# The top of the backswing.
		var hip_k := 0.9 * draw
		var knee_k := 1.2 * draw
		var ankle_k := 0.3 * draw
		var hip_s := 0.15 * draw
		var knee_s := 0.25 + 0.05 * draw
		var sh_s := -0.5 - 0.5 * draw
		var sh_k := 0.2 + 0.3 * draw
		var lean := -0.12 - 0.08 * draw
		if r < KICK_TOP:
			# Through from the top into contact.
			var d: float = smoothstep(0.0, 1.0, 1.0 - r / KICK_TOP)
			hip_k = lerpf(hip_k, c_hip_k, d)
			knee_k = lerpf(knee_k, c_knee_k, d)
			ankle_k = lerpf(ankle_k, ankle_c, d)
			hip_s = lerpf(hip_s, c_hip_s, d)
			knee_s = lerpf(knee_s, c_knee_s, d)
			sh_s = lerpf(sh_s, c_sh_s, d)
			sh_k = lerpf(sh_k, c_sh_k, d)
			lean = lerpf(lean, c_lean, d)
		_blend(node, "Hip" + k, hip_k, 0.0, w)
		_blend(node, "Knee" + k, knee_k, 0.0, w)
		_blend(node, "Ankle" + k, ankle_k, 0.0, w)
		_blend(node, "Hip" + s, hip_s, 0.0, w)
		_blend(node, "Knee" + s, knee_s, 0.0, w)
		# Arms out wide for the balance, the opposite one forward.
		_blend(node, "Shoulder" + s, sh_s, -0.9 * _out(SimAttributes.other_foot(foot)), w)
		_blend(node, "Shoulder" + k, sh_k, 0.9 * m, w)
		_blend(node, "ElbowL", -0.35, 0.0, w)
		_blend(node, "ElbowR", -0.35, 0.0, w)
		_blend_lean(node, lean, -0.18 * m, 0.0, w)
		return
	# The follow-through: the leg carries on up past contact, then eases.
	var rise: float = smoothstep(0.0, 0.25, u)
	var ease: float = smoothstep(0.25, 1.0, u)
	var follow: float = shape["follow"]
	var swing: float = lerpf(lerpf(1.0, follow, rise), 0.25, ease) * force
	# The body opens after the ball is gone: quick to its widest, then eases.
	var open: float = smoothstep(0.0, 0.3, u) * lerpf(1.0, 0.35, u) * force
	var across: float = shape["across"]
	# The kicking leg crosses the body on the way up; `_out` is the lateral's
	# sign away from it.
	_blend(node, "Hip" + k, -1.15 * swing, -m * across * open, w)
	_blend(node, "Knee" + k, 0.12 + 0.3 * ease, 0.0, w)
	_blend(node, "Ankle" + k, ankle_c * (1.0 - ease), 0.0, w)
	_blend(node, "Hip" + s, 0.3 * swing, 0.0, w)
	_blend(node, "Knee" + s, 0.35 * swing, 0.0, w)
	var wide: float = 0.9 * (1.0 - 0.6 * ease)
	_blend(node, "Shoulder" + s, -0.8 * swing, -wide * _out(SimAttributes.other_foot(foot)), w)
	_blend(node, "Shoulder" + k, 0.55 * swing, wide * m, w)
	_blend(node, "ElbowL", -0.3, 0.0, w)
	_blend(node, "ElbowR", -0.3, 0.0, w)
	# Banked away from the ball; a right-footed swing opens him to his left:
	# the figure faces +z and a positive yaw on the spine takes it toward +x,
	# its left. A cross turns him furthest.
	_blend_lean(node, float(shape["lean_f"]) * swing, -0.2 * m * swing,
		m * (0.25 + 0.2 * across / 0.35) * open, w)


## A compact push laid over the running stride, sized by pace relative to the man.
static func _pose_dribble(node: Node3D, u: float, foot: int, push: float) -> void:
	var w := 1.0 - smoothstep(0.2, 1.0, u)
	var k := _side(foot)
	var reach := lerpf(0.28, 0.6, clampf(push / 6.0, 0.0, 1.0))
	# A nudge within the running stride: the other leg keeps carrying him.
	_blend(node, "Hip" + k, -reach, _out(foot) * 0.08, w)
	_blend(node, "Knee" + k, 0.35 + u * 0.4, 0.0, w)
	_blend(node, "Ankle" + k, 0.12, 0.0, w)
	_blend(node, "Shoulder" + _side(SimAttributes.other_foot(foot)), -0.3, 0.0, w * 0.4)


## The joint suffix for a foot.
static func _side(foot: int) -> String:
	return "L" if foot == SimAttributes.FOOT_LEFT else "R"


## The sign the lateral of a joint on this foot's side takes to go out from the
## body.
static func _out(foot: int) -> float:
	return -1.0 if foot == SimAttributes.FOOT_LEFT else 1.0


## The volley: a ball struck off the grass, so the leg comes up to it and the
## body leans away to let it. Contact is the first frame, like the kick, and
## the leg comes down out of it. The opposite arm is out high for balance.
static func _pose_volley(node: Node3D, u: float, foot: int, w := 1.0) -> void:
	var swing: float = lerpf(1.0, 0.15, smoothstep(0.0, 1.0, u))
	var k := _side(foot)
	var s := _side(SimAttributes.other_foot(foot))
	var m := _out(foot)
	# The leg rises to the ball's height (`contact_y`): straight, it reaches
	# height h at acos(1 - h / leg) off the vertical. Above the hip it is a
	# side volley, the leg swung round and the body laid over away from it.
	var height: float = float(node.get_meta("contact_y", 0.6))
	var lift: float = acos(clampf(1.0 - height / _leg_length(node), -0.6, 0.95))
	var side := smoothstep(0.75, 1.1, height)
	_blend(node, "Hip" + k, -lift * swing, (0.35 + 0.6 * side) * swing * m, w)
	_blend(node, "Knee" + k, 0.15, 0.0, w)
	_blend(node, "Ankle" + k, 0.5 * swing, 0.0, w)
	# Standing leg on its toe.
	_blend(node, "Hip" + s, 0.2 * swing, 0.0, w)
	_blend(node, "Knee" + s, 0.3 * swing, 0.0, w)
	_blend(node, "Ankle" + s, 0.4 * swing, 0.0, w)
	node.position.y += 0.06 * swing * w
	_blend(node, "Shoulder" + s, -1.4 * swing, -0.8 * swing * m, w)
	_blend(node, "Shoulder" + k, 0.9 * swing, 0.6 * swing * m, w)
	_blend(node, "ElbowL", -0.2, 0.0, w)
	_blend(node, "ElbowR", -0.2, 0.0, w)
	_blend_lean(node, -(0.25 + 0.3 * lift / PI) * swing, -(0.2 + 0.45 * side) * swing * m, 0.0, w)
	_blend(node, "Neck", 0.15 * swing, 0.0, w)


## Taking a ball down with the foot: raised to meet it, sole to the ball, then
## set down over the third of a second the sim holds the state. How high it is
## raised is how high the ball was (`contact_y`), so a ball dropping at the
## knee is met at the knee and a rolling one at the ankle.
static func _pose_trap(node: Node3D, u: float, foot: int) -> void:
	var settle: float = 1.0 - smoothstep(0.35, 1.0, u)
	var height: float = float(node.get_meta("contact_y", 0.3))
	var raise: float = clampf(height / 0.6, 0.15, 1.0)
	# A ball dropping between the knee and the waist is taken on the thigh:
	# thigh up level under it, shin hanging, and it gives downward.
	var thigh := smoothstep(THIGH_FROM, THIGH_FROM + 0.2, height)
	var give := sin(clampf(u / 0.5, 0.0, 1.0) * PI) * thigh
	var b := _side(foot)
	var s := _side(SimAttributes.other_foot(foot))
	var m := _out(foot)
	_rotate(node, "Hip" + b, lerpf(-(0.35 + 0.95 * raise), -1.45 + 0.35 * give, thigh) * settle,
		0.3 * settle * m * (1.0 - thigh))
	_rotate(node, "Knee" + b, lerpf(0.35 + 0.55 * raise, 1.45, thigh) * settle)
	_rotate(node, "Ankle" + b, lerpf(-0.3, 0.2, thigh) * settle)
	_rotate(node, "Hip" + s, 0.1 * settle)
	_rotate(node, "Knee" + s, (0.25 + 0.15 * give) * settle)
	_rotate(node, "Ankle" + s, 0.0)
	node.position.y -= (0.03 + 0.04 * give) * settle
	_rotate(node, "Shoulder" + s, -0.3 * settle, -0.5 * settle * m)
	_rotate(node, "Shoulder" + b, 0.2 * settle, 0.45 * settle * m)
	_rotate(node, "ElbowL", -0.3)
	_rotate(node, "ElbowR", -0.3)
	_lean(node, 0.2 * settle)
	_rotate(node, "Neck", 0.4 * settle)


## Above this contact height a first touch is the thigh, not the foot.
const THIGH_FROM := 0.5


## Up for a ball and not getting it, or up in a wall: the header's leap without
## the nod, both arms reaching and the eyes on the ball. The wall's men and the
## man who lost an aerial contest play it.
static func _pose_jump(node: Node3D, u: float) -> void:
	var fall: float = clampf(u / HEADER_LAND, 0.0, 1.0)
	var arc := 1.0 - fall * fall
	node.position.y += arc * _header_lift(node)
	_lean(node, -0.12 * arc)
	_rotate(node, "Neck", -0.35 * arc)
	_rotate(node, "ShoulderL", 2.4 * arc, -0.5 * arc)
	_rotate(node, "ShoulderR", 2.4 * arc, 0.5 * arc)
	_rotate(node, "ElbowL", 0.1)
	_rotate(node, "ElbowR", 0.1)
	_rotate(node, "HipL", 0.6 * arc)
	_rotate(node, "HipR", 0.35 * arc)
	_rotate(node, "KneeL", 1.1 * arc)
	_rotate(node, "KneeR", 0.5 * arc)
	_pose_landing(node, u)


## A stumble catches the remaining travel. The simulation supplies no impact
## direction here, so do not invent a shove from a nearby opponent.
func _observe_stumble(node: Node3D, index: int, clock: float, active: bool) -> void:
	var previous: float = node.get_meta("stumble_clock", -1.0)
	var started: float = node.get_meta("anim_started", clock)
	if not active:
		node.set_meta("stumble_started", -100.0)
		node.set_meta("stumble_contacts", {})
	elif float(node.get_meta("stumble_started", -100.0)) != started \
			or previous < 0.0 or clock < previous or clock - previous > 0.25:
		var travel := SimConsts.horizontal(_curr.player_vel[index])
		if travel.length() < 0.1:
			travel = SimConsts.horizontal(_prev.player_vel[index])
		# Knocked off it: away from the man who beat him, whatever his run was.
		if _bumped(index, 0.3):
			travel = -_curr.player_bump_from[index] * maxf(travel.length(), 1.0)
		var local := Basis(Vector3.UP, PI * 0.5 - _facing(index)).inverse() * travel
		var direction := Vector2(local.x, local.z).normalized() if travel.length() >= 0.1 else Vector2(0.0, 1.0)
		node.set_meta("stumble_direction", direction)
		node.set_meta("stumble_side", signf(direction.x) if absf(direction.x) > 0.2 else _out(_curr.player_foot[index]))
		node.set_meta("stumble_started", started)
		node.set_meta("stumble_contacts", {})
	node.set_meta("stumble_clock", clock)


## Whether his last body contact (`SimSnapshot.player_bump_*`) is under
## `within` seconds old.
func _bumped(index: int, within: float) -> bool:
	var age := (float(_curr.tick) - float(_curr.player_bump_tick[index])) * SimConsts.DT
	return age >= 0.0 and age < within and _curr.player_bump_from[index].length_squared() > 0.5


## Reach a boot in the direction of travel, load its bent knee, then recover.
static func _pose_stumble(node: Node3D, yaw: float, u: float) -> void:
	var direction: Vector2 = node.get_meta("stumble_direction", Vector2(0.0, 1.0))
	var side: float = node.get_meta("stumble_side", 1.0)
	var step := "R" if side > 0.0 else "L"
	var support := "L" if side > 0.0 else "R"
	var rock := sin(smoothstep(0.0, 1.0, u) * PI)
	var weight := 1.0 - smoothstep(0.65, 1.0, u)
	var lift := sin(smoothstep(0.0, 0.6, u) * PI)
	var load := smoothstep(0.4, 0.65, u) * weight
	_orient(node, yaw, direction.y * 0.18 * rock, -direction.x * 0.22 * rock)
	node.position.y -= _leg_length(node) * (0.04 * rock + 0.055 * load)
	_blend(node, "ShoulderL", -0.25 * rock, -1.05 * rock, weight)
	_blend(node, "ShoulderR", -0.25 * rock, 1.05 * rock, weight)
	_blend(node, "ElbowL", -0.4, 0.0, weight)
	_blend(node, "ElbowR", -0.4, 0.0, weight)
	_blend(node, "Hip" + step, -0.45 * direction.y * rock, side * 0.3 * rock, weight)
	_blend(node, "Knee" + step, 0.25 + 0.65 * lift + 0.4 * load, 0.0, weight)
	_blend(node, "Hip" + support, 0.12 * direction.y * rock, 0.0, weight)
	_blend(node, "Knee" + support, 0.3 + 0.2 * rock, 0.0, weight)
	_blend_lean(node, direction.y * 0.12 * rock, -direction.x * 0.12 * rock, 0.0, weight)
	_blend(node, "Neck", -direction.y * 0.2 * rock, 0.0, weight)


## Both targets stay in world space. The catching boot lifts and lands while
## the other supports; neither target can pull the player or lengthen a leg.
func _pose_stumble_contacts(node: Node3D, u: float) -> void:
	var feet: Dictionary = node.get_meta("feet_rest", {})
	var state: Dictionary = node.get_meta("stumble_contacts", {})
	var side: float = node.get_meta("stumble_side", 1.0)
	var direction: Vector2 = node.get_meta("stumble_direction", Vector2(0.0, 1.0))
	var stepping := "R" if side > 0.0 else "L"
	if state.is_empty():
		var basis := Basis(Vector3.UP, node.rotation.y).scaled_local(node.global_basis.get_scale())
		state["basis"] = basis
		for tag in ["L", "R"]:
			if not feet.has(tag):
				continue
			var rest: Vector3 = feet[tag]["ankle"]
			var anchor := node.global_position + basis * rest
			anchor.y = _turf(anchor.x, anchor.z) + (basis * rest).y
			state[tag] = anchor
			if tag == stepping:
				var offset := Vector3(direction.x, 0.0, direction.y) * _leg_length(node) * 0.38
				offset.x += side * _leg_length(node) * 0.08
				var target := anchor + basis * offset
				target.y = _turf(target.x, target.z) + (basis * rest).y
				state["target"] = target
		node.set_meta("stumble_contacts", state)
	for tag in ["L", "R"]:
		if not state.has(tag):
			continue
		var target: Vector3 = state[tag]
		if tag == stepping:
			var step := smoothstep(0.0, 0.6, u)
			target = target.lerp(state["target"], step)
			target.y += sin(step * PI) * _leg_length(node) * 0.14
		var hip := _joint(node, "Hip" + tag)
		var knee := _joint(node, "Knee" + tag)
		var ankle := _joint(node, "Ankle" + tag)
		if hip == null or knee == null or ankle == null:
			continue
		var reach := hip.global_position.distance_to(knee.global_position) + knee.global_position.distance_to(ankle.global_position)
		var weight := (1.0 - smoothstep(0.72, 1.0, u)) \
			* (1.0 - smoothstep(reach * 0.94, reach * 1.04, hip.global_position.distance_to(target)))
		_solve_leg(node, tag, target, state["basis"], weight)


## The appeal: both hands up at the shoulders, palms out, a shrug on a slow
## clock. The fouler's, over whatever his legs are doing.
static func _pose_protest(node: Node3D, t: float) -> void:
	var shrug: float = 0.5 + 0.5 * sin(t * 4.0)
	var lat: float = 0.55 + 0.2 * shrug
	_rotate(node, "ShoulderL", -1.2, -lat)
	_rotate(node, "ShoulderR", -1.2, lat)
	_rotate(node, "ElbowL", -1.45)
	_rotate(node, "ElbowR", -1.45)
	_lean(node, -0.15)
	# A shake of the head: no. The neck's yaw; its roll tips the head over.
	var neck := _joint(node, "Neck")
	if neck != null:
		neck.rotation = Vector3(-0.2, 0.35 * sin(t * 7.0) * (1.0 - smoothstep(0.3, 1.0, t)), 0.0)


## Enter and leave the wide stance over a short weight transfer. Named actions
## own the legs; a replay jump starts from the current observation alone.
static func _shield_weight(node: Node3D, clock: float, allowed: bool, shielding: bool, speed: float) -> float:
	var previous: float = node.get_meta("shield_clock", -1.0)
	var target := (1.0 - smoothstep(1.2, 3.0, speed)) if shielding and allowed else 0.0
	var weight: float = node.get_meta("shield_weight", 0.0)
	if previous < 0.0 or clock < previous or clock - previous > 0.25:
		weight = target
		node.set_meta("shield_side", 1.0)
	elif not allowed:
		weight = 0.0
	else:
		weight = move_toward(weight, target, maxf(clock - previous, 0.0) / 0.22)
	node.set_meta("shield_clock", clock)
	node.set_meta("shield_weight", weight)
	return weight


## Choose the balancing arm from nearby pressure, without changing body travel.
func _shield_side(node: Node3D, index: int) -> float:
	var nearest := -1
	var distance := 2.5 * 2.5
	for j in _curr.player_count:
		if _curr.player_on_pitch[j] == 0 or _curr.player_team[j] == _curr.player_team[index]:
			continue
		var d := _curr.player_pos[j].distance_squared_to(_curr.player_pos[index])
		if d < distance:
			distance = d
			nearest = j
	var side: float = node.get_meta("shield_side", 1.0)
	if nearest >= 0:
		var local := node.global_basis.inverse() * (_curr.player_pos[nearest] - _curr.player_pos[index])
		# Keep the same arm when the opponent is almost directly behind him.
		if absf(local.x) > 0.15:
			side = signf(local.x)
	node.set_meta("shield_side", side)
	return side


static func _pose_shield(node: Node3D, side := 1.0, weight := 1.0) -> void:
	var near := "R" if side > 0.0 else "L"
	var far := "L" if side > 0.0 else "R"
	_blend(node, "Shoulder" + near, 0.8, side * 0.85, weight)
	_blend(node, "Elbow" + near, -0.3, 0.0, weight)
	_blend(node, "Shoulder" + far, -0.4, -side * 0.5, weight)
	_blend(node, "Elbow" + far, -0.4, 0.0, weight)
	_blend_lean(node, 0.28, -side * 0.12, 0.0, weight)
	_blend(node, "Neck", 0.25, 0.0, weight)


## The standing tackle: one leg thrown out long and low at the ball, the other
## folded under a body that has dropped to reach, arms out to balance it. What
## a man does over a ball he arrived at from a jog, where a slide would be a
## man on the grass for no reason. Like the kick, contact is the first frame and
## the rest is him gathering himself out of it.
static func _pose_tackle(node: Node3D, u: float, foot: int) -> void:
	var reach := 1.0 - smoothstep(0.12, 1.0, u)
	var lunge: float = node.get_meta("tackle_lunge", 0.5)
	var k := _side(foot)
	var s := _side(SimAttributes.other_foot(foot))
	var m := _out(foot)
	_blend(node, "Hip" + k, lerpf(-0.5, -1.25, lunge), 0.0, reach)
	_blend(node, "Knee" + k, lerpf(0.4, 0.12, lunge), 0.0, reach)
	_blend(node, "Ankle" + k, -0.25, 0.0, reach)
	_blend(node, "Hip" + s, lerpf(-0.15, 0.55, lunge), 0.0, reach)
	_blend(node, "Knee" + s, lerpf(0.35, 1.25, lunge), 0.0, reach)
	_blend(node, "Ankle" + s, -0.15, 0.0, reach)
	node.position.y -= lerpf(0.035, 0.25, lunge) * reach
	_blend(node, "Shoulder" + s, -0.6, -0.8 * m, reach)
	_blend(node, "Shoulder" + k, 0.35, 0.7 * m, reach)
	_blend(node, "ElbowL", -0.3, 0.0, reach)
	_blend(node, "ElbowR", -0.3, 0.0, reach)
	_blend_lean(node, lerpf(0.18, 0.5, lunge), -0.18 * lunge * m, 0.0, reach)
	_blend(node, "Neck", -0.2, 0.0, reach)


## The keeper's punch: one fist driven at a ball he cannot hold, in front of
## his face rather than over it, off the ground if the ball is above his reach.
## Contact is the first frame, like the header, and the rest is the arm coming
## down and the feet landing. The other arm goes out and down for balance.
static func _pose_punch(node: Node3D, u: float) -> void:
	var fall: float = clampf(u / HEADER_LAND, 0.0, 1.0)
	var arc := 1.0 - fall * fall
	node.position.y += arc * _punch_lift(node)
	# The fist on the ball's side (`punch_side`, set from the touch).
	var fist := "L" if float(node.get_meta("punch_side", 1.0)) < 0.0 else "R"
	var other := "R" if fist == "L" else "L"
	var out := -1.0 if fist == "L" else 1.0
	# Forward and up, about fifty degrees above the shoulder, elbow a little
	# bent: the fist sits ahead of the face at head height.
	_rotate(node, "Shoulder" + fist, lerpf(-1.1, -2.35, arc), 0.05 * out)
	_rotate(node, "Elbow" + fist, -0.35 * arc)
	_rotate(node, "Shoulder" + other, -0.45 * arc, 0.9 * arc * out)
	_rotate(node, "Elbow" + other, -0.25)
	# Torso in behind the fist, banked off the punching side.
	_lean(node, 0.12 * arc, -0.12 * arc * out)
	_rotate(node, "Neck", -0.3 * arc)
	# Knees drawn up under him in the air, one more than the other.
	_rotate(node, "HipL", 0.55 * arc)
	_rotate(node, "HipR", 0.3 * arc)
	_rotate(node, "KneeL", 1.0 * arc)
	_rotate(node, "KneeR", 0.5 * arc)
	_pose_landing(node, u)


## The spread at a man's feet (`SimKeeper.body_blocks`): down into a wide,
## low stance as the strike comes, legs out to take the ground either side,
## arms out low and wide to take what is over them, chest square to the ball;
## held, then he comes up out of it.
static func _pose_spread(node: Node3D, u: float) -> void:
	var w := smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.75, 1.0, u))
	node.position.y -= 0.22 * w
	_rotate(node, "HipL", -0.35 * w, -0.55 * w)
	_rotate(node, "HipR", -0.35 * w, 0.55 * w)
	_rotate(node, "KneeL", 0.7 * w)
	_rotate(node, "KneeR", 0.7 * w)
	_rotate(node, "ShoulderL", -0.45 * w, -1.15 * w)
	_rotate(node, "ShoulderR", -0.45 * w, 1.15 * w)
	_rotate(node, "ElbowL", -0.2 * w)
	_rotate(node, "ElbowR", -0.2 * w)
	_lean(node, 0.3 * w)
	_rotate(node, "Neck", -0.25 * w)


## The fist reaches about a head's height ahead of the face. Anything higher
## than that is a jump.
const PUNCH_REACH := 0.2


static func _punch_lift(node: Node3D) -> float:
	var contact: float = float(node.get_meta("contact_y", 0.0))
	if contact < 0.01:
		return HEADER_LIFT_MAX * 0.5
	return clampf(contact - _head_height(node) - PUNCH_REACH, 0.0, HEADER_LIFT_MAX)


## Where in the header's arc his feet are back on the grass. The rest of the span
## is the landing: knees still folded, arms still out, coming upright.
const HEADER_LAND := 0.7
## The most a footballer leaves the ground by. Half a metre is a good leap at a
## cross; with the head's centre at about 1.4 m (`_head_height`), that meets a
## ball at 1.9 on this figure's scale.
const HEADER_LIFT_MAX := 0.5
## The most he leaves it by to get his head to a ball higher than that
## (`leap_to`): the sim's best leap, `SimAerial.LEAP`, and the quarter of a
## metre this figure's head sits under a real one's.
const HEADER_LIFT_TOP := 0.8


## Airborne, arched, arms wide. What sells a header is not the head — it is the
## legs leaving the ground and tucking, so the figure is unmistakably not
## standing.
##
## The contact is the *first* frame of this pose, not the middle of it: the sim
## plays the anim after the ball has already gone, the same as it does for a
## kick. So the leap is at its apex when the pose starts and falls away from
## there. It used to be `sin(u * PI)` — the man stood flat on the grass while the
## ball changed direction over his head, then jumped a fifth of a second later
## under a ball that had already left, and was set back down before he landed.
## That is the header that looks like it bounces above the head.
##
## And how far he leaves the ground is the ball's business, not a constant. A
## fixed 0.55 m is a full leap at a ball on his forehead and half a leap at one
## over it; both read as the head missing.
static func _pose_header(node: Node3D, u: float) -> void:
	var fall: float = clampf(u / HEADER_LAND, 0.0, 1.0)
	# A body comes down like a body: slowly at first, then all at once.
	var arc := 1.0 - fall * fall
	node.position.y += arc * _header_lift(node)
	# Turned to where he sent it (`nod_turn`, a world angle off his facing,
	# so the other way round in the figure's yaw), the head more than the chest.
	var turn: float = node.get_meta("nod_turn", 0.0)
	# His head on the ball at the contact, which is this pose's first frame,
	# and coming back over his hips as he falls. With no ball in the scene
	# (the pose sheet) he is arched as he was drawn.
	var lean := Vector2(-0.3, 0.0)
	if head_on_ball and node.has_meta("nod_reach"):
		lean = head_lean_to(node, Basis(Vector3.UP, -turn * 0.35).inverse()
			* (node.get_meta("nod_reach") as Vector3), _header_lift(node))
	_lean(node, lean.x * arc, lean.y * arc)
	_rotate(node, "Neck", 0.4 * arc)
	# Arms thrown wide and back, mirrored.
	_rotate(node, "ShoulderL", 0.9 * arc, -1.35 * arc)
	_rotate(node, "ShoulderR", 0.9 * arc, 1.35 * arc)
	_rotate(node, "ElbowL", -0.4)
	_rotate(node, "ElbowR", -0.4)
	# One leg tucked under, the other trailing.
	_rotate(node, "HipL", 0.75 * arc)
	_rotate(node, "HipR", -0.3 * arc)
	_rotate(node, "KneeL", 1.3 * arc)
	_rotate(node, "KneeR", 0.35 * arc)
	var neck := _joint(node, "Neck")
	if neck != null:
		neck.rotation.y = -turn * 0.6 * arc
	var spine := _joint(node, "Spine")
	if spine != null:
		spine.rotation.y = -turn * 0.35 * arc
	_pose_landing(node, u)


## Absorb the landing after the feet reach the turf, then rise out of it.
## Jump height controls the compression; a standing nod needs no landing.
static func _pose_landing(node: Node3D, u: float) -> void:
	var landing := sin(clampf((u - HEADER_LAND) / (1.0 - HEADER_LAND), 0.0, 1.0) * PI)
	landing *= clampf(_header_lift(node) / 0.3, 0.0, 1.0)
	node.position.y -= landing * 0.07
	for tag in ["L", "R"]:
		var hip := _joint(node, "Hip" + tag)
		var knee := _joint(node, "Knee" + tag)
		if hip != null:
			hip.rotation.x -= landing * 0.25
		if knee != null:
			knee.rotation.x += landing * 0.6


## How high he has to get to meet this particular ball (`leap_to`): where he met
## it, latched at the touch, or failing that its height alone.
static func _header_lift(node: Node3D) -> float:
	if node.has_meta("nod_reach"):
		return leap_to(node, node.get_meta("nod_reach"))
	var contact: float = float(node.get_meta("contact_y", 0.0))
	if contact < 0.01:
		# No ball in the scene — the pose sheet. Show the leap it was drawn for.
		return HEADER_LIFT_MAX * 0.6
	return clampf(contact - _head_height(node), 0.0, HEADER_LIFT_MAX)


## The leap that puts his head on a ball at `reach` -- in his own frame, as
## `head_lean_to` takes it, its height off the grass. Up to `HEADER_LIFT_MAX`,
## the ball level with his head's centre, the forehead's ball. Past that, only
## as high as the lean (`head_lean_to`) then gets the head to it, the top of the
## forehead meeting it, and at most `HEADER_LIFT_TOP`.
##
## The sim heads a ball as high as a man's `SimAerial.leap_reach`, a real body's
## standing reach and a leap of up to `SimAerial.LEAP` on it. This figure's head
## is a third of him, its centre a quarter of a metre under a real forehead, and
## the drawn ball is bigger: standing, he meets one about 1.9 m up where the sim's
## man meets one at 2.0. Held to half a metre, the best leapers' headers were
## drawn a quarter of a metre under the ball.
static func leap_to(node: Node3D, reach: Vector3) -> float:
	var level := clampf(reach.y - _head_height(node), 0.0, HEADER_LIFT_MAX)
	if _head_gap(node, reach, level) <= 0.0:
		return level
	var short := level
	var there := HEADER_LIFT_TOP
	if _head_gap(node, reach, there) > 0.0:
		return there
	for step in 8:
		var mid := (short + there) * 0.5
		if _head_gap(node, reach, mid) > 0.0:
			short = mid
		else:
			there = mid
	return there


## How far his head is off a ball at `reach` at the top of a leap of `lift`,
## leaned as `head_lean_to` leans him: surface to surface, as far into it as
## `HEAD_PRESS` counting as on it. The lean is a turn about the spine, the head
## at the end of it.
static func _head_gap(node: Node3D, reach: Vector3, lift: float) -> float:
	var lean := head_lean_to(node, reach, lift)
	var head := _head_height(node)
	var pivot := _spine_base(node) * node.scale.y
	var lever := maxf(head - pivot, 0.2)
	var centre := Vector3(-sin(lean.y) * lever,
		pivot + lift + cos(lean.x) * cos(lean.y) * lever,
		sin(lean.x) * cos(lean.y) * lever)
	return centre.distance_to(reach) - (_head_radius(node) + BALL_DRAW_RADIUS - HEAD_PRESS)


## Experiment switch: his head goes to the ball at a header -- thrown at it
## over the last tenth of a second of the leap, which is from standing height,
## and on it at the contact (`head_lean_to`). False is the header as it was
## drawn: arched back over his hips as the ball arrived, wherever it was.
static var head_on_ball := true


## The most a header leans him: back off a ball that is on top of him, and
## onto one out in front or to a side.
const HEAD_LEAN_BACK := 0.45
const HEAD_LEAN_ON := 0.6
## How far into the head the ball is aimed: the head is not the ball its
## width makes of it, and a header met short of the ball reads as a miss
## where one met a little deep reads as the ball giving.
const HEAD_PRESS := 0.06


## The lean that puts his head on the ball: `(pitch, bank)` for `_lean`.
## `reach` is where the ball is from his feet in his own frame -- x across
## him, y up off the grass, z the way he faces -- and `lift` how far he has
## left the ground. The head is the size it is drawn, a third of the man, so
## a ball the sim's man meets a lean out in front is most of the way inside
## this one's reach already, and one he meets close is leaned away from: the
## drawn ball goes on the head's surface, not into it.
static func head_lean_to(node: Node3D, reach: Vector3, lift: float) -> Vector2:
	var head := _head_height(node)
	var lever := maxf(head - _spine_base(node) * node.scale.y, 0.2)
	var touching := _head_radius(node) + BALL_DRAW_RADIUS - HEAD_PRESS
	# Over his head's centre the ball sits on top of it, and needs less of
	# the lean.
	var over := reach.y - (head + lift)
	var apart := sqrt(maxf(touching * touching - over * over, 0.0))
	var flat := Vector2(reach.x, reach.z)
	var d := flat.length()
	var move := (flat / d if d > 1e-3 else Vector2(0.0, 1.0)) * (d - apart)
	return Vector2(
		asin(clampf(move.y / lever, -sin(HEAD_LEAN_BACK), sin(HEAD_LEAN_ON))),
		-asin(clampf(move.x / lever, -sin(HEAD_LEAN_ON), sin(HEAD_LEAN_ON))))


## Half the drawn head's width, read off its meshes as `_head_height` reads
## its centre: what a ball has to be within of that centre to be on it.
static func _head_radius(node: Node3D) -> float:
	if not node.has_meta("head_radius"):
		var head := _joint(node, "Head")
		var r := 0.3
		if head != null:
			var low := Vector3(INF, INF, INF)
			var high := -low
			var into := head.global_transform.affine_inverse()
			for child in head.find_children("*", "MeshInstance3D", true, false):
				var mesh := child as MeshInstance3D
				var box := mesh.get_aabb()
				for corner in 8:
					var at := into * (mesh.global_transform * box.get_endpoint(corner))
					low = low.min(at)
					high = high.max(at)
			if low.is_finite() and high.is_finite():
				var size := (high - low) * head.global_basis.get_scale()
				r = minf(size.x, minf(size.y, size.z)) * 0.5
		node.set_meta("head_radius", r)
	return node.get_meta("head_radius")


## Where this figure's head sits when it is standing — its centre, which is where
## a ball meets a forehead. Read off the joints it was built from, and cached: it
## never changes, and it varies with height the way the leg length does.
##
## **The Head joint is the pivot, not the head.** It sits at the chin, and on
## this figure the head is a third of the man: the pivot is at 1.12 m on a
## 1.8 m figure whose head runs from 0.99 to 1.80. Taken as the centre, every
## leap was about a quarter of a metre too high. The centre is read off the
## head's own meshes, in the joint's frame, so the pose it is read in does not
## matter.
static func _head_height(node: Node3D) -> float:
	if not node.has_meta("head_height"):
		var neck := _joint(node, "Neck")
		var head := _joint(node, "Head")
		var y := 1.7
		if neck != null and head != null:
			# In metres on the pitch: the joints sit in the figure's own
			# units, and a man is the figure scaled to his height. Read
			# unscaled, a short man's head was 8 cm over where it is drawn.
			y = (_spine_base(node) + neck.position.y + head.position.y) * node.scale.y
			var low := INF
			var high := -INF
			var into := head.global_transform.affine_inverse()
			for child in head.find_children("*", "MeshInstance3D", true, false):
				var mesh := child as MeshInstance3D
				var box := mesh.get_aabb()
				for corner in 8:
					var at := into * (mesh.global_transform * box.get_endpoint(corner))
					low = minf(low, at.y)
					high = maxf(high, at.y)
			if is_finite(low) and is_finite(high):
				y += (low + high) * 0.5 * head.global_basis.get_scale().y
		node.set_meta("head_height", y)
	return node.get_meta("head_height")


## Taking it down: chest thrown out and leaning away from the ball, arms wide of
## it, then upright with the eyes following it to the floor.
##
## The lean is the whole pose, and it is what tells a viewer this is not a
## header. A man cushioning a ball on his chest arches *back* — he gives with it,
## because a chest held square bounces it straight off — and his arms go out wide
## to keep them out of the way, which is also the shape that keeps him onside of
## a handball. Nothing leaves the ground: that is the other half of the read.
##
## Like the header and the kick, contact is the first frame. What follows is the
## half-second the ball spends dropping to his feet, and he spends it coming
## upright and looking down at it.
static func _pose_chest(node: Node3D, u: float) -> void:
	# Contact starts extended; absorption peaks afterwards, before the drop.
	var absorb := smoothstep(0.0, 0.28, u) * (1.0 - smoothstep(0.35, 0.85, u))
	var open := 1.0 - smoothstep(0.25, 0.9, u)
	var step := sin(smoothstep(0.48, 1.0, u) * PI)
	_blend_lean(node, -0.12 * open - 0.32 * absorb, 0.0, 0.0, 1.0 - u)
	_rotate(node, "Neck", lerpf(-0.3, 0.45, smoothstep(0.0, 0.8, u)))
	_blend(node, "ShoulderL", -0.35, -0.95, open)
	_blend(node, "ShoulderR", -0.35, 0.95, open)
	_blend(node, "ElbowL", -0.45, 0.0, open)
	_blend(node, "ElbowR", -0.45, 0.0, open)
	_blend(node, "HipL", -0.2 * absorb - 0.3 * step, 0.0, open + step * (1.0 - open))
	_blend(node, "HipR", -0.15 * absorb, 0.0, open)
	_blend(node, "KneeL", 0.55 * absorb + 0.6 * step, 0.0, open + step * (1.0 - open))
	_blend(node, "KneeR", 0.45 * absorb, 0.0, open)
	node.position.y -= 0.075 * absorb


## Feet first, body reclined behind them. The root pivot is at the feet, so a
## backward rotation drops the whole figure to the turf with the legs leading.
static func _pose_slide(node: Node3D, yaw: float, u: float, foot := SimAttributes.FOOT_RIGHT, recovery := 0.0) -> void:
	var drop := smoothstep(0.0, 0.35, u)
	var gather := smoothstep(0.0, 0.55, recovery)
	var rise := smoothstep(0.45, 1.0, recovery)
	var down := drop * (1.0 - rise)
	var k := _side(foot)
	var s := _side(SimAttributes.other_foot(foot))
	var m := _out(foot)
	_orient(node, yaw, -0.65 * down * (1.0 - gather), -m * 0.3 * down)
	# Lower the pelvis onto the trailing hip, keeping a little torso clearance.
	node.position.y = -0.42 * _leg_length(node) * down
	_rotate(node, "Hip" + k, lerpf(-0.9, -0.55, gather) * down)
	_rotate(node, "Hip" + s, lerpf(-0.2, 0.25, gather) * down, -m * 0.35 * down)
	_rotate(node, "Knee" + k, lerpf(0.12, 1.15, gather) * down)
	_rotate(node, "Knee" + s, 1.65 * down)
	_rotate(node, "Ankle" + k, -0.25 * down)
	_rotate(node, "Ankle" + s, 0.2 * down)
	_rotate(node, "Shoulder" + s, lerpf(0.6, -0.7, gather) * down, -m * 0.65 * down)
	_rotate(node, "Shoulder" + k, -0.25 * down, m * 0.8 * down)
	_rotate(node, "ElbowL", -0.3 * down)
	_rotate(node, "ElbowR", -0.3 * down)
	_lean(node, 0.25 * down + 0.35 * gather * down)
	_rotate(node, "Neck", 0.2 * down)


## Keep the posed figure above the turf using its actual mesh proportions.
## Only presentation height changes; the simulation supplies all slide travel.
func _ground_slide(node: Node3D) -> void:
	var meshes: Array = node.get_meta("slide_meshes", [])
	if meshes.is_empty():
		meshes = node.find_children("*", "MeshInstance3D", true, false)
		node.set_meta("slide_meshes", meshes)
	var clearance := INF
	for child in meshes:
		var mesh := child as MeshInstance3D
		var box := mesh.get_aabb()
		for corner in 8:
			var point := mesh.to_global(box.get_endpoint(corner))
			clearance = minf(clearance, point.y - _turf(point.x, point.z))
	if is_finite(clearance) and clearance < 0.0:
		node.position.y -= clearance


## Topples forward about the feet, accelerating the way a falling body does. A
## linear ramp reads as lying down on purpose.
##
## Flat on his front by the end, and nothing under the grass: the arms go out
## in front to break the fall while he is still upright, then come round past
## the head and out to the sides, because "in front" of a man on his face is
## the ground. The knees fold the shins up off it, and the head lifts. Short of
## dead flat, so the head and shoulders sit on the turf rather than in it.
static func _pose_fall(node: Node3D, yaw: float, u: float) -> void:
	# Which way (`fall_dir`, his own frame): the biggest of forward, back and
	# sideways decides the shape; the tilt goes the way he was sent.
	var dir: Vector2 = node.get_meta("fall_dir", Vector2(0.0, 1.0))
	var tilt := FALL_PITCH * u * u
	var flat := smoothstep(0.55, 1.0, u)
	if absf(dir.x) > absf(dir.y):
		# Onto his side: the arm underneath out to take it, knees drawn up.
		var s := signf(dir.x)
		_orient(node, yaw, 0.0, -s * tilt)
		var under := "L" if s < 0.0 else "R"
		var over := "R" if under == "L" else "L"
		_rotate(node, "Shoulder" + under, -0.4 * u, s * lerpf(0.6, 1.6, flat))
		_rotate(node, "Shoulder" + over, -0.6 * u, -s * 0.3)
		_rotate(node, "ElbowL", -0.3)
		_rotate(node, "ElbowR", -0.3)
		_rotate(node, "HipL", -0.6 * u)
		_rotate(node, "HipR", -0.8 * u)
		_rotate(node, "KneeL", 1.0 * u)
		_rotate(node, "KneeR", 1.3 * u)
		_rotate(node, "Neck", 0.0, -s * 0.3 * flat)
		return
	if dir.y < 0.0:
		# Onto his back: hands behind to break it, then flat, knees up.
		_orient(node, yaw, -tilt, 0.0)
		_rotate(node, "ShoulderL", lerpf(0.9 * u, 0.3, flat), -lerpf(0.4, 1.3, flat))
		_rotate(node, "ShoulderR", lerpf(0.9 * u, 0.3, flat), lerpf(0.4, 1.3, flat))
		_rotate(node, "ElbowL", -0.2)
		_rotate(node, "ElbowR", -0.2)
		_rotate(node, "HipL", -1.0 * flat)
		_rotate(node, "HipR", -0.7 * flat)
		_rotate(node, "KneeL", 1.5 * flat)
		_rotate(node, "KneeR", 1.1 * flat)
		_rotate(node, "Neck", 0.4 * flat)
		return
	_orient(node, yaw, tilt, 0.0)
	var arms: float = lerpf(-1.3 * u, 2.5, flat)
	var wide: float = lerpf(0.7 * u, 0.75, flat)
	_rotate(node, "ShoulderL", arms, -wide)
	_rotate(node, "ShoulderR", arms, wide)
	_rotate(node, "ElbowL", -0.15 * (1.0 - flat))
	_rotate(node, "ElbowR", -0.15 * (1.0 - flat))
	_rotate(node, "HipL", 0.4 * u)
	_rotate(node, "HipR", 0.25 * u)
	_rotate(node, "KneeL", 0.7 * u)
	_rotate(node, "KneeR", 0.5 * u)
	_rotate(node, "Neck", -0.45 * flat)


## How far over the fall goes, short of a right angle: the figure has thickness
## and a face, and at 1.5 rad both were in the grass.
const FALL_PITCH := 1.38


## Brace, bring one knee and then a foot underneath, and rise. The beginning
## matches the prone fall pose; the two legs take different jobs on the way up.
static func _pose_get_up(node: Node3D, yaw: float, u: float) -> void:
	var gather := smoothstep(0.0, 0.45, u)
	var stand := smoothstep(0.45, 1.0, u)
	var down := 1.0 - stand
	var dir: Vector2 = node.get_meta("fall_dir", Vector2(0.0, 1.0))
	if dir.y < 0.0 and absf(dir.y) >= absf(dir.x):
		# Off his back: sits up with his hands behind him, feet drawn in under
		# him, then up.
		_orient(node, yaw, lerpf(-FALL_PITCH, -0.35, gather) * down, 0.0)
		node.position.y -= 0.3 * gather * down
		_rotate(node, "ShoulderL", lerpf(0.3, 1.1, gather) * down, -0.5 * down)
		_rotate(node, "ShoulderR", lerpf(0.3, 1.1, gather) * down, 0.5 * down)
		_rotate(node, "ElbowL", -0.1 * down)
		_rotate(node, "ElbowR", -0.1 * down)
		_rotate(node, "HipL", lerpf(-1.0, -1.6, gather) * down)
		_rotate(node, "HipR", lerpf(-0.7, -1.4, gather) * down)
		_rotate(node, "KneeL", lerpf(1.5, 2.1, gather) * down)
		_rotate(node, "KneeR", lerpf(1.1, 2.0, gather) * down)
		_rotate(node, "Neck", 0.3 * down)
		_lean(node, 0.5 * gather * down)
		return
	var roll := 0.0
	if absf(dir.x) > absf(dir.y):
		# Off his side: rolls onto his front first, then the prone rise.
		roll = -signf(dir.x) * FALL_PITCH * (1.0 - smoothstep(0.0, 0.25, u))
	_orient(node, yaw, lerpf(FALL_PITCH if roll == 0.0 else 0.0, 0.3, gather) * down, roll)
	node.position.y -= 0.24 * gather * down
	_rotate(node, "ShoulderL", lerpf(2.5, -0.9, gather) * down, -0.75 * down)
	_rotate(node, "ShoulderR", lerpf(2.5, -0.6, gather) * down, 0.75 * down)
	_rotate(node, "ElbowL", -0.75 * gather * down)
	_rotate(node, "ElbowR", -0.45 * gather * down)
	_rotate(node, "HipL", lerpf(0.4, -0.8, gather) * down)
	_rotate(node, "HipR", lerpf(0.25, 0.5, gather) * down)
	_rotate(node, "KneeL", lerpf(0.7, 1.2, gather) * down)
	_rotate(node, "KneeR", lerpf(0.5, 1.9, gather) * down)
	_rotate(node, "AnkleL", -0.15 * gather * down)
	_rotate(node, "AnkleR", 0.45 * gather * down)
	_rotate(node, "Neck", -0.45 * down)
	_lean(node, 0.2 * gather * down)


## A ball struck at him that he got in the way of (`Anim.BLOCK`): turned half
## away from it, arms tucked in behind, a leg thrown across, head down and
## away. The ball has already met him; this is the flinch and the recovery.
static func _pose_block(node: Node3D, u: float) -> void:
	var w := 1.0 - smoothstep(0.35, 1.0, u)
	_lean(node, 0.2 * w, 0.0, 0.8 * w)
	_rotate(node, "ShoulderL", 0.7 * w, -0.2 * w)
	_rotate(node, "ShoulderR", 0.7 * w, 0.2 * w)
	_rotate(node, "ElbowL", -1.4 * w)
	_rotate(node, "ElbowR", -1.4 * w)
	_rotate(node, "HipR", -0.7 * w, 0.35 * w)
	_rotate(node, "KneeR", 0.3 * w)
	_rotate(node, "KneeL", 0.35 * w)
	node.position.y -= 0.05 * w
	# Down and turned away: the neck's yaw, not its roll.
	var neck := _joint(node, "Neck")
	if neck != null:
		neck.rotation = Vector3(0.35 * w, 0.5 * w, 0.0)


## Both hands over the head, arched back, then whipped forward over the top.
##
## The reason a throw-in needs its own pose rather than borrowing the kick is
## that the whole act happens above the shoulders, and it is the only thing in
## the match that does. Two hands and a symmetrical arch is what a viewer reads
## as "throw-in" from forty metres away, before they have registered that the
## ball is at the touchline.
##
## Same lesson as the celebration: arms are about as long as
## the head is wide, so straight up is inside the head's silhouette and reads as
## nothing. The wind-up leans them back past vertical and the release carries
## them through to horizontal, which puts the hands outside the head at both ends
## of the arc and gives the whip something to travel across.
static func _pose_throw(node: Node3D, u: float) -> void:
	# Wind-up on a slow ease, release on a fast one: the arms go back over about
	# half a second and come through in a fifth of it.
	var back := smoothstep(0.0, THROW_RELEASE, u)
	var whip := smoothstep(THROW_RELEASE, minf(THROW_RELEASE + 0.2, 1.0), u)
	# Straight up and behind at the top of the wind-up (a shade under PI), through
	# vertical and out to shoulder height in front.
	# 2.5 rad is about fifty degrees back from vertical, which is what puts the
	# hands outside the head rather than inside its silhouette -- the same
	# constraint the celebration ran into, and the reason straight up is wrong for
	# a figure whose head is wider than its arms are long.
	var arms: float = lerpf(0.0, 2.5, back) + lerpf(0.0, 1.95, whip)
	_rotate(node, "ShoulderL", arms, -0.22)
	_rotate(node, "ShoulderR", arms, 0.22)
	# Elbows cocked at the top, straightening through the release. A throw with
	# straight arms all the way is a man surrendering.
	var cocked: float = lerpf(0.0, -0.85, back) * (1.0 - whip)
	_rotate(node, "ElbowL", cocked)
	_rotate(node, "ElbowR", cocked)
	_rotate(node, "Neck", -0.25 * back + 0.3 * whip)
	# Arched back, then folded over the line. This is where most of the power
	# reads from -- the arms are a small part of the silhouette and the torso is
	# most of it.
	_lean(node, -0.34 * back + 0.85 * whip)
	# Both feet stay on the ground, one dragging behind, which is the rule and
	# also what stops it reading as a goal celebration.
	_rotate(node, "HipL", -0.3 * back - 0.1 * whip)
	_rotate(node, "HipR", 0.22 * back + 0.3 * whip)
	_rotate(node, "KneeL", 0.25 * back)
	_rotate(node, "KneeR", 0.4 * back + 0.3 * whip)


## Three celebrations and three kinds of dejection, chosen by the man
## (`variant`, his id) and started a fraction apart, so a side does not hop in
## unison. The parade, which has no man, gets the first.
## The keeper's throw: one arm, overarm, like a bowler. The ball goes back
## over the shoulder with the arm straight, the other arm points where it is
## going, the body turns side-on and steps into it, and the arm comes over the
## top and through. A throw-in's two hands behind the head is the wrong act.
## Timed on the same `THROW_RELEASE` as the throw-in, which is when the sim
## lets it go.
static func _pose_keeper_throw(node: Node3D, u: float) -> void:
	var back := smoothstep(0.0, THROW_RELEASE, u)
	var whip := smoothstep(THROW_RELEASE, minf(THROW_RELEASE + 0.15, 1.0), u)
	var after := smoothstep(THROW_RELEASE + 0.15, 1.0, u)
	# Past vertical behind him at the top, over and down in front after.
	_rotate(node, "ShoulderR", lerpf(0.0, 2.5, back) + lerpf(0.0, 2.3, whip) - 0.6 * after, 0.15)
	_rotate(node, "ElbowR", -0.15)
	_rotate(node, "ShoulderL", -1.4 * back * (1.0 - whip) - 0.3 * whip, -0.2)
	_rotate(node, "ElbowL", -0.2)
	# Side-on for the wind-up, square again through the release.
	_lean(node, -0.2 * back + 0.45 * whip * (1.0 - 0.5 * after), 0.1 * back * (1.0 - whip),
		-0.6 * back * (1.0 - whip) + 0.3 * whip * (1.0 - after))
	_rotate(node, "Neck", -0.15 * back)
	_rotate(node, "HipL", -0.35 * back)
	_rotate(node, "KneeL", 0.2 * back)
	_rotate(node, "HipR", 0.25 * back + 0.2 * whip)
	_rotate(node, "KneeR", 0.3 * back)


static func _pose_celebrate(node: Node3D, t: float) -> void:
	var variant: int = node.get_meta("variant", 0)
	t += float(variant % 5) * 0.37
	match variant % 3:
		1:
			# The fist pump: one arm driven up, the other clenched at the side,
			# on a bouncing stride.
			var pump := 0.5 + 0.5 * sin(t * 9.0)
			_rotate(node, "ShoulderR", lerpf(2.6, 3.4, pump), 0.25)
			_rotate(node, "ElbowR", lerpf(-1.3, -0.2, pump))
			_rotate(node, "ShoulderL", -0.4, -0.35)
			_rotate(node, "ElbowL", -1.6)
			node.position.y = absf(sin(t * 6.0)) * 0.12
			_lean(node, -0.12, 0.08)
			_rotate(node, "Neck", -0.3)
			return
		2:
			# The aeroplane: arms out wide, banking one way and the other.
			var bank := sin(t * 2.5) * 0.3
			_rotate(node, "ShoulderL", 0.2, -1.5)
			_rotate(node, "ShoulderR", 0.2, 1.5)
			_rotate(node, "ElbowL", 0.0)
			_rotate(node, "ElbowR", 0.0)
			_lean(node, 0.15, bank)
			_rotate(node, "Neck", -0.15)
			return
	# Up and *forward*, in a slight V. Two things rule out the obvious pose. The
	# arms reach about 1.7 m and the head tops out at 1.95 m, so straight
	# overhead puts them inside the head's silhouette; and a sideways spread
	# happens across the viewing axis, so from a camera watching play in profile
	# it foreshortens to a stub at the chest. Forward and up is the one direction
	# that clears the head and still reads from the touchline.
	_rotate(node, "ShoulderL", 3.55, -0.4)
	_rotate(node, "ShoulderR", 3.55, 0.4)
	_rotate(node, "ElbowL", 0.15)
	_rotate(node, "ElbowR", 0.15)
	var hop := absf(sin(t * 7.0))
	node.position.y = hop * 0.26
	_rotate(node, "HipL", -0.15 * hop)
	_rotate(node, "HipR", -0.15 * hop)
	_rotate(node, "KneeL", 0.5 * (1.0 - hop))
	_rotate(node, "KneeR", 0.5 * (1.0 - hop))
	_lean(node, -0.18)


static func _pose_dejected(node: Node3D, t: float) -> void:
	var variant: int = node.get_meta("variant", 0)
	t += float(variant % 5) * 0.37
	_rotate(node, "HipL", 0.0)
	_rotate(node, "HipR", 0.0)
	_rotate(node, "KneeL", 0.08)
	_rotate(node, "KneeR", 0.08)
	# Feet flat. The gait runs underneath every pose, so a state that means
	# "stopped" has to put the ankles back or it trudges on its toes.
	_rotate(node, "AnkleL", 0.0)
	_rotate(node, "AnkleR", 0.0)
	node.position.y = 0.0
	match variant % 3:
		1:
			# Crouched on his heels, forearms on his knees, head down. Hands on
			# the head would be the other one, and this figure's arms are about
			# as long as its head is wide: they cannot reach it.
			var sink := smoothstep(0.0, 0.5, t)
			_rotate(node, "HipL", -1.45 * sink, 0.25 * sink)
			_rotate(node, "HipR", -1.45 * sink, -0.25 * sink)
			_rotate(node, "KneeL", 2.3 * sink)
			_rotate(node, "KneeR", 2.3 * sink)
			_rotate(node, "AnkleL", -0.85 * sink)
			_rotate(node, "AnkleR", -0.85 * sink)
			node.position.y = -_leg_length(node) * 0.5 * sink
			_lean(node, 0.55 * sink)
			_rotate(node, "ShoulderL", -0.75 * sink, -0.15)
			_rotate(node, "ShoulderR", -0.75 * sink, 0.15)
			_rotate(node, "ElbowL", -0.5 * sink)
			_rotate(node, "ElbowR", -0.5 * sink)
			_rotate(node, "Neck", 0.5 + sin(t * 1.2) * 0.04)
			return
		2:
			# Hands on hips, staring at the grass.
			for tag in ["L", "R"]:
				var shoulder := _joint(node, "Shoulder" + tag)
				if shoulder != null:
					shoulder.quaternion = hands_on_hips(tag)
			_rotate(node, "ElbowL", -1.7)
			_rotate(node, "ElbowR", -1.7)
			_lean(node, 0.25)
			_rotate(node, "Neck", 0.45)
			return
	_lean(node, 0.42)
	_rotate(node, "Neck", 0.4)
	# Arms hang. Nothing swings, which is the whole point of the pose.
	_rotate(node, "ShoulderL", -0.05 + sin(t * 1.4) * 0.05)
	_rotate(node, "ShoulderR", -0.05 - sin(t * 1.4) * 0.05)
	_rotate(node, "ElbowL", -0.12)
	_rotate(node, "ElbowR", -0.12)


## Hands on knees, heaving. §9.5 wants exhaustion visible in the body before it
## is visible anywhere else, and this is the pose that does it.
static func _pose_exhausted(node: Node3D, t: float) -> void:
	var heave := sin(t * 3.2) * 0.07
	_lean(node, 0.85 + heave)
	_rotate(node, "Neck", -0.45)
	_rotate(node, "ShoulderL", -0.85)
	_rotate(node, "ShoulderR", -0.85)
	_rotate(node, "ElbowL", -0.25)
	_rotate(node, "ElbowR", -0.25)
	_rotate(node, "HipL", -0.2)
	_rotate(node, "HipR", -0.2)
	_rotate(node, "KneeL", 0.4)
	_rotate(node, "KneeR", 0.4)
	_rotate(node, "AnkleL", 0.0)
	_rotate(node, "AnkleR", 0.0)
	node.position.y = -0.02


## The keeper dives to a *world* side — `SimKeeper` picks LEFT or RIGHT from the
## ball's z against his own — so which way the body rolls depends on which way he
## is facing. Resolving it against the facing is what stops the away keeper
## diving over the wrong shoulder.
static func _pose_dive(node: Node3D, yaw: float, u: float, roll: float, gather := 0.0) -> void:
	# How high the ball is where he meets it (`dive_at_y`): a ball at his
	# feet is a collapse, sideways and down; one at the bar is a leap.
	var height: float = node.get_meta("dive_at_y", 1.0)
	var high := smoothstep(0.4, 1.8, height)
	# Down onto the near leg, then off it: the push is the first tenth.
	var load := sin(clampf(u / 0.12, 0.0, 1.0) * PI) * (1.0 - 0.6 * (1.0 - high))
	var launch := smoothstep(0.06, 0.4, u)
	var land := smoothstep(0.55, 0.75, u)
	var angle := lerpf(1.2, 1.45, maxf(land, 1.0 - high)) * launch
	_orient(node, yaw, 0.0, roll * angle)
	var lift := lerpf(0.12, 0.75, high)
	node.position.y += lift * sin(clampf((u - 0.06) / 0.55, 0.0, 1.0) * PI) - 0.12 * load
	# Both arms reach past the head, along the line of the dive, fanned enough to
	# clear its silhouette; with the ball in them, they come in to the chest.
	var reach := lerpf(2.6, 2.3, 1.0 - high)
	# The fan closes as he lands: rolled on his side, the top arm of it pointed
	# at the sky while he lay there (animation study).
	var fan := 0.5 * (1.0 - gather) * (1.0 - land)
	_rotate(node, "ShoulderL", lerpf(reach * launch, -0.7, gather), -fan)
	_rotate(node, "ShoulderR", lerpf(reach * launch, -0.7, gather), fan)
	_rotate(node, "ElbowL", lerpf(0.05, -1.4, gather))
	_rotate(node, "ElbowR", lerpf(0.05, -1.4, gather))
	# The push leg straight behind him, the other drawn up; both bend to land.
	_rotate(node, "HipL", -0.4 * load - 0.1 * launch - 0.5 * land)
	_rotate(node, "HipR", -0.4 * load + 0.25 * launch - 0.3 * land)
	_rotate(node, "KneeL", 0.7 * load + 0.25 * launch + 0.6 * land)
	_rotate(node, "KneeR", 0.7 * load + 0.1 * launch + 0.4 * land)
	_lean(node, 0.25 * load - 0.1 * launch + 0.2 * gather)


## Up off his side after a dive: onto a knee, then up. `r` 0 lying, 1 stood.
## It starts from where `_pose_dive` left him -- arms past his head, or round
## the ball with `gather` -- and brings the arms down under him first: started
## from arms at his sides, the hands jumped a metre in a frame.
static func _pose_dive_recover(node: Node3D, yaw: float, r: float, roll: float, gather := 0.0) -> void:
	var high := smoothstep(0.4, 1.8, float(node.get_meta("dive_at_y", 1.0)))
	var reach := lerpf(2.6, 2.3, 1.0 - high)
	var arms := smoothstep(0.0, 0.35, r)
	var down := 1.0 - smoothstep(0.35, 1.0, r)
	var kneel := smoothstep(0.0, 0.45, r)
	_orient(node, yaw, 0.2 * kneel * down, roll * 1.45 * (1.0 - kneel))
	node.position.y -= 0.35 * kneel * down
	# The legs from the landing (`_pose_dive` at its end) onto the knee.
	_rotate(node, "HipL", lerpf(-0.6, -1.2 * down, kneel))
	_rotate(node, "KneeL", lerpf(0.85, 1.4 * down, kneel))
	_rotate(node, "HipR", lerpf(-0.05, 0.3 * down, kneel))
	_rotate(node, "KneeR", lerpf(0.5, 1.9 * down, kneel))
	var shoulder := lerpf(reach, -0.7, gather)
	var spread := 0.0
	_rotate(node, "ShoulderL", lerpf(shoulder, -0.6 * down, arms), lerpf(-spread, -0.2 * down, arms))
	_rotate(node, "ShoulderR", lerpf(shoulder, -0.6 * down, arms), lerpf(spread, 0.2 * down, arms))
	var elbow := lerpf(0.05, -1.4, gather)
	_rotate(node, "ElbowL", lerpf(elbow, -1.3 * down, arms))
	_rotate(node, "ElbowR", lerpf(elbow, -1.3 * down, arms))
	_lean(node, lerpf(-0.1 + 0.2 * gather, 0.3 * down, kneel))


## The keeper set: weight forward on bent knees, hands out low and apart, as
## the ball comes within `KEEPER_SET_FAR` of him in play. Over his gait, so he
## shuffles set; the head still follows the ball.
const KEEPER_SET_NEAR := 14.0
const KEEPER_SET_FAR := 32.0


static func pose_keeper_set(node: Node3D, w: float) -> void:
	if w <= 0.0:
		return
	for tag in ["L", "R"]:
		var hip := _joint(node, "Hip" + tag)
		var knee := _joint(node, "Knee" + tag)
		if hip != null:
			hip.rotation.x -= 0.4 * w
		if knee != null:
			knee.rotation.x += 0.7 * w
	node.position.y -= 0.11 * w
	var spine := _joint(node, "Spine")
	if spine != null:
		spine.rotation.x += 0.28 * w
	_blend(node, "ShoulderL", -0.6, -0.45, w)
	_blend(node, "ShoulderR", -0.6, 0.45, w)
	_blend(node, "ElbowL", -0.7, 0.0, w)
	_blend(node, "ElbowR", -0.7, 0.0, w)
	var neck := _joint(node, "Neck")
	if neck != null:
		neck.rotation.x -= 0.2 * w


## The ball is his. Two hands cupped at the chest, walking out with it, head up
## looking for someone.
##
## Held on a clock rather than an arc, because unlike every other keeper pose
## this one lasts seconds rather than tenths, and a frozen figure over that long
## reads as the game having stopped. The sim puts the ball at
## `SimKeeper.HOLD_HEIGHT`, `SimKeeper.HOLD_REACH` in front of him, and these
## angles are solved to put the hands there: upper arms hanging forward and down
## to an elbow tucked at the ribs, forearms up and out to hands that meet at the
## front of the chest. The previous pair (-1.35 / -1.15) reached a hand about
## 0.24 m too high, which with the ball on his own centre line meant hands
## cupping nothing above a ball inside his chest.
static func _pose_keeper_hold(node: Node3D, t: float) -> void:
	_rotate(node, "ShoulderL", -0.63, 0.34)
	_rotate(node, "ShoulderR", -0.63, -0.34)
	_rotate(node, "ElbowL", -1.3)
	_rotate(node, "ElbowR", -1.3)
	# Looking for an option: the head turns one way and back. The only moving
	# part, and it is what says he is thinking rather than frozen. The sim does
	# not scan for a keeper, so this one is the view's. A turn is the neck's
	# yaw; its roll tips the head over.
	var neck := _joint(node, "Neck")
	if neck != null:
		neck.rotation = Vector3(-0.12, sin(t * 1.6) * 0.6, 0.0)
	_lean(node, 0.1)


## Seconds the foot takes to come down on the ball. Short: the sim plays this
## after the touch, so the shape wants to be there almost at once, and anything
## slower reads as him lifting his foot for no reason and finding the ball later.
const HOLD_PLANT_SECONDS := 0.12
## Low starting pose before the contact solver places the sole on the ball.
## Also used by previews without a ball target; keep the boot nearly level.
const HOLD_HIP := -0.40
const HOLD_KNEE := 0.40
const HOLD_ANKLE := 0.0


## The foot on the ball. He has it, he is not going anywhere with it, and he is
## looking for someone to give it to.
##
## Driven by the clock rather than an arc, like the keeper's hold and unlike
## every other outfield pose. A hold is a shape held for as long as the sim says
## so, not a strike with a follow-through: `SimTouch.settle` renews the anim on
## every touch, so back-to-back holds keep one continuous pose rather than
## restarting an arc that would never finish. The only wind-up is the foot coming
## down.
##
## The standing leg does the work — knee bent, weight on it, hips back over it,
## chest up. Both arms come out to balance against a foot that is off the ground.
## The one thing that keeps moving is the head, turned by his scans
## (`pose_scan`) over this pose.
## `foot` is the one on the ball, the foot the settling touch was played with.
static func _pose_hold(node: Node3D, t: float, foot: int) -> void:
	var plant: float = smoothstep(0.0, HOLD_PLANT_SECONDS, t)
	var b := _side(foot)
	var s := _side(SimAttributes.other_foot(foot))
	# Arms go out away from the body; the lateral flips with the side.
	var m: float = -1.0 if foot == SimAttributes.FOOT_LEFT else 1.0

	_rotate(node, "Hip" + b, HOLD_HIP * plant)
	_rotate(node, "Knee" + b, HOLD_KNEE * plant)
	_rotate(node, "Ankle" + b, HOLD_ANKLE * plant)
	# Standing leg: bent under the weight, and the whole figure drops with it.
	_rotate(node, "Hip" + s, 0.1 * plant)
	_rotate(node, "Knee" + s, 0.22 * plant)
	_rotate(node, "Ankle" + s, 0.0)
	node.position.y -= 0.03 * plant

	_rotate(node, "Shoulder" + s, -0.2 * plant, -0.6 * plant * m)
	_rotate(node, "Shoulder" + b, 0.3 * plant, 0.45 * plant * m)
	_rotate(node, "ElbowL", -0.35 * plant)
	_rotate(node, "ElbowR", -0.35 * plant)
	# Sat back over the standing foot, head up over the top of it. Where he
	# looks is the sim's scan (`pose_scan`), not a sway made up here.
	_lean(node, -0.1 * plant)
	_rotate(node, "Neck", -0.12 * plant)


## The claim: from this height of the ball (above a keeper's standing reach)
## the catch is taken in the air, up to `CLAIM_LIFT` off the grass, landed by
## `CLAIM_LAND` of the arc.
const CLAIM_FROM := 2.2
const CLAIM_LIFT := 0.5
const CLAIM_LAND := 0.4


static func _pose_catch(node: Node3D, u: float) -> void:
	var gather := smoothstep(0.0, 0.85, u)
	var height: float = node.get_meta("contact_y", 1.2)
	var low := 1.0 - smoothstep(0.4, 1.1, height)
	var high := smoothstep(1.3, 2.0, height)
	# Off the grass it is a scoop: down to it, knees well bent, chest over the
	# ball, both hands low behind it, and up with it into the chest. Seen in
	# the animation study, the old depth was a man stooping a little.
	var shoulder := lerpf(-1.25 + low * 0.95 - high * 1.0, -0.63, gather)
	var elbow := lerpf(-0.3 + low * 0.15, -1.3, gather)
	# Give through the elbows and knees, then finish in the carrying pose.
	# A catch no longer adds an unrelated upward hop after contact.
	var absorb := sin(u * PI)
	node.position.y -= low * 0.26 * (1.0 - gather) + absorb * 0.045
	_rotate(node, "ShoulderL", shoulder, 0.34 - low * 0.2)
	_rotate(node, "ShoulderR", shoulder, -0.34 + low * 0.2)
	_rotate(node, "ElbowL", elbow)
	_rotate(node, "ElbowR", elbow)
	_lean(node, lerpf(0.18 + low * 0.45, 0.1, gather))
	_rotate(node, "HipL", -low * 0.6 * (1.0 - gather))
	_rotate(node, "HipR", -low * 0.6 * (1.0 - gather))
	_rotate(node, "KneeL", low * 1.05 * (1.0 - gather) + absorb * 0.2)
	_rotate(node, "KneeR", low * 1.05 * (1.0 - gather) + absorb * 0.2)
	# Above his standing reach it is a claim: he goes up for it, the near knee
	# driven up in front of him, both hands over his head at the touch, and
	# brings it down to his chest as he lands.
	var claim := smoothstep(CLAIM_FROM, CLAIM_FROM + 0.3, height)
	if claim > 0.0:
		var air: float = 1.0 - pow(clampf(u / CLAIM_LAND, 0.0, 1.0), 2.0)
		node.position.y += clampf(height - CLAIM_FROM, 0.0, CLAIM_LIFT) * air
		var up := claim * (1.0 - smoothstep(0.1, 0.6, u))
		_rotate(node, "ShoulderL", lerpf(shoulder, -2.9, up), lerpf(0.34, 0.15, up))
		_rotate(node, "ShoulderR", lerpf(shoulder, -2.9, up), lerpf(-0.34, -0.15, up))
		_rotate(node, "ElbowL", lerpf(elbow, -0.2, up))
		_rotate(node, "ElbowR", lerpf(elbow, -0.2, up))
		_rotate(node, "HipL", -1.1 * claim * air)
		_rotate(node, "KneeL", 1.5 * claim * air)
		_rotate(node, "KneeR", 0.2 * claim * air)
		_pose_landing(node, u)


# --- Pose primitives ---------------------------------------------------------


## The clock the pose layer runs on, in seconds. Continuous unless `--step-fps`
## asked for stepping. Read the interpolated simulation tick so slowing or
## pausing playback also slows or pauses the gait and every one-shot pose.
func _anim_clock() -> float:
	if _pose_sheet:
		return _quantise(_elapsed)
	return _quantise(lerpf(float(_prev.tick), float(_curr.tick), _alpha) * SimConsts.DT)


func _quantise(t: float) -> float:
	if _step_fps <= 0.0:
		return t
	return floorf(t * _step_fps) / _step_fps


## A player's facing, interpolated between the two most recent snapshots.
##
## The sim publishes it once a tick and the view draws several times a tick, so
## reading the newest snapshot directly makes the yaw of every figure — and with
## it the direction its legs swing in — advance in sixtieths while its position
## slides smoothly between them. It is the same interpolation the position gets,
## on the shortest way round the circle.
func _facing(index: int) -> float:
	return lerp_angle(_prev.player_facing[index], _curr.player_facing[index], _alpha)


## Likewise velocity, which sets how hard the gait works. Interpolated for the
## same reason: it is read every frame and written every tick.
func _velocity(index: int) -> Vector3:
	return _prev.player_vel[index].lerp(_curr.player_vel[index], _alpha)


## Seconds since this player's current anim began. Presentation times it; the
## snapshot carries the state, not the clock.
func _anim_phase(node: Node3D, anim: int) -> float:
	var clock := _anim_clock()
	if int(node.get_meta("anim", -1)) != anim:
		node.set_meta("anim", anim)
		node.set_meta("anim_started", clock)
		# Where the ball was when the act began, which for a one-shot is where it
		# was struck. The header is the pose that needs it: how far a man has to
		# leave the ground is the difference between the ball's height and his own
		# head's, and it is the difference between a leap at a cross and a nod at
		# one that was already on his forehead.
		node.set_meta("contact_y", _curr.ball_pos.y)
	return maxf(clock - float(node.get_meta("anim_started", clock)), 0.0)


## Swings a joint: `angle` about its own pitch axis, `lateral` away from the body.
##
## Always writes the whole rotation, never one component. `rotation.x = a` is a
## read-modify-write, and Godot returns Euler angles decomposed back out of the
## basis with the pitch folded into [-90°, 90°]. Any angle past that comes back
## as a different triple — arms raised overhead read back as (0.29, π, π) — so
## the *next* component write builds a wholly different orientation from it. The
## symptom was a goal celebrated with the arms hanging down.
static func _rotate(node: Node3D, joint: String, angle: float, lateral := 0.0) -> void:
	var j := _joint(node, joint)
	if j != null:
		j.rotation = Vector3(angle, 0.0, lateral)


## Swings a joint part of the way from where the gait left it: `w` 1 is
## `_rotate`, 0 leaves the gait. The read-back is safe here because the gait's
## angles are small; a pose past a right angle must not be blended from.
static func _blend(node: Node3D, joint: String, angle: float, lateral: float, w: float) -> void:
	var j := _joint(node, joint)
	if j == null:
		return
	if w >= 1.0:
		j.rotation = Vector3(angle, 0.0, lateral)
		return
	var cur := j.rotation
	j.rotation = Vector3(lerpf(cur.x, angle, w), 0.0, lerpf(cur.z, lateral, w))


## Hip opening needs all three axes. Blend the rotation as a whole so its
## yaw survives the leg swing and does not depend on Euler decomposition.
static func _blend_rotation(node: Node3D, joint: String, rotation: Vector3, w: float) -> void:
	var j := _joint(node, joint)
	if j != null:
		j.quaternion = j.quaternion.slerp(Quaternion.from_euler(rotation), w)


## Pitches the torso. Positive is forward, over the ball. `twist` turns the
## torso on the hips, positive toward the figure's left.
static func _lean(node: Node3D, angle: float, bank := 0.0, twist := 0.0) -> void:
	var spine := _joint(node, "Spine")
	if spine != null:
		spine.rotation = Vector3(angle, twist, bank)


## `_lean`, part of the way from where the gait left the torso.
static func _blend_lean(node: Node3D, angle: float, bank: float, twist: float, w: float) -> void:
	var spine := _joint(node, "Spine")
	if spine == null:
		return
	if w >= 1.0:
		spine.rotation = Vector3(angle, twist, bank)
		return
	var cur := spine.rotation
	spine.rotation = Vector3(lerpf(cur.x, angle, w), lerpf(cur.y, twist, w), lerpf(cur.z, bank, w))


## The whole figure's orientation, yaw included, for the same reason.
static func _orient(node: Node3D, yaw: float, pitch: float, roll: float) -> void:
	node.rotation = Vector3(pitch, yaw, roll)


## Two drawn heads do not go through each other.
##
## The sim keeps two men `SimConsts.PLAYER_SEPARATION` apart at the feet, and
## two of these heads standing straight fit inside that. It is the lean -- into
## a run, over a kick, up for a ball -- that carries a head as much as a third
## of a metre past the feet, and two men leaning towards each other met head
## through head. So once every man is posed, a pair whose heads cross stand up
## out of their lean together, the torso and the neck, just far enough that the
## heads touch. The head is each man's own as drawn (`head_ball`), so this
## follows the model as it changes.
##
## A man whose lean is the point keeps it: one heading the ball or taking it on
## his chest, a keeper at a catch, and a man on the turf, where there is no
## standing up. Against one of those the other gives all the way. Only the
## pitch and the bank give: the twist turns about the spine and carries the
## head nowhere.
const HEADS_NEAR := 1.2
const HEAD_GIVE_STEPS := 7
const HEAD_GIVE_SWEEPS := 3
const HEAD_KEEPS := [
	SimConsts.Anim.HEADER, SimConsts.Anim.CHEST, SimConsts.Anim.KEEPER_CATCH,
	SimConsts.Anim.KEEPER_SPREAD, SimConsts.Anim.DIVE_LEFT, SimConsts.Anim.DIVE_RIGHT,
	SimConsts.Anim.PUNCH, SimConsts.Anim.SLIDE, SimConsts.Anim.FALL, SimConsts.Anim.GET_UP,
]
const HEAD_GIVE_JOINTS := ["Spine", "Neck"]


func _heads_give_way() -> void:
	# A man who leans away from one head can lean into another's in a crowd,
	# so the pairs are gone over again while any still cross.
	for sweep in HEAD_GIVE_SWEEPS:
		if not _heads_sweep():
			return


## One pass over the pairs; true if any pair crossed.
func _heads_sweep() -> bool:
	var crossed := false
	var n := mini(_players.size(), _curr.player_count)
	for a in n:
		if _curr.player_on_pitch[a] == 0:
			continue
		var na: Node3D = _players[a]
		for b in range(a + 1, n):
			if _curr.player_on_pitch[b] == 0:
				continue
			var nb: Node3D = _players[b]
			if SimConsts.horizontal_length(na.position - nb.position) > HEADS_NEAR:
				continue
			if heads_apart(na, nb) >= 0.0:
				continue
			crossed = true
			var giving: Array[Node3D] = []
			if not HEAD_KEEPS.has(_curr.player_anim[a]):
				giving.append(na)
			if not HEAD_KEEPS.has(_curr.player_anim[b]):
				giving.append(nb)
			if not giving.is_empty():
				_give_way(giving, na, nb)
	return crossed


## Straightens `giving` by the one share that leaves `a`'s and `b`'s heads
## touching: the most of the lean that still clears, found by halving. Where
## standing straight does not clear -- the man he meets keeps a lean that
## carries his head over the other's feet, a header won over him -- he leans
## away from that head, as little as clears it and at most `HEAD_GIVE_AWAY`.
const HEAD_GIVE_AWAY := 0.4
static func _give_way(giving: Array[Node3D], a: Node3D, b: Node3D) -> void:
	var posed := []
	for node in giving:
		var rotations := []
		for name in HEAD_GIVE_JOINTS:
			var joint := _joint(node, name)
			rotations.append(joint.rotation if joint != null else Vector3.ZERO)
		posed.append(rotations)
	_keep_lean(giving, posed, 0.0)
	if heads_apart(a, b) < 0.0:
		_lean_away(giving, posed, a, b)
		return
	var clear := 0.0
	var crossed := 1.0
	for step in HEAD_GIVE_STEPS:
		var share := (clear + crossed) * 0.5
		_keep_lean(giving, posed, share)
		if heads_apart(a, b) >= 0.0:
			clear = share
		else:
			crossed = share
	_keep_lean(giving, posed, clear)


static func _keep_lean(giving: Array[Node3D], posed: Array, share: float) -> void:
	for k in giving.size():
		for j in HEAD_GIVE_JOINTS.size():
			var joint := _joint(giving[k], HEAD_GIVE_JOINTS[j])
			if joint == null:
				continue
			var was: Vector3 = posed[k][j]
			joint.rotation = Vector3(was.x * share, was.y, was.z * share)


## From upright, each of `giving` tips away from the other man's head, along
## the line between the two in his own frame: forward is +z and a pitch, as in
## `head_lean_to`, and to his left a bank.
static func _lean_away(giving: Array[Node3D], posed: Array, a: Node3D, b: Node3D) -> void:
	var ways := []
	for node in giving:
		var other := b if node == a else a
		var off := (head_ball(node)[0] as Vector3) - (head_ball(other)[0] as Vector3)
		var local := node.global_transform.basis.inverse() * Vector3(off.x, 0.0, off.z)
		var flat := Vector2(local.x, local.z)
		ways.append(flat.normalized() if flat.length() > 1e-4 else Vector2(0.0, -1.0))
	var crossed := 0.0
	var clear := HEAD_GIVE_AWAY
	for step in HEAD_GIVE_STEPS:
		var angle := (crossed + clear) * 0.5
		_tip(giving, posed, ways, angle)
		if heads_apart(a, b) >= 0.0:
			clear = angle
		else:
			crossed = angle
	_tip(giving, posed, ways, clear)


static func _tip(giving: Array[Node3D], posed: Array, ways: Array, angle: float) -> void:
	for k in giving.size():
		var way: Vector2 = ways[k]
		var spine := _joint(giving[k], "Spine")
		if spine != null:
			spine.rotation = Vector3(angle * way.y, (posed[k][0] as Vector3).y, -angle * way.x)


## How far apart two drawn heads are, surface to surface: negative is through
## each other.
static func heads_apart(a: Node3D, b: Node3D) -> float:
	var ha := head_ball(a)
	var hb := head_ball(b)
	if ha.is_empty() or hb.is_empty():
		return INF
	return (ha[0] as Vector3).distance_to(hb[0]) - float(ha[1]) - float(hb[1])


## A man's head as a ball, as drawn this frame: `[centre, radius]`, or empty
## for a figure without one. The skull and the hair on it, boxed in the head's
## own space and the box's middle and mean half width and depth taken; the
## nose, the ears and a swinging tail are left out, being small or soft. The
## box is the built figure's and is read once.
static func head_ball(node: Node3D) -> Array:
	var cache: Dictionary = node.get_meta("joints", {})
	if cache.is_empty():
		node.set_meta("joints", cache)
	if not cache.has("head ball"):
		cache["head ball"] = _head_box(node)
	var found: Array = cache["head ball"]
	if found.is_empty():
		return []
	var head := found[0] as Node3D
	var box: AABB = found[1]
	var xf := head.global_transform
	var r := 0.25 * (box.size.x * xf.basis.x.length() + box.size.z * xf.basis.z.length())
	return [xf * box.get_center(), r]


static func _head_box(node: Node3D) -> Array:
	var head := node.find_child("Head", true, false) as Node3D
	if head == null:
		return []
	# The primitive figure's head is the sphere itself.
	if head is MeshInstance3D and (head as MeshInstance3D).mesh != null:
		return [head, (head as MeshInstance3D).get_aabb()]
	var box := AABB()
	var any := false
	for child in head.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null or not mesh.visible or mesh.mesh == null:
			continue
		var n := String(mesh.name)
		if n.to_lower() != "skull" and not n.begins_with("Hair") and not n.begins_with("Band"):
			continue
		var part := mesh.transform * mesh.get_aabb()
		box = part if not any else box.merge(part)
		any = true
	return [head, box] if any else []


## Joint lookups are cached per player. `find_child` walks the subtree, and at
## twenty-two players and a dozen joints a frame that is a search per joint per
## frame for a hierarchy that never changes.
static func _joint(node: Node3D, joint: String) -> Node3D:
	var cache: Dictionary = node.get_meta("joints", {})
	if cache.is_empty():
		node.set_meta("joints", cache)
	if not cache.has(joint):
		cache[joint] = node.find_child(joint, true, false) as Node3D
	return cache[joint]


## Where a player's spine sits when standing, cached off the node so the bob
## does not accumulate.
static func _spine_base(node: Node3D) -> float:
	if not node.has_meta("spine_y"):
		# **`_joint`, not `get_node_or_null`.** A direct-child lookup finds the
		# procedural figure's spine and misses a built model's, and the miss is
		# silent: it falls back to zero, which is a plausible height for a node
		# to sit at. Every man in the match then had his torso planted on his
		# hips and no legs to speak of, while the parade -- which caches this
		# meta from its own stand pose first -- looked perfectly correct.
		var spine := _joint(node, "Spine")
		node.set_meta("spine_y", spine.position.y if spine != null else 0.0)
	return node.get_meta("spine_y")


## How sharply this player is turning, measured over a stepped frame and
## smoothed. Presentation derives it; the sim is not asked.
##
## This was the change in facing between the two most recent snapshots, times
## twelve. One tick is a sixtieth of a second, and over that window facing is
## almost all noise: a player holding shape drifts at a couple of centimetres a
## second and his heading is whatever the separation forces last nudged his
## velocity to. Measured, the direction of that per-tick change reversed about
## twenty-five times a second and the twelvefold gain drove it into its own
## clamp, so the torso banked its full fourteen degrees back and forth at 25 Hz.
##
## The head sits nearly a metre above the spine pivot and the legs sit at it, so
## a bank is almost entirely a sideways swing of the head: that vibration is why
## the heads twitched. It was also the one part of the pose still running at
## frame rate while everything around it stepped at ten.
##
## Two changes. The baseline is a tenth of a second rather than a tick, which is
## six times the window and averages the noise out instead of amplifying it, and
## what is left is smoothed toward over the following frames. A real turn is
## sustained for a good fraction of a second and survives both.
##
## Both of those used to be counted in stepped frames, which is exactly the trap
## the smooth clock sets: at sixty frames a second the same code would measure
## facing over a sixtieth again — the original bug — and smooth six times as
## fast. So the window is a duration, held open across as many frames as it
## takes, and the smoothing is a time constant rather than a per-frame fraction.
## At a tenth of a second the two are what they always were.
const TURN_SATURATION := 5.0
const TURN_WINDOW := 0.1
const TURN_SMOOTHING_TAU := 0.2


func _turn_rate(node: Node3D, index: int, clock: float) -> float:
	var facing: float = _curr.player_facing[index]
	var previous: float = node.get_meta("turn_smooth_clock", clock)
	if not node.has_meta("turn_facing") or clock < previous or clock - previous > 0.25:
		node.set_meta("turn_facing", facing)
		node.set_meta("turn_clock", clock)
		node.set_meta("turn_smooth_clock", clock)
		node.set_meta("turn_measured", 0.0)
		node.set_meta("turn_rate", 0.0)
		return 0.0
	var window: float = clock - float(node.get_meta("turn_clock"))
	if window >= TURN_WINDOW:
		var rate: float = wrapf(facing - float(node.get_meta("turn_facing")), -PI, PI) / window
		node.set_meta("turn_measured", rate / TURN_SATURATION)
		node.set_meta("turn_facing", facing)
		node.set_meta("turn_clock", clock)
	var smoothed: float = node.get_meta("turn_rate")
	var dt: float = clock - float(node.get_meta("turn_smooth_clock"))
	if dt > 0.0:
		node.set_meta("turn_smooth_clock", clock)
		var toward: float = node.get_meta("turn_measured")
		smoothed = lerpf(smoothed, toward, 1.0 - exp(-dt / TURN_SMOOTHING_TAU))
		node.set_meta("turn_rate", smoothed)
	return smoothed


func _bob_crowd() -> void:
	if _crowd == null:
		return
	var home: Array = _crowd.get_meta("home") as Array
	var phases := _crowd.get_meta("phases") as PackedFloat32Array
	var mm: MultiMesh = _crowd.multimesh
	for i in mm.instance_count:
		var bob := sin(_elapsed * 2.4 + phases[i]) * 0.16
		mm.set_instance_transform(i, Transform3D(Basis(), home[i] + Vector3(0.0, bob, 0.0)))


## One frame of camerawork: pan toward the ball.
func _work_camera(ball_pos: Vector3, sim_dt: float) -> void:
	# The replay's camera stands behind the goal and follows the ball in.
	if _replay.playing:
		_pan_to(ball_pos, sim_dt)
		_camera.look_at(_camera_aim, Vector3.UP)
		_camera.fov = REPLAY_FOV
		return
	if not _study and not _hold_aim.is_finite():
		_pan_to(ball_pos, sim_dt)
	_apply_camera()


## Stands the camera on the halfway line, off the near touchline, already framed
## on the ball. Called once a match and after a seek: panning in from wherever
## it was last pointed would spend the first second looking at the wrong part of
## the pitch.
func _place_camera() -> void:
	_camera_aim = _study_aim if _study else _aim_for(_curr.ball_pos)
	if _hold_aim.is_finite():
		_camera_aim = _hold_aim
	var elevation := deg_to_rad(_elevation_deg)
	_camera.position = Vector3(0.0, _range * sin(elevation), _range * cos(elevation))
	if _study or _hold_aim.is_finite():
		_camera.position += _camera_aim


## Chases the aim point toward the ball with a time constant rather than
## following it exactly, which is the whole difference between a camera and a
## cursor: the shot trails a fast ball and settles behind it. Framed as a decay
## over the elapsed time, so the lag is the same however many frames a second the
## view is drawing at.
func _pan_to(ball_pos: Vector3, sim_dt: float) -> void:
	_camera_aim = _camera_aim.lerp(_aim_for(ball_pos), 1.0 - exp(-sim_dt / CAMERA_PAN_TAU))


## How far up the far half of the pitch the tilt will follow the ball before it
## stops and lets play climb the frame instead.
##
## The two directions of tilt are not symmetric, because the stadium is not.
## Tilting *towards* the viewer only ever brings in more grass and then the top
## rows of the near stand, which frame the shot; tilting away runs out of pitch,
## then out of crowd, and puts a band of empty backdrop across the top of the
## frame. Seventeen metres is where the top edge of the frame still lands inside
## the far stand at this elevation and range, so the sky never gets in.
##
## Stopping the tilt is also what an operator does with a ball played into the
## far corner: the camera holds and lets it run into the top of frame rather than
## chasing it up and losing the horizon.
const CAMERA_TILT_LIMIT := 17.0
## The same idea along the pitch, and a much looser one. It was thirty-eight,
## which held the goal at the edge of frame with the wide lens; with the lens
## tightening into the box that stop left a ball near the goal line pinned at
## the edge of the picture, the camera visibly unable to follow. Forty-six lets
## the pan run to the six-yard box and stops only short of the corner flag, so
## the stand behind the goal never takes more than the end of the frame.
const CAMERA_PAN_LIMIT := 46.0


## The point on the grass the camera tries to hold, which is the ball flattened
## onto the pitch and kept inside the part of it worth looking at. Flattened,
## because tracking a lofted ball in three dimensions tips the camera up into the
## empty sky above the far stand every time one is cleared. Kept inside, because
## a throw-in is taken from off the pitch and a corner from the very corner of
## it, and neither is a reason to swing the shot out over the crowd.
func _aim_for(ball_pos: Vector3) -> Vector3:
	return Vector3(
		clampf(ball_pos.x, -CAMERA_PAN_LIMIT, CAMERA_PAN_LIMIT),
		0.0,
		clampf(ball_pos.z, -CAMERA_TILT_LIMIT, _pitch.half_width),
	)


## Points the camera at the aim point and zooms it so that CAMERA_FRAME_WIDTH
## metres span the frame *there* — or would, at CAMERA_ZOOM_FOLLOW of one; the
## range the lens is solved for is blended between the range to the aim point
## and the range to the centre spot. Godot's `fov` is vertical, so the aspect
## ratio comes into it — and because the fit is redone every frame, a resize or
## a jump to full screen is already handled.
func _apply_camera() -> void:
	_camera.look_at(_camera_aim, Vector3.UP)
	var held := _study or _hold_aim.is_finite()
	if not held:
		_camera.rotate_object_local(Vector3.RIGHT, -deg_to_rad(CAMERA_TILT_DOWN_DEG))
	var size := get_viewport().get_visible_rect().size
	var aspect: float = size.x / size.y if size.y > 0.0 else 16.0 / 9.0
	var box_edge := _pitch.half_length - _pitch.penalty_depth
	var into_box := clampf(
		(absf(_camera_aim.x) - (box_edge - CAMERA_BOX_ZOOM_RUN_IN)) / CAMERA_BOX_ZOOM_RUN_IN,
		0.0, 1.0
	)
	var vertical := _frame_width * lerpf(1.0, CAMERA_BOX_ZOOM, smoothstep(0.0, 1.0, into_box)) / aspect
	var range_to_aim := maxf(_camera.position.distance_to(_camera_aim), 1.0)
	var range_to_centre := maxf(_camera.position.length(), 1.0)
	var solved_range := lerpf(range_to_centre, range_to_aim, CAMERA_ZOOM_FOLLOW)
	if held:
		vertical = _frame_width / aspect
		solved_range = range_to_aim
	var fov := rad_to_deg(2.0 * atan(vertical * 0.5 / solved_range))
	_camera.fov = clampf(fov, CAMERA_FOV_MIN, CAMERA_FOV_MAX)


func _unhandled_input(event: InputEvent) -> void:
	# The note being typed has the keys.
	if _note_edit != null and _note_edit.visible:
		return
	# Any key or click during a replay is the way back to the live match, and
	# does nothing else.
	if _replay.playing and event.is_pressed() and not event.is_echo() \
			and (event is InputEventKey or event is InputEventMouseButton):
		_end_replay()
		get_viewport().set_input_as_handled()
		return
	if _debug and event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		if click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			_pin_at(click.position)
		return
	if not (event is InputEventKey) or not event.pressed:
		return
	if _animation_study and _animation_study_key((event as InputEventKey).keycode):
		return
	# A held key repeats for the transport alone. Scrubbing back through a move a
	# sample at a time is otherwise a press per twentieth of a second, and every
	# other key here does something that should happen once.
	if event.echo and not (_debug and (event as InputEventKey).keycode in STEP_KEYS):
		return
	if _debug and _debug_key(event as InputEventKey):
		return
	match (event as InputEventKey).keycode:
		KEY_BRACKETLEFT:
			_set_speed(_speed_step - 1)
		KEY_BRACKETRIGHT:
			_set_speed(_speed_step + 1)
		KEY_PERIOD:
			_step_forward(STEP_SAMPLES)
		KEY_SPACE:
			_paused = not _paused
		KEY_1:
			_speed = 1.0
		KEY_2:
			_speed = 2.0
		KEY_3:
			_speed = 8.0
		# The next match and this one again. Both work at any point, but full time
		# is where they are wanted: the board asks for them there.
		KEY_N:
			if _scenario_cycle:
				_advance_scenario()
				_go_to_match(match_seed + 1)
			else:
				_go_to_match(match_seed + 1, _quality_step + 1)
		KEY_R:
			_go_to_match(match_seed)
		KEY_F11, KEY_F:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(
				DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN
			)
		KEY_F1:
			_toggle_debug()
		KEY_ESCAPE:
			get_tree().quit()


## Brings the overlay up in a match that was not started with `--debug`, which is
## every match anybody actually watches: the main scene is this one.
##
## It is built the first time it is asked for rather than at start-up, so a
## normal match pays nothing for it — no nodes, and the sink in the sim off. What
## it cannot do is un-compress the clock: `clock_rate` is baked into the match
## when it is built, so a main-scene match opened this way is being read at 30x
## and says so.
func _toggle_debug() -> void:
	# The sink is a `sim/` static, flipped below; the thread may not be ticking
	# through it when it is.
	_feed.stop()
	if _overlay == null:
		_debug = true
		_build_debug()
		return
	_debug = not _debug
	_leave_scrub()
	_overlay.visible = _debug
	_debug_world.visible = _debug
	_show_name_tags(_debug and _debug_world.layer_on(MatchDebugWorld.L_NAMES))
	SimDebug.enabled = _debug
	if _debug:
		_attach_tap()
	else:
		SimDebug.reset()
		_tap = null
		_feed.tap = null


## The debug keys, which take precedence over the ordinary ones while `--debug`
## is on: the digits are the seven annotation layers there, and speed moves to
## the bracket keys and a ladder that reaches 0.1x.
func _debug_key(key: InputEventKey) -> bool:
	match key.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7:
			_debug_world.toggle(MatchDebugWorld.LAYER_KEYS[key.keycode - KEY_1])
		KEY_BRACKETLEFT:
			_set_speed(_speed_step - 1)
		KEY_BRACKETRIGHT:
			_set_speed(_speed_step + 1)
		# `.` and `,` move a sample; shifted — `>` and `<` on the same two keys —
		# they move ten, which is half a second. The keycode is the key's own
		# label whatever the shift does to it, so both are read off `shift_pressed`
		# rather than off a second keycode.
		KEY_PERIOD, KEY_GREATER:
			_step_forward(STEP_BIG_SAMPLES if key.shift_pressed else STEP_SAMPLES)
		KEY_COMMA, KEY_LESS:
			_step_back(STEP_BIG_SAMPLES if key.shift_pressed else STEP_SAMPLES)
		# Only ever pressed with the picture stepped back, and it does nothing
		# otherwise: this is the way out of the recording that is not "give up and
		# go back to now".
		KEY_ENTER, KEY_KP_ENTER:
			_play_from_here()
		KEY_M:
			_ask_note()
		KEY_TAB:
			_overlay.visible = not _overlay.visible
		KEY_SPACE:
			_leave_scrub()
			_paused = not _paused
		_:
			return false
	return true
