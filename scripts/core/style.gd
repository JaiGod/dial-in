class_name Style
extends RefCounted
## Style: the one place that defines how Dial In looks.
##
## Palette, fonts, widget factories and the small vector drawings (beans,
## cups, station icons) shared by every scene. All art in the game is drawn
## with these helpers, so changing a colour here changes it everywhere.

# Walnut counter, black iron equipment, brass fittings, cream type.
const ESPRESSO := Color(0.071, 0.043, 0.027)
const WALNUT := Color(0.180, 0.105, 0.062)
const WALNUT_LIGHT := Color(0.275, 0.165, 0.095)
const CREAM := Color(0.953, 0.902, 0.800)
const MUTED := Color(0.730, 0.635, 0.520)
const BRASS := Color(0.812, 0.635, 0.318)
const BRASS_DARK := Color(0.470, 0.345, 0.150)
const IRON := Color(0.082, 0.078, 0.075)
const IRON_LIGHT := Color(0.168, 0.158, 0.150)
const STEEL := Color(0.700, 0.705, 0.710)
const CERAMIC := Color(0.925, 0.900, 0.850)
const COFFEE := Color(0.150, 0.070, 0.032)
const CREMA := Color(0.600, 0.365, 0.165)
const MILK := Color(0.975, 0.950, 0.890)
const GOOD := Color(0.600, 0.760, 0.440)
const BAD := Color(0.860, 0.330, 0.240)
const GREEN_BEAN := Color(0.560, 0.620, 0.450)

static var _fonts := {}
static var _dot: Texture2D


# --- fonts -----------------------------------------------------------------

## Fraunces for headings, Inter for reading text, DM Mono for instrument
## read-outs (scales, timers, temperatures).
static func font(family: String, weight: int = 400) -> Font:
	var key := "%s-%d" % [family, weight]
	if _fonts.has(key):
		return _fonts[key]
	var path := "res://assets/fonts/%s.ttf" % family
	var result: Font = ThemeDB.fallback_font
	if ResourceLoader.exists(path):
		var variation := FontVariation.new()
		variation.base_font = load(path)
		var tag := TextServerManager.get_primary_interface().name_to_tag("wght")
		variation.variation_opentype = {tag: weight}
		result = variation
	_fonts[key] = result
	return result


static func serif() -> Font:
	return font("Fraunces", 640)


static func sans() -> Font:
	return font("Inter", 450)


static func sans_bold() -> Font:
	return font("Inter", 650)


static func mono() -> Font:
	return font("DMMono-Medium", 500)


# --- widgets ---------------------------------------------------------------

static func label(text: String, size: int, color: Color = CREAM, face: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", face if face != null else sans())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Small spaced capitals used for section headings, like a café menu board.
static func eyebrow(text: String, color: Color = BRASS) -> Label:
	var l := label(text.to_upper(), 13, color, sans_bold())
	var fv := FontVariation.new()
	fv.base_font = sans_bold()
	fv.spacing_glyph = 3
	l.add_theme_font_override("font", fv)
	return l


static func box(bg: Color, border: Color = Color(0, 0, 0, 0), border_width: int = 1, pad: int = 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_width)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(pad)
	return s


## A button with hover lift, press feedback and click sounds built in.
static func button(text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_override("font", sans_bold())
	b.add_theme_font_size_override("font_size", 17)
	var base := BRASS if primary else IRON_LIGHT
	var text_col := ESPRESSO if primary else CREAM
	var normal := box(base, BRASS_DARK if not primary else BRASS, 1, 12)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = base.lightened(0.14)
	hover.border_color = BRASS
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = base.darkened(0.18)
	var disabled: StyleBoxFlat = normal.duplicate()
	disabled.bg_color = IRON
	disabled.border_color = IRON_LIGHT
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, text_col)
	b.add_theme_color_override("font_disabled_color", MUTED.darkened(0.4))
	wire_hover(b, 1.03)
	b.pressed.connect(func() -> void: Audio.play("click"))
	return b


## Hover feedback for any control: a small scale lift and a soft tick.
static func wire_hover(ctl: Control, lift: float = 1.02) -> void:
	ctl.mouse_entered.connect(func() -> void:
		ctl.pivot_offset = ctl.size * 0.5
		Audio.play("hover", 0.6)
		ctl.create_tween().tween_property(ctl, "scale", Vector2(lift, lift), 0.08))
	ctl.mouse_exited.connect(func() -> void:
		ctl.create_tween().tween_property(ctl, "scale", Vector2.ONE, 0.12))


## Soft round texture used for steam particles and light pools.
static func dot() -> Texture2D:
	if _dot == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_dot = t
	return _dot


## Rising steam. CPU particles are used because they run on every web GPU.
static func steam(amount: int = 12) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = dot()
	p.amount = amount
	p.lifetime = 2.8
	p.direction = Vector2(0, -1)
	p.spread = 10.0
	p.gravity = Vector2(0, -14)
	p.initial_velocity_min = 20.0
	p.initial_velocity_max = 38.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 16.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 0.97, 0.92, 0.13), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	return p


# --- vector drawings -------------------------------------------------------

static func ellipse(rx: float, ry: float, n: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## Draws one coffee bean (44 x 30 px at scale 1).
## `kind` is "good" or a green-grading defect: "black", "sour", "broken",
## "insect", "shell". `fill` overrides the colour (used for roasted beans).
static func draw_bean(ci: CanvasItem, pos: Vector2, rot: float, s: float, kind: String = "good", tint: float = 0.0, fill: Color = Color(0, 0, 0, 0)) -> void:
	var col := GREEN_BEAN
	if tint >= 0.0:
		col = col.lightened(tint)
	else:
		col = col.darkened(-tint)
	if kind == "black":
		col = Color(0.115, 0.105, 0.090)
	elif kind == "sour":
		col = Color(0.690, 0.420, 0.180)
	if fill.a > 0.0:
		col = fill
	var body := ellipse(22.0, 15.0)
	if kind == "broken":
		# Left half of the bean with a jagged fracture edge.
		body = PackedVector2Array()
		for i in 13:
			var a := PI * 0.5 + PI * float(i) / 12.0
			body.append(Vector2(cos(a) * 22.0, sin(a) * 15.0))
		body.append(Vector2(6, -8))
		body.append(Vector2(1, -2))
		body.append(Vector2(7, 6))
	ci.draw_set_transform(pos + Vector2(2, 3), rot, Vector2(s, s))
	ci.draw_colored_polygon(body, Color(0, 0, 0, 0.35))
	ci.draw_set_transform(pos, rot, Vector2(s, s))
	ci.draw_colored_polygon(body, col)
	if kind == "shell":
		# A shell is a hollow, cupped fragment: show the cavity.
		ci.draw_set_transform(pos + Vector2(2, 1).rotated(rot) * s, rot, Vector2(s, s))
		ci.draw_colored_polygon(ellipse(15.0, 9.0), col.darkened(0.6))
	else:
		var crease := PackedVector2Array()
		var last := 4 if kind == "broken" else 8
		for i in last + 1:
			crease.append(Vector2(-15.0 + i * 3.75, sin(float(i) / 8.0 * TAU) * 2.4))
		ci.draw_polyline(crease, col.darkened(0.5), 2.0, true)
	if kind == "insect":
		for hole in [Vector2(-9, -6), Vector2(6, 5), Vector2(10, -6)]:
			ci.draw_circle(hole, 2.3, Color(0.10, 0.08, 0.05))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Roast colour for a bean temperature in Celsius: green, yellow at the dry
## end, cinnamon, then brown through first crack and dark beyond.
static func roast_color(temp: float) -> Color:
	var stops := [
		[90.0, GREEN_BEAN], [150.0, Color(0.78, 0.68, 0.36)], [180.0, Color(0.66, 0.44, 0.22)],
		[200.0, Color(0.42, 0.24, 0.11)], [215.0, Color(0.27, 0.14, 0.065)], [230.0, Color(0.10, 0.055, 0.03)],
	]
	if temp <= stops[0][0]:
		return stops[0][1]
	for i in range(1, stops.size()):
		if temp <= stops[i][0]:
			var k: float = (temp - stops[i - 1][0]) / (stops[i][0] - stops[i - 1][0])
			return (stops[i - 1][1] as Color).lerp(stops[i][1], k)
	return stops[stops.size() - 1][1]


## Side view of a small cup, used as the score token (three cups = mastered).
static func draw_cup(ci: CanvasItem, center: Vector2, s: float, filled: bool) -> void:
	var col := BRASS if filled else IRON_LIGHT.lightened(0.12)
	var body := PackedVector2Array([
		center + Vector2(-13, -10) * s, center + Vector2(13, -10) * s,
		center + Vector2(9, 9) * s, center + Vector2(-9, 9) * s,
	])
	if filled:
		ci.draw_colored_polygon(body, col)
	else:
		body.append(body[0])
		ci.draw_polyline(body, col, 2.0, true)
	ci.draw_arc(center + Vector2(14, -2) * s, 6.0 * s, -PI * 0.5, PI * 0.5, 12, col, 2.0 * s, true)
	ci.draw_line(center + Vector2(-17, 13) * s, center + Vector2(17, 13) * s, col, 2.0 * s, true)


## Line icon for a station, drawn from the tool that station uses.
static func draw_station_icon(ci: CanvasItem, id: String, c: Vector2, col: Color) -> void:
	var w := 2.0
	match id:
		"sort":  # a single bean
			var outline := ellipse(17.0, 11.0, 28)
			outline.append(outline[0])
			ci.draw_set_transform(c, -0.5, Vector2.ONE)
			ci.draw_polyline(outline, col, w, true)
			ci.draw_polyline(PackedVector2Array([Vector2(-12, 1), Vector2(-4, -2), Vector2(4, 2), Vector2(12, -1)]), col, w, true)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"roast":  # drum with sight glass over a burner
			ci.draw_arc(c + Vector2(0, -3), 14.0, 0.0, TAU, 32, col, w, true)
			ci.draw_arc(c + Vector2(0, -3), 5.0, 0.0, TAU, 20, col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-8, 18), c + Vector2(-4, 13), c + Vector2(0, 18), c + Vector2(4, 13), c + Vector2(8, 18)]), col, w, true)
		"pull":  # portafilter seen from above
			ci.draw_arc(c + Vector2(-7, 0), 11.0, 0.0, TAU, 28, col, w, true)
			ci.draw_line(c + Vector2(4, 0), c + Vector2(20, 0), col, 5.0, true)
			ci.draw_line(c + Vector2(-7, -15), c + Vector2(-7, -11), col, w, true)
		"pour":  # cup from above with a heart
			ci.draw_arc(c, 16.0, 0.0, TAU, 36, col, w, true)
			ci.draw_set_transform(c + Vector2(-3.5, -1), -0.6, Vector2.ONE)
			ci.draw_colored_polygon(ellipse(4.0, 7.0, 16), col)
			ci.draw_set_transform(c + Vector2(3.5, -1), 0.6, Vector2.ONE)
			ci.draw_colored_polygon(ellipse(4.0, 7.0, 16), col)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Text helper for drawings: one call, baseline-positioned.
static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, col: Color, face: Font = null, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	var f := face if face != null else sans()
	ci.draw_string(f, pos, s, align, width, size, col)


## A flat iron panel with a brass hairline: the housing for every gauge.
static func draw_panel(ci: CanvasItem, rect: Rect2, bg: Color = IRON, line: Color = BRASS_DARK) -> void:
	ci.draw_rect(Rect2(rect.position + Vector2(0, 5), rect.size), Color(0, 0, 0, 0.35))
	ci.draw_rect(rect, bg)
	ci.draw_rect(rect, line, false, 1.0)
