class_name ToolBoard
extends RefCounted
## Top-down contact sheets of a stretch of play, as a PNG: one frame per
## snapshot, the watched side (team 0) in blue (lighter on the ball), the other
## in red, keepers darker, the ball white with a yellow line to where a pass in
## flight is going, and each man's last second as a trail. Frames are
## `snapshot` dictionaries.

const PX := 9.0  # pixels a metre
const COLS := 4


static func snapshot(ctx: SimContext, target: int) -> Dictionary:
	var pos := PackedVector3Array()
	for p in ctx.players:
		pos.append(p.pos if p.on_pitch else Vector3(INF, 0, INF))
	return {"tick": ctx.tick_index, "pos": pos, "ball": ctx.ball.pos, "target": target,
		"holder": ctx.possession_player, "dir": ctx.pitch.attack_dir(0)}


## The window drawn, in the watched side's frame (it attacks +x): centre and
## half-extent in metres. The whole pitch unless a drill narrows it.
static var view_center := Vector2.ZERO
static var view_half := Vector2(52.5, 34.0)
static var px := 9.0


static func sheet(ctx: SimContext, frames: Array, path: String) -> void:
	if frames.size() > 24:
		frames = frames.slice(frames.size() - 24)
	var pw := int(view_half.x * 2.0 * px)
	var ph := int(view_half.y * 2.0 * px)
	var rows := int(ceil(float(frames.size()) / COLS))
	var img := Image.create(COLS * (pw + 8), rows * (ph + 8), false, Image.FORMAT_RGB8)
	img.fill(Color(0.1, 0.1, 0.1))
	for fi in frames.size():
		var ox := (fi % COLS) * (pw + 8) + 4
		var oy := (fi / COLS) * (ph + 8) + 4
		_draw_frame(ctx, img, frames, fi, ox, oy, pw, ph)
	img.save_png(path)


static func _to_px(_ctx: SimContext, p: Vector3, dir: float, ox: int, oy: int) -> Vector2i:
	# The watched side attacks to the right in every frame.
	return Vector2i(ox + int((p.x * dir - view_center.x + view_half.x) * px),
		oy + int((p.z * dir - view_center.y + view_half.y) * px))


## A pitch line between two points in the watched side's frame.
static func _mark(ctx: SimContext, img: Image, a: Vector2, b: Vector2, ox: int, oy: int, pw: int, ph: int) -> void:
	var pa := _to_px(ctx, Vector3(a.x, 0, a.y), 1.0, ox, oy)
	var pb := _to_px(ctx, Vector3(b.x, 0, b.y), 1.0, ox, oy)
	var n := maxi(absi(pb.x - pa.x), absi(pb.y - pa.y))
	for t in n + 1:
		var x := int(lerpf(pa.x, pb.x, float(t) / maxf(n, 1)))
		var y := int(lerpf(pa.y, pb.y, float(t) / maxf(n, 1)))
		if x >= ox and y >= oy and x < ox + pw and y < oy + ph:
			img.set_pixel(x, y, Color(0.85, 0.9, 0.85))


static func _dot(img: Image, c: Vector2i, r: int, col: Color) -> void:
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			if dx * dx + dy * dy <= r * r:
				var x := c.x + dx
				var y := c.y + dy
				if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
					img.set_pixel(x, y, col)


static func _line(img: Image, a: Vector2i, b: Vector2i, col: Color) -> void:
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in n + 1:
		var t := float(i) / maxf(n, 1)
		var x := int(lerpf(a.x, b.x, t))
		var y := int(lerpf(a.y, b.y, t))
		if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
			img.set_pixel(x, y, col)


static func _draw_frame(ctx: SimContext, img: Image, frames: Array, fi: int, ox: int, oy: int, pw: int, ph: int) -> void:
	var f: Dictionary = frames[fi]
	var dir: float = f["dir"]
	img.fill_rect(Rect2i(ox, oy, pw, ph), Color(0.16, 0.42, 0.18))
	var hl := ctx.pitch.half_length
	var hw := ctx.pitch.half_width
	for line in [[Vector2(-hl, -hw), Vector2(hl, -hw)], [Vector2(-hl, hw), Vector2(hl, hw)],
			[Vector2(-hl, -hw), Vector2(-hl, hw)], [Vector2(hl, -hw), Vector2(hl, hw)],
			[Vector2(0, -hw), Vector2(0, hw)]]:
		_mark(ctx, img, line[0], line[1], ox, oy, pw, ph)
	for side in [-1.0, 1.0]:
		var gx: float = side * hl
		var bx: float = side * (hl - 16.5)
		_mark(ctx, img, Vector2(gx, -20.15), Vector2(bx, -20.15), ox, oy, pw, ph)
		_mark(ctx, img, Vector2(gx, 20.15), Vector2(bx, 20.15), ox, oy, pw, ph)
		_mark(ctx, img, Vector2(bx, -20.15), Vector2(bx, 20.15), ox, oy, pw, ph)
	# A 5 m grid, faint, for reading distances in a drill.
	if view_half.x < 30.0:
		var g := 5.0
		var x0 := floorf((view_center.x - view_half.x) / g) * g
		while x0 <= view_center.x + view_half.x:
			var a := _to_px(ctx, Vector3(x0, 0, 0), 1.0, ox, oy).x
			if a >= ox and a < ox + pw:
				for y in range(oy, oy + ph, 3):
					img.set_pixel(a, y, Color(0.22, 0.5, 0.24))
			x0 += g
	var pos: PackedVector3Array = f["pos"]
	# Trails over the last second, unless the frames are not consecutive.
	for back in range(1, 1 if f.has("station") or f.has("no_trail") else 3):
		if fi - back < 0:
			break
		var prev: PackedVector3Array = frames[fi - back]["pos"]
		for i in pos.size():
			if is_inf(pos[i].x) or is_inf(prev[i].x):
				continue
			var team := ctx.players[i].team
			var tc := Color(0.45, 0.6, 1.0) if team == 0 else Color(1.0, 0.5, 0.45)
			_line(img, _to_px(ctx, prev[i], dir, ox, oy), _to_px(ctx, pos[i], dir, ox, oy), tc.darkened(0.3))
	# Where each man was sent (`station`): a grey line and cross; the man he
	# marks (`mark`): an orange line.
	if f.has("station"):
		var st: PackedVector3Array = f["station"]
		var mk: PackedInt32Array = f["mark"]
		for i in st.size():
			if is_inf(st[i].x) or is_inf(pos[i].x):
				continue
			var at := _to_px(ctx, pos[i], dir, ox, oy)
			var to := _to_px(ctx, st[i], dir, ox, oy)
			_line(img, at, to, Color(0.8, 0.8, 0.8))
			_line(img, to + Vector2i(-3, -3), to + Vector2i(3, 3), Color(0.9, 0.9, 0.9))
			_line(img, to + Vector2i(-3, 3), to + Vector2i(3, -3), Color(0.9, 0.9, 0.9))
			if mk[i] >= 0 and not is_inf(pos[mk[i]].x):
				_line(img, at, _to_px(ctx, pos[mk[i]], dir, ox, oy), Color(1.0, 0.6, 0.1))
	var ball: Vector3 = f["ball"]
	var tg := int(f["target"])
	if tg >= 0 and not is_inf(pos[tg].x):
		_line(img, _to_px(ctx, ball, dir, ox, oy), _to_px(ctx, pos[tg], dir, ox, oy), Color(1, 0.9, 0.2))
	for i in pos.size():
		if is_inf(pos[i].x):
			continue
		var p := ctx.players[i]
		var col := Color(0.25, 0.45, 1.0) if p.team == 0 else Color(0.95, 0.25, 0.2)
		if p.is_keeper:
			col = col.darkened(0.5)
		if i == int(f["holder"]):
			col = col.lightened(0.55)
		_dot(img, _to_px(ctx, pos[i], dir, ox, oy), 4, col)
	var bc := _to_px(ctx, ball, dir, ox, oy)
	_dot(img, bc, 2 + int(clampf(ball.y, 0.0, 3.0)), Color(1, 1, 1))
	# A tick bar: how far into the strip this frame is.
	img.fill_rect(Rect2i(ox, oy + ph - 4, int(pw * float(fi + 1) / frames.size()), 3), Color(1, 1, 1))
