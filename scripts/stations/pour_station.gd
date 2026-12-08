extends Station
## Pour: free-pour latte art.
##
## Why it plays the way it does: in a real pour the pattern is controlled by
## how fast the pitcher moves. Hold still and the foam pools into a wide
## white disc; sweep quickly and it stretches into a thin line (the
## "cut-through" that finishes a heart). The brush here follows that rule:
## speed sets the width. Milk is limited, so there is no room to scribble.
## Three patterns in the order baristas learn them: heart, tulip, rosetta.

const CUP := Vector2(520, 398)
const R := 212.0                # radius of the coffee surface in pixels
const GRID := 56                # scoring grid resolution
const PANEL := Rect2(880, 118, 340, 540)

## Each pattern is a union of rotated ellipses in cup units (1 = radius):
## [centre x, centre y, radius x, radius y, rotation].
var patterns: Array = []
var index := 0
var stamps: Array[Vector3] = []   # poured foam: x, y, radius (cup units)
var milk := 1.0
var pouring := false
var last_mouse := Vector2.ZERO
var speed := 0.0
var review_left := -1.0
var results: Array[float] = []
var steam: CPUParticles2D


func _setup() -> void:
	station_id = "pour"
	how_to = [
		"Hold the left mouse button over the cup to pour milk.",
		"Move slowly (or hold still) for a wide pool. Move fast for a thin line.",
		"Fill the dashed guide and stay inside it. Press Space when you are done.",
		"The pitcher runs dry, so make every stroke count.",
	]
	fact = "Heart, tulip, rosetta: the order every barista learns them in."
	_build_patterns()


func _build_patterns() -> void:
	var heart := [
		[-0.22, -0.10, 0.25, 0.42, -0.6], [0.22, -0.10, 0.25, 0.42, 0.6],
	]
	var tulip := [
		[0.0, 0.34, 0.44, 0.19, 0.0], [0.0, 0.03, 0.33, 0.16, 0.0],
		[-0.11, -0.34, 0.13, 0.23, -0.6], [0.11, -0.34, 0.13, 0.23, 0.6],
	]
	# Rosetta: five pairs of leaves that shrink toward the top, a stem, and
	# a small heart to finish.
	var rosetta := [[0.0, 0.08, 0.035, 0.50, 0.0]]
	for i in 5:
		var y := 0.46 - i * 0.17
		var reach := 0.34 - i * 0.045
		rosetta.append([-reach * 0.55, y - 0.04, reach * 0.62, 0.062, 0.42])
		rosetta.append([reach * 0.55, y - 0.04, reach * 0.62, 0.062, -0.42])
	rosetta.append([-0.07, -0.52, 0.08, 0.14, -0.6])
	rosetta.append([0.07, -0.52, 0.08, 0.14, 0.6])
	# `pass` is the overlap needed for full marks; `seconds` is how long the
	# pitcher lasts. Thinner patterns are harder, so they ask for less.
	patterns = [
		{"name": "Heart", "shapes": heart, "pass": 0.78, "seconds": 6.0},
		{"name": "Tulip", "shapes": tulip, "pass": 0.72, "seconds": 7.5},
		{"name": "Rosetta", "shapes": rosetta, "pass": 0.52, "seconds": 11.0},
	]


func _build_stage() -> void:
	steam = Style.steam(8)
	steam.position = CUP + Vector2(0, -R * 0.4)
	steam.emission_sphere_radius = 90.0
	c.add_child(steam)


func _in_shape(p: Vector2, s: Array) -> bool:
	var d := p - Vector2(s[0], s[1])
	var ca := cos(s[4])
	var sa := sin(s[4])
	var x := (d.x * ca + d.y * sa) / float(s[2])
	var y := (-d.x * sa + d.y * ca) / float(s[3])
	return x * x + y * y <= 1.0


func _in_pattern(p: Vector2) -> bool:
	for s in patterns[index]["shapes"]:
		if _in_shape(p, s):
			return true
	return false


func _tick(delta: float) -> void:
	if review_left >= 0.0:
		# Short pause to read the result, then the next cup.
		review_left -= delta
		if review_left < 0.0:
			_next_pattern()
		return

	var mouse := c.get_local_mouse_position()
	speed = lerpf(speed, mouse.distance_to(last_mouse) / maxf(delta, 0.0001), 0.35)
	last_mouse = mouse
	var p := (mouse - CUP) / R
	pouring = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and milk > 0.0 and p.length() < 1.0

	if pouring:
		milk -= delta / float(patterns[index]["seconds"])
		# Speed sets the width: 30 px pooled, down to 7 px when cutting through.
		var radius := lerpf(30.0, 7.0, clampf(speed / 620.0, 0.0, 1.0)) / R
		var grew := false
		if not stamps.is_empty():
			var last := stamps[stamps.size() - 1]
			if Vector2(last.x, last.y).distance_to(p) < 4.0 / R:
				# Holding still: the pool keeps spreading.
				last.z = minf(last.z + 26.0 * delta / R, 64.0 / R)
				stamps[stamps.size() - 1] = last
				grew = true
		if not grew:
			# Keep the foam inside the rim.
			if p.length() > 1.0 - radius:
				p = p.normalized() * (1.0 - radius)
			stamps.append(Vector3(p.x, p.y, radius))
		if milk <= 0.0:
			_judge()
	Audio.loop_level("pour", 0.3 if pouring else 0.0, 0.85 + clampf(speed / 900.0, 0.0, 0.5))

	var pattern: Dictionary = patterns[index]
	set_status("cup %d of %d    %s    milk %d%%" % [index + 1, patterns.size(), pattern["name"], roundi(maxf(milk, 0.0) * 100.0)])


func _key(event: InputEventKey) -> void:
	if event.physical_keycode == KEY_SPACE and review_left < 0.0 and not stamps.is_empty():
		_judge()


## Scores the pour as overlap between foam and guide (intersection over
## union) on a coarse grid, so both gaps and spills cost points.
func _judge() -> void:
	pouring = false
	Audio.loop_level("pour", 0.0)
	var painted := PackedByteArray()
	painted.resize(GRID * GRID)
	for s in stamps:
		var x0 := maxi(0, int((s.x - s.z + 1.0) * 0.5 * GRID))
		var x1 := mini(GRID - 1, int((s.x + s.z + 1.0) * 0.5 * GRID))
		var y0 := maxi(0, int((s.y - s.z + 1.0) * 0.5 * GRID))
		var y1 := mini(GRID - 1, int((s.y + s.z + 1.0) * 0.5 * GRID))
		for gy in range(y0, y1 + 1):
			for gx in range(x0, x1 + 1):
				var cell := Vector2((gx + 0.5) / GRID * 2.0 - 1.0, (gy + 0.5) / GRID * 2.0 - 1.0)
				if cell.distance_to(Vector2(s.x, s.y)) <= s.z:
					painted[gy * GRID + gx] = 1
	var both := 0
	var either := 0
	for gy in GRID:
		for gx in GRID:
			var cell := Vector2((gx + 0.5) / GRID * 2.0 - 1.0, (gy + 0.5) / GRID * 2.0 - 1.0)
			if cell.length() > 1.0:
				continue
			var want := _in_pattern(cell)
			var got := painted[gy * GRID + gx] == 1
			if want and got:
				both += 1
			if want or got:
				either += 1
	var overlap := float(both) / maxf(1.0, float(either))
	# Below 15% overlap is a scribble and scores nothing.
	var score := clampf((overlap - 0.15) / (float(patterns[index]["pass"]) - 0.15), 0.0, 1.0) * 100.0
	results.append(score)
	review_left = 1.8
	if score >= 75.0:
		Audio.play("good")
		float_text(CUP + Vector2(0, -R - 6), "%s: %d" % [patterns[index]["name"], roundi(score)], Style.GOOD)
	else:
		Audio.play("bad", 0.6)
		shake(3.0)
		float_text(CUP + Vector2(0, -R - 6), "%s: %d" % [patterns[index]["name"], roundi(score)], Style.BAD)


func _next_pattern() -> void:
	review_left = -1.0
	if index + 1 >= patterns.size():
		var total := 0.0
		for r in results:
			total += r
		var score := total / results.size()
		var verdict := "The milk went in. That is about all."
		if score >= 90.0:
			verdict = "Competition pours. Crisp, centred, symmetrical."
		elif score >= 75.0:
			verdict = "Clean patterns a guest would photograph."
		elif score >= 50.0:
			verdict = "Recognisable art, soft around the edges."
		var lines := []
		for i in results.size():
			lines.append("%-8s %3d" % [patterns[i]["name"], roundi(results[i])])
		finish(score, verdict, lines)
		return
	index += 1
	stamps.clear()
	milk = 1.0


# --- drawing ---------------------------------------------------------------

func _draw_stage() -> void:
	# Saucer, cup wall and handle, seen from directly above.
	c.draw_circle(CUP + Vector2(0, 10), R + 92.0, Color(0, 0, 0, 0.35))
	c.draw_circle(CUP, R + 88.0, Style.CERAMIC.darkened(0.12))
	c.draw_arc(CUP, R + 58.0, 0.0, TAU, 96, Style.CERAMIC.darkened(0.22), 2.0, true)
	c.draw_rect(Rect2(CUP.x + R + 6, CUP.y - 22, 82, 44), Style.CERAMIC)
	c.draw_rect(Rect2(CUP.x + R + 28, CUP.y - 9, 40, 18), Style.CERAMIC.darkened(0.12))

	# Coffee surface: crema, darker toward the rim where it is thinner.
	c.draw_circle(CUP, R, Style.CREMA.darkened(0.25))
	c.draw_circle(CUP, R - 14.0, Style.CREMA)
	c.draw_circle(CUP + Vector2(-20, -24), R * 0.55, Color(0.66, 0.42, 0.20, 0.35))

	# Foam: every stamp twice. The larger tan pass under the white pass
	# gives the pour the soft brown edge real microfoam has.
	for s in stamps:
		c.draw_circle(CUP + Vector2(s.x, s.y) * R, s.z * R + 3.0, Color(0.80, 0.60, 0.38))
	for s in stamps:
		c.draw_circle(CUP + Vector2(s.x, s.y) * R, s.z * R, Style.MILK)

	_draw_guide()

	# Cup rim drawn last so it covers the edge of the surface.
	c.draw_arc(CUP, R + 12.0, 0.0, TAU, 128, Style.CERAMIC, 26.0, true)
	c.draw_arc(CUP, R + 25.0, 0.0, TAU, 128, Color(0, 0, 0, 0.18), 2.0, true)

	_draw_pitcher()
	_draw_panel()


## Dashed outline of the target. Segments that fall inside another shape of
## the same pattern are skipped, so only the outer silhouette shows.
func _draw_guide() -> void:
	var shapes: Array = patterns[index]["shapes"]
	var judged := review_left >= 0.0
	var col := Color(1, 1, 1, 0.75) if not judged else Color(Style.BRASS, 0.9)
	for k in shapes.size():
		var s: Array = shapes[k]
		var n := 40
		for i in n:
			if i % 2 == 1:
				continue
			var a0 := TAU * i / float(n)
			var a1 := TAU * (i + 1) / float(n)
			var p0 := Vector2(cos(a0) * s[2], sin(a0) * s[3]).rotated(s[4]) + Vector2(s[0], s[1])
			var p1 := Vector2(cos(a1) * s[2], sin(a1) * s[3]).rotated(s[4]) + Vector2(s[0], s[1])
			var mid := (p0 + p1) * 0.5
			var hidden := false
			for j in shapes.size():
				if j != k and _in_shape(mid, shapes[j]):
					hidden = true
					break
			if not hidden:
				c.draw_line(CUP + p0 * R, CUP + p1 * R, col, 2.0, true)


func _draw_pitcher() -> void:
	# The pitcher spout follows the pointer; the dot is where milk lands.
	if phase != Phase.PLAYING:
		return
	var m := c.get_local_mouse_position()
	if (m - CUP).length() > R + 120.0:
		return
	var spout := PackedVector2Array([m + Vector2(10, -6), m + Vector2(64, -52), m + Vector2(96, -20), m + Vector2(24, 12)])
	c.draw_colored_polygon(spout, Color(Style.STEEL, 0.92))
	c.draw_polyline(PackedVector2Array([spout[0], spout[1], spout[2], spout[3], spout[0]]), Style.IRON, 1.5, true)
	if pouring:
		c.draw_circle(m, 5.0, Style.MILK)
	else:
		c.draw_arc(m, 6.0, 0.0, TAU, 20, Style.MILK, 1.5, true)


func _draw_panel() -> void:
	Style.draw_panel(c, PANEL, Color(0.09, 0.055, 0.035, 0.94))
	var pattern: Dictionary = patterns[index]
	Style.text(c, PANEL.position + Vector2(24, 36), "POUR", 12, Style.BRASS, Style.sans_bold())
	Style.text(c, PANEL.position + Vector2(24, 84), pattern["name"], 40, Style.CREAM, Style.serif())

	# Milk pitcher gauge: side view, level falls as you pour.
	var jug := Rect2(PANEL.position.x + 24, PANEL.position.y + 116, 88, 150)
	c.draw_rect(jug, Color(0.03, 0.03, 0.03))
	var level := clampf(milk, 0.0, 1.0)
	c.draw_rect(Rect2(jug.position.x + 4, jug.end.y - 4 - (jug.size.y - 8) * level, jug.size.x - 8, (jug.size.y - 8) * level), Style.MILK)
	c.draw_rect(jug, Style.STEEL, false, 3.0)
	c.draw_colored_polygon(PackedVector2Array([jug.position, jug.position + Vector2(-16, -4), jug.position + Vector2(0, 18)]), Style.STEEL)
	Style.text(c, Vector2(jug.end.x + 18, jug.position.y + 22), "MILK", 12, Style.BRASS, Style.sans_bold())
	Style.text(c, Vector2(jug.end.x + 18, jug.position.y + 62), "%d%%" % roundi(level * 100.0), 34, Style.CREAM, Style.mono())

	# Live width read-out, so the speed rule can be learned by looking.
	var width_px := lerpf(30.0, 7.0, clampf(speed / 620.0, 0.0, 1.0))
	Style.text(c, Vector2(jug.end.x + 18, jug.position.y + 104), "STROKE", 12, Style.BRASS, Style.sans_bold())
	c.draw_circle(Vector2(jug.end.x + 50, jug.position.y + 134), width_px * 0.8, Style.MILK)
	Style.text(c, Vector2(jug.end.x + 88, jug.position.y + 140), "slow = wide", 13, Style.MUTED)

	# Score sheet for the three cups.
	for i in patterns.size():
		var y := PANEL.position.y + 330.0 + i * 46.0
		c.draw_line(Vector2(PANEL.position.x + 24, y - 28), Vector2(PANEL.end.x - 24, y - 28), Color(1, 1, 1, 0.08), 1.0)
		var active := i == index
		Style.text(c, Vector2(PANEL.position.x + 24, y), patterns[i]["name"], 18, Style.CREAM if active else Style.MUTED, Style.serif())
		if i < results.size():
			Style.text(c, Vector2(PANEL.end.x - 104, y), "%d" % roundi(results[i]), 18, Style.GOOD if results[i] >= 75.0 else Style.BRASS, Style.mono(), HORIZONTAL_ALIGNMENT_RIGHT, 80.0)
		elif active:
			Style.text(c, Vector2(PANEL.end.x - 144, y), "pouring", 13, Style.BRASS, null, HORIZONTAL_ALIGNMENT_RIGHT, 120.0)
	Style.text(c, Vector2(PANEL.position.x + 24, PANEL.end.y - 26), "Space: finish this cup", 14, Style.MUTED)
