extends Station
## Pull: dial in an espresso.
##
## Why it plays the way it does: the right grind changes with every coffee,
## so a barista never knows it in advance. They pull a shot, read the time
## and the yield, adjust, and pull again. This station hides the ideal grind
## and gives three shots to find it. Each shot is also a precision test:
## the pump must be stopped a little early because the last drops keep
## falling after it stops.

enum Step { GRIND, PULLING, DRIPPING, REVIEW }

const DOSE := 18.0
const TARGET_YIELD := 36.0
const TIME_LO := 25.0
const TIME_HI := 30.0
const MAX_SHOTS := 3
const GRIND_MIN := 1
const GRIND_MAX := 15

const GROUP := Vector2(420, 232)          # centre of the group head outlet
const SCALE_TOP := 520.0
const DIAL := Vector2(800, 330)
const LOG := Rect2(950, 118, 290, 330)

var ideal := 8                 # hidden: the grind that gives 36 g in 28 s
var grind := 8
var step: int = Step.GRIND
var shots: Array = []          # each: {grind, time, yield, score, note}
var shot_time := 0.0
var shot_yield := 0.0
var flow := 0.0                # grams per second once the coffee runs
var preinfusion := 0.0         # seconds before the first drops
var drip_left := 0.0
var pressure := 0.0

var pump_button: Button
var finer_button: Button
var coarser_button: Button
var again_button: Button
var serve_button: Button
var steam: CPUParticles2D


func _setup() -> void:
	station_id = "pull"
	how_to = [
		"Recipe: 18 g in, 36 g out, in 25 to 30 seconds.",
		"Pick a grind (A and D), start the pump (Space), stop it at 36 g.",
		"Too fast and sour? Grind finer. Too slow and bitter? Grind coarser.",
		"One step on the dial moves the shot by about three seconds.",
		"You have three shots. Your best one is served.",
	]
	fact = "Stop early: about a gram more drips through after the pump stops."
	# The answer moves every run and is never the starting setting.
	ideal = [4, 5, 6, 10, 11, 12][randi() % 6]


func _build_stage() -> void:
	finer_button = Style.button("Finer [A]")
	finer_button.position = Vector2(DIAL.x - 140, 470)
	finer_button.size = Vector2(134, 46)
	finer_button.pressed.connect(func() -> void: _turn(-1))
	c.add_child(finer_button)
	coarser_button = Style.button("Coarser [D]")
	coarser_button.position = Vector2(DIAL.x + 6, 470)
	coarser_button.size = Vector2(134, 46)
	coarser_button.pressed.connect(func() -> void: _turn(1))
	c.add_child(coarser_button)
	pump_button = Style.button("Start pump   [Space]", true)
	pump_button.position = Vector2(GROUP.x - 150, 612)
	pump_button.size = Vector2(300, 54)
	pump_button.pressed.connect(_toggle_pump)
	c.add_child(pump_button)
	again_button = Style.button("Pull another")
	again_button.position = Vector2(LOG.position.x, 470)
	again_button.size = Vector2(LOG.size.x, 46)
	again_button.pressed.connect(_next_shot)
	c.add_child(again_button)
	serve_button = Style.button("Serve the best shot", true)
	serve_button.position = Vector2(LOG.position.x, 526)
	serve_button.size = Vector2(LOG.size.x, 46)
	serve_button.pressed.connect(_serve)
	c.add_child(serve_button)
	steam = Style.steam(8)
	steam.position = Vector2(GROUP.x, SCALE_TOP - 96)
	steam.emitting = false
	c.add_child(steam)
	_refresh_buttons()


func _begin() -> void:
	_refresh_buttons()


func _refresh_buttons() -> void:
	var playing := phase == Phase.PLAYING
	var grinding := playing and step == Step.GRIND
	finer_button.disabled = not grinding
	coarser_button.disabled = not grinding
	pump_button.disabled = not (playing and (step == Step.GRIND or step == Step.PULLING))
	pump_button.text = "Stop pump   [Space]" if step == Step.PULLING else "Start pump   [Space]"
	var review := playing and step == Step.REVIEW
	again_button.visible = review and shots.size() < MAX_SHOTS
	serve_button.visible = review
	again_button.text = "Pull another  (%d left)" % (MAX_SHOTS - shots.size())


func _turn(direction: int) -> void:
	if phase != Phase.PLAYING or step != Step.GRIND:
		return
	var before := grind
	grind = clampi(grind + direction, GRIND_MIN, GRIND_MAX)
	if grind != before:
		Audio.play("tick", 0.7)


func _toggle_pump() -> void:
	if phase != Phase.PLAYING:
		return
	if step == Step.GRIND:
		# Finer coffee resists the water more: slower flow, longer wait for
		# the first drops. The 1.17 factor per step makes a wrong grind
		# obvious within one shot without making the right one a pixel hunt.
		var offset := float(grind - ideal)
		flow = 1.6 * pow(1.17, offset)
		preinfusion = 5.5 * pow(1.06, -offset)
		shot_time = 0.0
		shot_yield = 0.0
		step = Step.PULLING
		steam.emitting = false
		Audio.play("click")
	elif step == Step.PULLING:
		_stop_pump()
	_refresh_buttons()


func _stop_pump() -> void:
	step = Step.DRIPPING
	drip_left = 0.8
	Audio.play("hiss", 0.5)
	_refresh_buttons()


func _tick(delta: float) -> void:
	match step:
		Step.PULLING:
			shot_time += delta
			pressure = lerpf(pressure, 9.0, delta * 3.0)
			if shot_time > preinfusion:
				shot_yield += flow * delta
			Audio.loop_level("pump", 0.35)
			Audio.loop_level("pour", 0.3 if shot_time > preinfusion else 0.0, 1.3)
			# A choked or gushing shot ends itself, as a barista would stop it.
			if shot_time > 48.0 or shot_yield > 62.0:
				_stop_pump()
		Step.DRIPPING:
			pressure = lerpf(pressure, 0.0, delta * 5.0)
			Audio.loop_level("pump", 0.0)
			Audio.loop_level("pour", 0.12, 1.5)
			drip_left -= delta
			if shot_time > preinfusion:
				shot_yield += flow * delta * (drip_left / 0.8)
			if drip_left <= 0.0:
				Audio.loop_level("pour", 0.0)
				_record_shot()
		_:
			pressure = lerpf(pressure, 0.0, delta * 5.0)
	var status := "shot %d of %d    grind %d" % [mini(shots.size() + 1, MAX_SHOTS), MAX_SHOTS, grind]
	if step == Step.GRIND:
		status += "    set the grind, then start the pump"
	set_status(status)


func _record_shot() -> void:
	# 60 points for yield, 40 for time. Time is measured to pump stop.
	var yield_term := clampf(1.0 - absf(shot_yield - TARGET_YIELD) / 5.0, 0.0, 1.0)
	var outside := maxf(0.0, maxf(TIME_LO - shot_time, shot_time - TIME_HI))
	var time_term := clampf(1.0 - outside / 9.0, 0.0, 1.0)
	var score := 60.0 * yield_term + 40.0 * time_term
	var note := "Sweet and balanced"
	if shot_time < TIME_LO - 1.0:
		note = "Sour, thin: grind finer"
	elif shot_time > TIME_HI + 1.0:
		note = "Bitter, harsh: grind coarser"
	elif absf(shot_yield - TARGET_YIELD) > 2.0:
		note = "Right speed, wrong stop"
	shots.append({"grind": grind, "time": shot_time, "yield": shot_yield, "score": score, "note": note})
	step = Step.REVIEW
	steam.emitting = true
	if score >= 85.0:
		Audio.play("good")
		float_text(Vector2(GROUP.x, SCALE_TOP - 150), note, Style.GOOD)
	else:
		Audio.play("bad", 0.6)
		shake(3.0)
		float_text(Vector2(GROUP.x, SCALE_TOP - 150), note, Style.BAD)
	_refresh_buttons()


func _next_shot() -> void:
	if step == Step.REVIEW and shots.size() < MAX_SHOTS:
		step = Step.GRIND
		shot_time = 0.0
		shot_yield = 0.0
		steam.emitting = false
		_refresh_buttons()


func _serve() -> void:
	if step != Step.REVIEW:
		return
	var best: Dictionary = shots[0]
	for s in shots:
		if s["score"] > best["score"]:
			best = s
	var lines := []
	for i in shots.size():
		var s: Dictionary = shots[i]
		lines.append("Shot %d   grind %2d   %4.1f s   %4.1f g   %3d" % [i + 1, s["grind"], s["time"], s["yield"], roundi(s["score"])])
	lines.append("The grind that fits this coffee was %d." % ideal)
	again_button.visible = false
	serve_button.visible = false
	finish(best["score"], best["note"] + ".", lines)


func _key(event: InputEventKey) -> void:
	match event.physical_keycode:
		KEY_A, KEY_LEFT:
			_turn(-1)
		KEY_D, KEY_RIGHT:
			_turn(1)
		KEY_SPACE:
			if step == Step.GRIND or step == Step.PULLING:
				_toggle_pump()
			elif step == Step.REVIEW and shots.size() < MAX_SHOTS:
				_next_shot()


# --- drawing ---------------------------------------------------------------

func _draw_stage() -> void:
	_draw_machine()
	_draw_cup_and_scale()
	_draw_grinder()
	_draw_log()


func _draw_machine() -> void:
	# Machine body: one iron slab with a brass lower edge.
	var body := Rect2(GROUP.x - 230, 96, 460, 96)
	Style.draw_panel(c, body, Style.IRON, Style.BRASS_DARK)
	c.draw_rect(Rect2(body.position.x, body.end.y - 5, body.size.x, 5), Style.BRASS)
	Style.text(c, body.position + Vector2(150, 40), "RECIPE", 12, Style.BRASS, Style.sans_bold())
	Style.text(c, body.position + Vector2(150, 68), "18 g in  36 g out  25 to 30 s", 15, Style.CREAM, Style.mono())
	# Pump pressure gauge: 0 to 12 bar, with the 9 bar brewing mark.
	var g := body.position + Vector2(72, 48)
	c.draw_circle(g, 36.0, Style.CERAMIC)
	c.draw_arc(g, 36.0, 0.0, TAU, 48, Style.BRASS, 3.0, true)
	for i in 13:
		var a := PI * 0.75 + (PI * 1.5) * i / 12.0
		var inner := 26.0 if i % 3 == 0 else 30.0
		c.draw_line(g + Vector2.from_angle(a) * inner, g + Vector2.from_angle(a) * 33.0, Style.GOOD.darkened(0.3) if i == 9 else Style.IRON, 3.0 if i == 9 else 1.5)
	var needle := PI * 0.75 + (PI * 1.5) * clampf(pressure / 12.0, 0.0, 1.0)
	c.draw_line(g, g + Vector2.from_angle(needle) * 28.0, Style.BAD.darkened(0.2), 2.5, true)
	c.draw_circle(g, 4.0, Style.IRON)
	Style.text(c, g + Vector2(-30, 22), "bar", 10, Style.IRON, null, HORIZONTAL_ALIGNMENT_CENTER, 60.0)

	# Group head, portafilter with a walnut handle, and the spout.
	c.draw_rect(Rect2(GROUP.x - 56, 192, 112, 30), Style.STEEL.darkened(0.45))
	c.draw_rect(Rect2(GROUP.x - 48, 222, 96, 24), Style.STEEL.darkened(0.2))
	c.draw_rect(Rect2(GROUP.x + 48, 226, 26, 14), Style.BRASS)
	c.draw_rect(Rect2(GROUP.x + 74, 224, 120, 18), Style.WALNUT_LIGHT)
	c.draw_rect(Rect2(GROUP.x + 74, 224, 120, 18), Color(0, 0, 0, 0.5), false, 1.0)
	c.draw_colored_polygon(PackedVector2Array([Vector2(GROUP.x - 12, 246), Vector2(GROUP.x + 12, 246), Vector2(GROUP.x + 5, 262), Vector2(GROUP.x - 5, 262)]), Style.STEEL.darkened(0.3))

	# The stream darkens to blond as the shot runs, the cue baristas watch.
	var running := (step == Step.PULLING and shot_time > preinfusion) or (step == Step.DRIPPING and shot_yield > 0.0)
	if running:
		var blond := clampf(shot_yield / 44.0, 0.0, 1.0)
		var col := Style.COFFEE.lerp(Color(0.80, 0.58, 0.30), blond)
		var width := 4.0 if step == Step.PULLING else 2.0
		c.draw_line(Vector2(GROUP.x, 262), Vector2(GROUP.x, SCALE_TOP - 16), col, width, true)


func _draw_cup_and_scale() -> void:
	# Glass shot cup, so the fill and the crema layer are visible.
	var top := SCALE_TOP - 104.0
	var half_top := 54.0
	var half_bottom := 38.0
	var fill := clampf(shot_yield / 48.0, 0.0, 1.0)
	if fill > 0.0:
		var level := SCALE_TOP - 8.0 - fill * 88.0
		var half_level := lerpf(half_bottom, half_top, fill * 0.92) - 4.0
		var liquid := PackedVector2Array([Vector2(GROUP.x - half_level, level), Vector2(GROUP.x + half_level, level), Vector2(GROUP.x + half_bottom - 4, SCALE_TOP - 8), Vector2(GROUP.x - half_bottom + 4, SCALE_TOP - 8)])
		c.draw_colored_polygon(liquid, Style.COFFEE)
		var crema_h := minf(12.0, fill * 30.0)
		c.draw_rect(Rect2(GROUP.x - half_level, level, half_level * 2.0, crema_h), Style.CREMA)
	var glass := PackedVector2Array([Vector2(GROUP.x - half_top, top), Vector2(GROUP.x - half_bottom, SCALE_TOP), Vector2(GROUP.x + half_bottom, SCALE_TOP), Vector2(GROUP.x + half_top, top)])
	c.draw_polyline(glass, Color(1, 1, 1, 0.55), 3.0, true)
	c.draw_line(Vector2(GROUP.x - half_bottom, SCALE_TOP - 3), Vector2(GROUP.x + half_bottom, SCALE_TOP - 3), Color(1, 1, 1, 0.4), 6.0)
	# 36 g line etched on the glass.
	var mark_y := SCALE_TOP - 8.0 - (TARGET_YIELD / 48.0) * 88.0
	c.draw_line(Vector2(GROUP.x + 30, mark_y), Vector2(GROUP.x + 50, mark_y), Style.BRASS, 2.0)

	# Scale: weight and shot timer, the two numbers dialing in depends on.
	var scale_rect := Rect2(GROUP.x - 170, SCALE_TOP, 340, 70)
	Style.draw_panel(c, scale_rect, Color(0.035, 0.035, 0.035), Style.IRON_LIGHT)
	var weight_col := Style.CREAM
	if absf(shot_yield - TARGET_YIELD) <= 1.0:
		weight_col = Style.GOOD
	elif shot_yield > TARGET_YIELD + 1.0:
		weight_col = Style.BAD
	Style.text(c, scale_rect.position + Vector2(20, 48), "%5.1f g" % shot_yield, 34, weight_col, Style.mono())
	var time_col := Style.GOOD if shot_time >= TIME_LO and shot_time <= TIME_HI else Style.CREAM
	if shot_time > TIME_HI:
		time_col = Style.BAD
	Style.text(c, scale_rect.position + Vector2(scale_rect.size.x - 160, 48), "%4.1f s" % shot_time, 34, time_col, Style.mono(), HORIZONTAL_ALIGNMENT_RIGHT, 140.0)


func _draw_grinder() -> void:
	# Bean hopper (glass), burr housing and the stepped grind collar.
	var hopper := PackedVector2Array([DIAL + Vector2(-70, -210), DIAL + Vector2(70, -210), DIAL + Vector2(40, -120), DIAL + Vector2(-40, -120)])
	c.draw_colored_polygon(hopper, Color(1, 1, 1, 0.07))
	for i in 12:
		var bx := DIAL.x - 44.0 + fmod(i * 37.0, 88.0)
		var by := DIAL.y - 134.0 - fmod(i * 19.0, 52.0)
		Style.draw_bean(c, Vector2(bx, by), i * 1.1, 0.5, "good", 0.0, Style.roast_color(203.0))
	var outline := hopper.duplicate()
	outline.append(hopper[0])
	c.draw_polyline(outline, Color(1, 1, 1, 0.4), 2.0, true)
	c.draw_rect(Rect2(DIAL.x - 96, DIAL.y - 120, 192, 240), Style.IRON)
	c.draw_rect(Rect2(DIAL.x - 96, DIAL.y - 120, 192, 240), Style.BRASS_DARK, false, 1.0)

	c.draw_circle(DIAL, 80.0, Style.IRON_LIGHT)
	c.draw_arc(DIAL, 80.0, 0.0, TAU, 64, Style.BRASS, 3.0, true)
	var span := PI * 1.4
	for n in range(GRIND_MIN, GRIND_MAX + 1):
		var a := -PI * 0.5 - span * 0.5 + span * float(n - GRIND_MIN) / float(GRIND_MAX - GRIND_MIN)
		var dir := Vector2.from_angle(a)
		var current := n == grind
		c.draw_line(DIAL + dir * 62.0, DIAL + dir * 74.0, Style.BRASS if current else Style.MUTED, 3.0 if current else 1.5)
		if n % 2 == 1:
			Style.text(c, DIAL + dir * 49.0 + Vector2(-15, 5), str(n), 12, Style.CREAM if current else Style.MUTED, Style.mono(), HORIZONTAL_ALIGNMENT_CENTER, 30.0)
	var pointer := -PI * 0.5 - span * 0.5 + span * float(grind - GRIND_MIN) / float(GRIND_MAX - GRIND_MIN)
	c.draw_line(DIAL, DIAL + Vector2.from_angle(pointer) * 60.0, Style.BRASS, 4.0, true)
	c.draw_circle(DIAL, 22.0, Style.IRON)
	Style.text(c, DIAL + Vector2(-20, 8), str(grind), 20, Style.CREAM, Style.mono(), HORIZONTAL_ALIGNMENT_CENTER, 40.0)
	Style.text(c, DIAL + Vector2(-92, 104), "FINE", 11, Style.MUTED, Style.sans_bold())
	Style.text(c, DIAL + Vector2(32, 104), "COARSE", 11, Style.MUTED, Style.sans_bold(), HORIZONTAL_ALIGNMENT_RIGHT, 60.0)


func _draw_log() -> void:
	# Shot log: the notes a barista keeps while dialing in.
	Style.draw_panel(c, LOG, Color(0.09, 0.055, 0.035, 0.94))
	Style.text(c, LOG.position + Vector2(18, 30), "SHOT LOG", 12, Style.BRASS, Style.sans_bold())
	Style.text(c, LOG.position + Vector2(18, 56), "grind   time    yield", 13, Style.MUTED, Style.mono())
	for i in MAX_SHOTS:
		var y := LOG.position.y + 92.0 + i * 82.0
		c.draw_line(Vector2(LOG.position.x + 18, y - 24), Vector2(LOG.end.x - 18, y - 24), Color(1, 1, 1, 0.08), 1.0)
		if i < shots.size():
			var s: Dictionary = shots[i]
			Style.text(c, Vector2(LOG.position.x + 18, y), "%3d    %4.1f s  %4.1f g" % [s["grind"], s["time"], s["yield"]], 15, Style.CREAM, Style.mono())
			Style.text(c, Vector2(LOG.position.x + 18, y + 24), s["note"], 14, Style.GOOD if s["score"] >= 85.0 else Style.BRASS)
			Style.text(c, Vector2(LOG.end.x - 78, y + 24), "%d" % roundi(s["score"]), 15, Style.CREAM, Style.mono(), HORIZONTAL_ALIGNMENT_RIGHT, 60.0)
		else:
			Style.text(c, Vector2(LOG.position.x + 18, y), "shot %d" % (i + 1), 14, Style.MUTED.darkened(0.3), Style.mono())
