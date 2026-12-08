extends Station
## Roast: steer a drum roaster along a target curve.
##
## Why it plays the way it does: a roaster cannot set bean temperature
## directly. Gas heats the drum, the drum heats the beans, and both lag. The
## player therefore controls a slow system and has to act ahead of the
## curve, exactly as on a real machine. The roast is compressed to about a
## minute; the landmarks are real: beans yellow at 150 C, first crack at
## 196 C, and the time after first crack should be 20 to 25 percent of the
## whole roast.

const DRY_END := 150.0
const FIRST_CRACK := 196.0
const SCORCH := 226.0
const TIME_LIMIT := 95.0
const HEAT_GAIN := 0.02          # how fast beans follow the drum
const DRUM_GAIN := 0.45          # how fast the drum follows the gas
const STEP := 0.2                # seconds between stored curve samples

const GRAPH := Rect2(560, 128, 650, 400)
const GRAPH_TIME := 90.0
const GRAPH_LO := 80.0
const GRAPH_HI := 235.0
const GAS_BAR := Rect2(452, 150, 46, 356)
const DRUM := Vector2(236, 330)

var gas := 0.5               # starts low: the first decision is to bring the heat up
var drum_temp := 205.0
var bean_temp := 90.0
var rate := 0.0                  # rate of rise, C per second
var trace := PackedVector2Array()  # the player's curve as (time, temp)
var target := PackedFloat32Array() # reference curve sampled every STEP
var target_crack := 0.0
var target_drop := 0.0
var target_drop_temp := 0.0
var crack_time := -1.0
var error_sum := 0.0
var error_n := 0
var sample_in := 0.0
var dragging := false
var drop_button: Button
var steam: CPUParticles2D


func _setup() -> void:
	station_id = "roast"
	how_to = [
		"Set the gas with W and S (or drag the gas bar). Heat arrives late, so act early.",
		"Keep your curve inside the brass band on the graph.",
		"After first crack, ease the gas and drop with Space at the flag.",
	]
	fact = "Development time, the stretch after first crack, should be 20 to 25% of the roast."
	_build_target()


## Runs the same simulation with a textbook gas plan to get the target
## curve, so the goal is always something the machine can really do.
func _build_target() -> void:
	var state := Vector2(205.0, 90.0)
	var t := 0.0
	var crack := -1.0
	while t < TIME_LIMIT:
		var plan := 0.9
		if state.y >= FIRST_CRACK:
			plan = 0.5
		elif state.y >= DRY_END:
			plan = 0.7
		state = _simulate(state, plan, STEP)
		t += STEP
		target.append(state.y)
		if crack < 0.0 and state.y >= FIRST_CRACK:
			crack = t
		if crack > 0.0 and target_drop == 0.0 and (t - crack) / t >= 0.225:
			target_crack = crack
			target_drop = t
			target_drop_temp = state.y


## One step of the roaster model. x is drum temperature, y is bean temperature.
func _simulate(state: Vector2, gas_level: float, dt: float) -> Vector2:
	var drum_goal := 150.0 + 170.0 * gas_level
	state.x += (drum_goal - state.x) * DRUM_GAIN * dt
	state.y += (state.x - state.y) * HEAT_GAIN * dt
	return state


func _target_at(t: float) -> float:
	if t >= target_drop:
		return target_drop_temp
	var i := clampi(int(t / STEP), 0, target.size() - 1)
	return target[i]


func _build_stage() -> void:
	drop_button = Style.button("Drop the roast   [Space]", true)
	drop_button.position = Vector2(86, 590)
	drop_button.size = Vector2(300, 54)
	drop_button.pressed.connect(_drop)
	c.add_child(drop_button)
	steam = Style.steam(10)
	steam.position = DRUM + Vector2(0, -190)
	steam.emitting = false
	c.add_child(steam)


func _begin() -> void:
	steam.emitting = true
	trace.append(Vector2(0.0, bean_temp))


func _tick(delta: float) -> void:
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		gas += 0.7 * delta
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		gas -= 0.7 * delta
	gas = clampf(gas, 0.0, 1.0)

	var before := bean_temp
	var state := _simulate(Vector2(drum_temp, bean_temp), gas, delta)
	drum_temp = state.x
	bean_temp = state.y
	rate = lerpf(rate, (bean_temp - before) / maxf(delta, 0.0001), 0.1)

	sample_in -= delta
	if sample_in <= 0.0:
		sample_in = STEP
		trace.append(Vector2(elapsed, bean_temp))
		error_sum += absf(bean_temp - _target_at(elapsed))
		error_n += 1

	if crack_time < 0.0 and bean_temp >= FIRST_CRACK:
		crack_time = elapsed
		shake(4.0)
		float_text(DRUM + Vector2(0, -70), "First crack", Style.BRASS)
	# First crack is audible for several seconds as beans pop one by one.
	if crack_time >= 0.0 and elapsed - crack_time < 9.0 and randf() < delta * 7.0:
		Audio.play("crack", randf_range(0.4, 0.9), 0.25)

	Audio.loop_level("roar", 0.08 + gas * 0.45, 0.8 + gas * 0.4)
	set_status("%s   bean %d C   rise %+.1f C/s   %s" % [_clock(elapsed), roundi(bean_temp), rate, _phase_name()])

	if bean_temp >= SCORCH:
		_end("scorched")
	elif elapsed >= TIME_LIMIT:
		_end("stalled")


func _pointer(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = event.pressed and GAS_BAR.grow(16.0).has_point(event.position)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			gas = clampf(gas + 0.04, 0.0, 1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			gas = clampf(gas - 0.04, 0.0, 1.0)
	if dragging and (event is InputEventMouseMotion or event is InputEventMouseButton):
		gas = clampf(1.0 - (event.position.y - GAS_BAR.position.y) / GAS_BAR.size.y, 0.0, 1.0)


func _key(event: InputEventKey) -> void:
	if event.physical_keycode == KEY_SPACE:
		_drop()


func _drop() -> void:
	if phase == Phase.PLAYING:
		_end("dropped")


func _development() -> float:
	if crack_time < 0.0:
		return 0.0
	return (elapsed - crack_time) / elapsed


func _end(how: String) -> void:
	steam.emitting = false
	Audio.play("drop")
	shake(8.0)
	var avg_error := error_sum / maxf(1.0, float(error_n))
	var dev := _development()
	# 50 points for holding the curve, 30 for development time, 20 for
	# hitting the drop temperature. Each has a tolerance before it decays.
	var track_pts := 50.0 * clampf(1.0 - (avg_error - 1.5) / 10.0, 0.0, 1.0)
	var dev_pts := 30.0 * clampf(1.0 - maxf(0.0, absf(dev - 0.225) - 0.025) / 0.10, 0.0, 1.0)
	var temp_pts := 20.0 * clampf(1.0 - maxf(0.0, absf(bean_temp - target_drop_temp) - 2.0) / 9.0, 0.0, 1.0)
	var score := track_pts + dev_pts + temp_pts
	var verdict := "A sweet, even roast. Dropped right on the mark."
	if how == "scorched":
		score = minf(score, 20.0)
		verdict = "Scorched. The beans ran away past second crack."
	elif how == "stalled":
		score = minf(score, 25.0)
		verdict = "Stalled. The roast baked without finishing."
	elif crack_time < 0.0:
		score = track_pts * 0.6
		verdict = "Underdeveloped. Dropped before first crack: grassy and sour."
	elif dev < 0.15:
		verdict = "A little underdeveloped. Sharp and thin in the cup."
	elif dev > 0.32:
		verdict = "Baked. Too long after first crack flattens the cup."
	elif score < 70.0:
		verdict = "Drinkable, but the curve wandered."
	finish(score, verdict, [
		"Curve tracking   %.1f C off on average" % avg_error,
		"First crack      %s" % (_clock(crack_time) if crack_time >= 0.0 else "not reached"),
		"Development      %d%%   (target 20 to 25%%)" % roundi(dev * 100.0),
		"Drop temp        %d C  (target %d C)" % [roundi(bean_temp), roundi(target_drop_temp)],
	])


func _phase_name() -> String:
	if crack_time >= 0.0:
		return "development %d%%" % roundi(_development() * 100.0)
	if bean_temp >= DRY_END:
		return "browning"
	return "drying"


func _clock(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]


# --- drawing ---------------------------------------------------------------

func _gx(t: float) -> float:
	return GRAPH.position.x + clampf(t / GRAPH_TIME, 0.0, 1.0) * GRAPH.size.x


func _gy(temp: float) -> float:
	return GRAPH.end.y - clampf((temp - GRAPH_LO) / (GRAPH_HI - GRAPH_LO), 0.0, 1.0) * GRAPH.size.y


func _draw_stage() -> void:
	_draw_roaster()
	_draw_gas_bar()
	_draw_graph()


func _draw_roaster() -> void:
	# Stand and burner box.
	c.draw_rect(Rect2(DRUM.x - 120, DRUM.y + 150, 240, 64), Style.IRON)
	c.draw_rect(Rect2(DRUM.x - 120, DRUM.y + 150, 240, 64), Style.BRASS_DARK, false, 1.0)
	c.draw_rect(Rect2(DRUM.x - 104, DRUM.y + 214, 16, 34), Style.IRON)
	c.draw_rect(Rect2(DRUM.x + 88, DRUM.y + 214, 16, 34), Style.IRON)
	# Burner flames through the slot: blue at the base like a gas flame,
	# and their height is the gas setting.
	var slot := Rect2(DRUM.x - 96, DRUM.y + 166, 192, 34)
	c.draw_rect(slot, Color(0.02, 0.02, 0.02))
	for i in 9:
		var fx := slot.position.x + 16.0 + i * 20.0
		var h := gas * (22.0 + 6.0 * sin(elapsed * 17.0 + i * 1.7))
		if h > 1.0:
			c.draw_colored_polygon(PackedVector2Array([Vector2(fx - 6, slot.end.y), Vector2(fx + 6, slot.end.y), Vector2(fx, slot.end.y - h)]), Color(1.0, 0.62, 0.2))
			c.draw_colored_polygon(PackedVector2Array([Vector2(fx - 4, slot.end.y), Vector2(fx + 4, slot.end.y), Vector2(fx, slot.end.y - h * 0.5)]), Color(0.35, 0.6, 1.0))
	# Bean hopper and exhaust stack on top.
	c.draw_colored_polygon(PackedVector2Array([DRUM + Vector2(-58, -214), DRUM + Vector2(58, -214), DRUM + Vector2(26, -150), DRUM + Vector2(-26, -150)]), Style.IRON_LIGHT)
	# Drum face plate with a brass rim.
	c.draw_circle(DRUM + Vector2(0, 6), 158.0, Color(0, 0, 0, 0.4))
	c.draw_circle(DRUM, 156.0, Style.IRON)
	c.draw_arc(DRUM, 153.0, 0.0, TAU, 96, Style.BRASS, 5.0, true)
	for i in 8:  # face plate bolts
		c.draw_circle(DRUM + Vector2.from_angle(TAU * i / 8.0 + 0.39) * 132.0, 4.5, Style.BRASS_DARK)
	# Sight glass: the beans tumble and change colour with temperature.
	c.draw_circle(DRUM, 78.0, Color(0.03, 0.025, 0.02))
	var bean_col := Style.roast_color(bean_temp)
	for i in 16:
		var a := i * 2.4 + elapsed * (1.6 if phase == Phase.PLAYING else 0.0)
		var r := 20.0 + fmod(i * 23.0, 44.0)
		Style.draw_bean(c, DRUM + Vector2(cos(a) * r, sin(a) * r * 0.9 + 8.0), a * 1.3, 0.62, "good", 0.0, bean_col)
	c.draw_arc(DRUM, 80.0, 0.0, TAU, 64, Style.BRASS, 6.0, true)
	# Trier handle (the sampling scoop every drum roaster has).
	c.draw_line(DRUM + Vector2(98, 70), DRUM + Vector2(150, 96), Style.STEEL, 6.0, true)
	c.draw_circle(DRUM + Vector2(154, 98), 9.0, Style.WALNUT_LIGHT)
	# Temperature plate.
	var plate := Rect2(DRUM.x - 92, DRUM.y + 96, 184, 40)
	c.draw_rect(plate, Color(0.02, 0.02, 0.02))
	c.draw_rect(plate, Style.BRASS_DARK, false, 1.0)
	Style.text(c, plate.position + Vector2(0, 28), "%d C" % roundi(bean_temp), 24, Style.BRASS, Style.mono(), HORIZONTAL_ALIGNMENT_CENTER, plate.size.x)


func _draw_gas_bar() -> void:
	Style.text(c, GAS_BAR.position + Vector2(-20, -14), "GAS", 13, Style.BRASS, Style.sans_bold(), HORIZONTAL_ALIGNMENT_CENTER, GAS_BAR.size.x + 40)
	Style.draw_panel(c, GAS_BAR, Color(0.02, 0.02, 0.02))
	var fill_h := GAS_BAR.size.y * gas
	c.draw_rect(Rect2(GAS_BAR.position.x + 4, GAS_BAR.end.y - fill_h, GAS_BAR.size.x - 8, fill_h), Color(0.95, 0.52, 0.16))
	for i in 11:  # 10% graduations
		var y := GAS_BAR.end.y - GAS_BAR.size.y * i / 10.0
		c.draw_line(Vector2(GAS_BAR.end.x + 4, y), Vector2(GAS_BAR.end.x + (12 if i % 5 == 0 else 8), y), Style.MUTED, 1.0)
	# Brass handle at the current setting.
	var hy := GAS_BAR.end.y - fill_h
	c.draw_rect(Rect2(GAS_BAR.position.x - 8, hy - 5, GAS_BAR.size.x + 16, 10), Style.BRASS)
	Style.text(c, Vector2(GAS_BAR.position.x - 20, GAS_BAR.end.y + 26), "%d%%" % roundi(gas * 100.0), 16, Style.CREAM, Style.mono(), HORIZONTAL_ALIGNMENT_CENTER, GAS_BAR.size.x + 40)
	Style.text(c, Vector2(GAS_BAR.position.x - 40, GAS_BAR.end.y + 48), "W / S", 13, Style.MUTED, null, HORIZONTAL_ALIGNMENT_CENTER, GAS_BAR.size.x + 80)


func _draw_graph() -> void:
	Style.draw_panel(c, GRAPH.grow(16.0), Color(0.045, 0.04, 0.038, 0.96))
	# Grid with temperature and time labels.
	for temp in range(100, 240, 20):
		var y := _gy(temp)
		c.draw_line(Vector2(GRAPH.position.x, y), Vector2(GRAPH.end.x, y), Color(1, 1, 1, 0.06), 1.0)
		Style.text(c, Vector2(GRAPH.position.x + 4, y - 4), str(temp), 11, Style.MUTED, Style.mono())
	for secs in range(0, int(GRAPH_TIME) + 1, 15):
		var x := _gx(secs)
		c.draw_line(Vector2(x, GRAPH.position.y), Vector2(x, GRAPH.end.y), Color(1, 1, 1, 0.05), 1.0)
		Style.text(c, Vector2(x - 30, GRAPH.end.y + 14), _clock(secs), 11, Style.MUTED, Style.mono(), HORIZONTAL_ALIGNMENT_CENTER, 60.0)
	# The two landmarks every roaster watches for.
	for mark in [[DRY_END, "dry end 150"], [FIRST_CRACK, "first crack 196"]]:
		var y: float = _gy(mark[0])
		c.draw_dashed_line(Vector2(GRAPH.position.x, y), Vector2(GRAPH.end.x, y), Color(Style.BRASS, 0.5), 1.0, 6.0)
		Style.text(c, Vector2(GRAPH.end.x - 204, y - 5), mark[1], 12, Style.BRASS, null, HORIZONTAL_ALIGNMENT_RIGHT, 200.0)

	# Target band (4 C either side of the reference) up to the drop point.
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	var mid := PackedVector2Array()
	var count := int(target_drop / STEP)
	for i in range(0, count + 1, 3):
		var t := i * STEP
		var temp := target[mini(i, target.size() - 1)]
		upper.append(Vector2(_gx(t), _gy(temp + 4.0)))
		lower.append(Vector2(_gx(t), _gy(temp - 4.0)))
		mid.append(Vector2(_gx(t), _gy(temp)))
	for i in upper.size() - 1:
		c.draw_colored_polygon(PackedVector2Array([upper[i], upper[i + 1], lower[i + 1], lower[i]]), Color(Style.BRASS, 0.20))
	c.draw_polyline(mid, Color(Style.BRASS, 0.55), 1.0, true)
	# Drop flag.
	var flag := Vector2(_gx(target_drop), _gy(target_drop_temp))
	c.draw_line(flag, flag + Vector2(0, -34), Style.BRASS, 2.0)
	c.draw_colored_polygon(PackedVector2Array([flag + Vector2(0, -34), flag + Vector2(22, -27), flag + Vector2(0, -20)]), Style.BRASS)
	Style.text(c, flag + Vector2(28, -22), "drop", 13, Style.BRASS, Style.sans_bold())

	# The player's curve.
	if trace.size() >= 2:
		var line := PackedVector2Array()
		for p in trace:
			line.append(Vector2(_gx(p.x), _gy(p.y)))
		c.draw_polyline(line, Style.CREAM, 2.5, true)
	var head := Vector2(_gx(elapsed), _gy(bean_temp))
	c.draw_circle(head, 5.0, Style.CREAM)
	if crack_time >= 0.0:
		var cx := _gx(crack_time)
		c.draw_line(Vector2(cx, _gy(FIRST_CRACK) - 8), Vector2(cx, _gy(FIRST_CRACK) + 8), Style.CREAM, 2.0)

	Style.text(c, Vector2(GRAPH.position.x, GRAPH.position.y - 26), "ROAST LOG", 12, Style.BRASS, Style.sans_bold())
	Style.text(c, Vector2(GRAPH.end.x - 300, GRAPH.position.y - 26), "brass band = target   cream line = you", 12, Style.MUTED, null, HORIZONTAL_ALIGNMENT_RIGHT, 300.0)
