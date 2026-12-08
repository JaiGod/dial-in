class_name Station
extends Control
## Station: the shared frame every minigame runs inside.
##
## It owns everything that should feel identical across stations: the
## counter backdrop, the top bar, the briefing card, the countdown, screen
## shake, and the result card that saves the score. A minigame only
## overrides the five hooks at the bottom of this file and draws on `c`.

enum Phase { BRIEFING, COUNTDOWN, PLAYING, DONE }

## Set these in _setup().
var station_id := ""
var how_to: Array = []        # short instruction lines for the briefing card
var fact := ""                # one line of real coffee knowledge

var phase: int = Phase.BRIEFING
var elapsed := 0.0            # seconds of play
var c: Control                # the stage: minigames draw and take input here

var _info: Dictionary
var _shake := 0.0
var _status: Label
var _overlay: Control
var _count_label: Label
var _floaters: Array = []     # floating feedback text: [pos, text, color, age]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_setup()
	_info = Game.station(station_id)
	add_child(Backdrop.new())

	c = Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.draw.connect(_on_stage_draw)
	c.gui_input.connect(_on_stage_input)
	add_child(c)

	_build_top_bar()
	_build_stage()
	_show_briefing()


func _process(delta: float) -> void:
	# Screen shake: a decaying random offset applied to the stage only, so
	# the top bar stays readable.
	if _shake > 0.05:
		_shake = lerpf(_shake, 0.0, minf(1.0, delta * 14.0))
		c.position = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake
	else:
		c.position = Vector2.ZERO
	if phase == Phase.PLAYING:
		elapsed += delta
		_tick(delta)
	for f in _floaters:
		f[3] += delta
	_floaters = _floaters.filter(func(f: Array) -> bool: return f[3] < 0.9)
	c.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if phase == Phase.PLAYING and event is InputEventKey and event.pressed and not event.echo:
		_key(event)


# --- services for minigames -------------------------------------------------

func shake(strength: float) -> void:
	_shake = maxf(_shake, strength)


func set_status(text: String) -> void:
	_status.text = text


## Floating feedback text that rises and fades from a point on the stage.
func float_text(pos: Vector2, text: String, color: Color) -> void:
	_floaters.append([pos, text, color, 0.0])


## Ends the run: saves the score and shows the result card.
## `lines` are the breakdown rows shown under the score.
func finish(score: float, verdict: String, lines: Array) -> void:
	if phase == Phase.DONE:
		return
	phase = Phase.DONE
	score = clampf(score, 0.0, 100.0)
	Audio.stop_loops()
	var is_best := Save.submit(station_id, score)
	Game.station_done(station_id, score)
	await get_tree().create_timer(0.8).timeout
	_show_result(score, verdict, lines, is_best)


# --- frame -----------------------------------------------------------------

func _build_top_bar() -> void:
	var bar := Panel.new()
	bar.add_theme_stylebox_override("panel", Style.box(Color(0.05, 0.03, 0.02, 0.82), Color(0, 0, 0, 0), 0, 0))
	bar.position = Vector2.ZERO
	bar.size = Vector2(1280, 64)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var rule := ColorRect.new()
	rule.color = Style.BRASS_DARK
	rule.position = Vector2(0, 64)
	rule.size = Vector2(1280, 1)
	add_child(rule)

	var number := Style.eyebrow("Station %d of %d" % [Game.station_number(station_id), Game.STATIONS.size()])
	number.position = Vector2(32, 12)
	add_child(number)
	var title := Style.label("%s  ·  %s" % [_info["title"], _info["sub"]], 22, Style.CREAM, Style.serif())
	title.position = Vector2(32, 28)
	add_child(title)

	_status = Style.label("", 17, Style.CREAM, Style.mono())
	_status.position = Vector2(380, 20)
	_status.size = Vector2(700, 28)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_status)

	var quit := Style.button("Menu")
	quit.custom_minimum_size = Vector2(96, 38)
	quit.position = Vector2(1152, 13)
	quit.pressed.connect(Game.to_menu)
	add_child(quit)


func _dim() -> Control:
	if _overlay != null:
		_overlay.queue_free()
	_overlay = ColorRect.new()
	_overlay.color = Color(0.03, 0.018, 0.01, 0.74)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.offset_top = 65
	add_child(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Style.box(Color(0.105, 0.065, 0.04, 0.98), Style.BRASS_DARK, 1, 34))
	card.custom_minimum_size = Vector2(600, 0)
	center.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)
	# Cards slide up and fade in.
	_overlay.modulate.a = 0.0
	card.position.y += 18
	create_tween().tween_property(_overlay, "modulate:a", 1.0, 0.22)
	return col


func _show_briefing() -> void:
	var col := _dim()
	col.add_child(Style.eyebrow("Station %d  ·  %s" % [Game.station_number(station_id), _info["sub"]]))
	col.add_child(Style.label(_info["title"], 54, Style.CREAM, Style.serif()))
	var line := Style.label(_info["line"], 18, Style.MUTED)
	col.add_child(line)
	col.add_child(_spacer(6))
	for text in how_to:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var dash := ColorRect.new()
		dash.color = Style.BRASS
		dash.custom_minimum_size = Vector2(14, 2)
		dash.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dash)
		var l := Style.label(text, 17)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(500, 0)
		row.add_child(l)
		col.add_child(row)
	if fact != "":
		col.add_child(_spacer(4))
		var f := Style.label(fact, 15, Style.BRASS)
		f.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		f.custom_minimum_size = Vector2(520, 0)
		col.add_child(f)
	col.add_child(_spacer(10))
	var start := Style.button("Start", true)
	start.pressed.connect(_start_countdown)
	col.add_child(start)


func _start_countdown() -> void:
	if phase != Phase.BRIEFING:
		return
	phase = Phase.COUNTDOWN
	_overlay.queue_free()
	_overlay = null
	_count_label = Style.label("3", 150, Style.CREAM, Style.serif())
	_count_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_count_label)
	for n in [3, 2, 1]:
		_count_label.text = str(n)
		_count_label.modulate.a = 1.0
		Audio.play("tick", 1.0, 0.0)
		create_tween().tween_property(_count_label, "modulate:a", 0.25, 0.42)
		await get_tree().create_timer(0.45).timeout
	_count_label.queue_free()
	Audio.play("go", 1.0, 0.0)
	phase = Phase.PLAYING
	elapsed = 0.0
	_begin()


func _show_result(score: float, verdict: String, lines: Array, is_best: bool) -> void:
	var cups := Save.cups(score)
	Audio.play("fanfare" if cups >= 2 else "good")
	var col := _dim()
	col.add_child(Style.eyebrow("%s  ·  result" % _info["title"]))

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 22)
	col.add_child(head)
	var number := Style.label("0", 92, Style.CREAM, Style.serif())
	head.add_child(number)
	# Count the score up so the result lands with some weight.
	create_tween().tween_method(func(v: float) -> void: number.text = "%d" % roundi(v), 0.0, score, 0.7).set_ease(Tween.EASE_OUT)

	var side := VBoxContainer.new()
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 8)
	head.add_child(side)
	var token := Control.new()
	token.custom_minimum_size = Vector2(150, 36)
	token.draw.connect(func() -> void:
		for i in 3:
			Style.draw_cup(token, Vector2(20 + i * 48, 16), 1.15, i < cups))
	side.add_child(token)
	if is_best:
		side.add_child(Style.eyebrow("New personal best", Style.GOOD))
	else:
		side.add_child(Style.label("Best: %d" % roundi(Save.best_for(station_id)), 15, Style.MUTED))

	var v := Style.label(verdict, 21, Style.BRASS, Style.serif())
	v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.custom_minimum_size = Vector2(520, 0)
	col.add_child(v)
	col.add_child(_spacer(2))
	for text in lines:
		var l := Style.label(str(text), 16, Style.CREAM, Style.mono())
		col.add_child(l)
	col.add_child(_spacer(12))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	var again := Style.button("Try again")
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.pressed.connect(func() -> void: Game.goto(_info["scene"]))
	row.add_child(again)
	var next_text := "Back to menu"
	if Game.shift_active:
		next_text = "Cupping card" if Game.shift_index == Game.STATIONS.size() - 1 else "Next station"
	var next := Style.button(next_text, true)
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next.pressed.connect(Game.advance)
	row.add_child(next)


func _spacer(h: float) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, h)
	return s


func _on_stage_draw() -> void:
	_draw_stage()
	for f in _floaters:
		var k: float = f[3] / 0.9
		var col: Color = f[2]
		col.a = 1.0 - k * k
		Style.text(c, f[0] + Vector2(-100, -34.0 * k), f[1], 17, col, Style.sans_bold(), HORIZONTAL_ALIGNMENT_CENTER, 200.0)


func _on_stage_input(event: InputEvent) -> void:
	if phase == Phase.PLAYING:
		_pointer(event)


# --- hooks for minigames ----------------------------------------------------

## Set station_id, how_to and fact. Runs before anything is built.
func _setup() -> void:
	pass

## Add child nodes (buttons, particles) to the stage `c`.
func _build_stage() -> void:
	pass

## Play has started (after the countdown).
func _begin() -> void:
	pass

## Called every frame while playing.
func _tick(_delta: float) -> void:
	pass

## Draw the station on `c` (called every frame, in every phase).
func _draw_stage() -> void:
	pass

## Mouse and touch events on the stage while playing.
func _pointer(_event: InputEvent) -> void:
	pass

## Key presses while playing.
func _key(_event: InputEventKey) -> void:
	pass
