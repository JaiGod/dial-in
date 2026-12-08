extends Control
## Main menu: start a full shift, practise one station, set volumes.
##
## The station list doubles as the progress screen: each row shows the best
## score and the cups earned, so there is no separate "stats" page to find.

const CREDIT := "Music: \"Lobby Time\" and \"Bossa Antigua\" by Kevin MacLeod (incompetech.com), CC BY 4.0"


func _ready() -> void:
	var backdrop := Backdrop.new()
	backdrop.light_at = Vector2(0.28, 0.4)
	add_child(backdrop)
	_build_title()
	_build_stations()
	_build_footer()
	# Steam drifting up behind the title: the only moving thing on the page.
	var steam := Style.steam(18)
	steam.position = Vector2(470, 300)
	steam.emission_sphere_radius = 40.0
	add_child(steam)
	move_child(steam, 1)


func _build_title() -> void:
	var eyebrow := Style.eyebrow("A bean-to-cup coffee game")
	eyebrow.position = Vector2(84, 132)
	add_child(eyebrow)
	var title := Style.label("Dial In", 118, Style.CREAM, Style.font("Fraunces", 700))
	title.position = Vector2(78, 140)
	add_child(title)
	var tag := Style.label("Take one coffee from green bean to finished cup.\nSort it, roast it, pull it, pour it. Then taste what you made.", 19, Style.MUTED)
	tag.position = Vector2(84, 296)
	tag.add_theme_constant_override("line_spacing", 6)
	add_child(tag)

	var shift := Style.button("Start a full shift", true)
	shift.position = Vector2(84, 392)
	shift.size = Vector2(300, 58)
	shift.add_theme_font_size_override("font_size", 20)
	shift.pressed.connect(Game.start_shift)
	add_child(shift)

	var record := "No shift finished yet. Specialty grade starts at 80."
	if Save.shifts > 0:
		record = "Best cupping score %.1f   ·   %d shift%s worked" % [Save.best_cupping, Save.shifts, "" if Save.shifts == 1 else "s"]
	var best := Style.label(record, 15, Style.BRASS, Style.mono())
	best.position = Vector2(84, 466)
	add_child(best)

	if not OS.has_feature("web"):
		var quit := Style.button("Quit")
		quit.position = Vector2(400, 392)
		quit.size = Vector2(110, 58)
		quit.pressed.connect(func() -> void: get_tree().quit())
		add_child(quit)


func _build_stations() -> void:
	var heading := Style.eyebrow("Stations  ·  practise one")
	heading.position = Vector2(680, 132)
	add_child(heading)
	for i in Game.STATIONS.size():
		add_child(_station_row(Game.STATIONS[i], Vector2(680, 164 + i * 104)))


## One clickable row: icon, name, what you do, best score and cups.
func _station_row(info: Dictionary, at: Vector2) -> Button:
	var id: String = info["id"]
	var row := Button.new()
	row.position = at
	row.size = Vector2(520, 92)
	row.focus_mode = Control.FOCUS_NONE
	var normal := Style.box(Color(0.07, 0.045, 0.03, 0.80), Style.BRASS_DARK, 1, 0)
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(0.13, 0.08, 0.05, 0.94)
	hover.border_color = Style.BRASS
	row.add_theme_stylebox_override("normal", normal)
	row.add_theme_stylebox_override("hover", hover)
	row.add_theme_stylebox_override("pressed", hover)
	Style.wire_hover(row, 1.015)
	row.pressed.connect(func() -> void:
		Audio.play("click")
		Game.play_single(id))

	var best := Save.best_for(id)
	var cups := Save.cups(best)
	var art := Control.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(func() -> void:
		Style.draw_station_icon(art, id, Vector2(48, 46), Style.BRASS)
		art.draw_line(Vector2(92, 18), Vector2(92, 74), Color(Style.BRASS_DARK, 0.7), 1.0)
		for k in 3:
			Style.draw_cup(art, Vector2(412 + k * 38, 28), 0.8, k < cups))
	row.add_child(art)

	var name_label := Style.label(info["title"], 28, Style.CREAM, Style.serif())
	name_label.position = Vector2(110, 10)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_label)
	var sub := Style.label(info["sub"], 13, Style.BRASS, Style.sans_bold())
	sub.position = Vector2(196, 24)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(sub)
	var line := Style.label(info["line"], 13, Style.MUTED)
	line.position = Vector2(110, 56)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	var score_text := "best %d" % roundi(best) if Save.plays.has(id) else ""
	var score := Style.label(score_text, 14, Style.CREAM if Save.plays.has(id) else Style.MUTED, Style.mono())
	score.position = Vector2(292, 17)
	score.size = Vector2(90, 20)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(score)
	return row


func _build_footer() -> void:
	var rule := ColorRect.new()
	rule.color = Color(Style.BRASS_DARK, 0.6)
	rule.position = Vector2(84, 612)
	rule.size = Vector2(1116, 1)
	add_child(rule)
	_volume_slider("Music", Vector2(84, 640), Save.music_volume, func(v: float) -> void: Save.music_volume = v)
	_volume_slider("Effects", Vector2(330, 640), Save.sfx_volume, func(v: float) -> void: Save.sfx_volume = v)
	var credit := Style.label(CREDIT, 13, Style.MUTED)
	credit.position = Vector2(600, 640)
	credit.size = Vector2(600, 20)
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(credit)


func _volume_slider(text: String, at: Vector2, value: float, setter: Callable) -> void:
	var caption := Style.label(text, 14, Style.MUTED)
	caption.position = at
	add_child(caption)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = value
	slider.position = at + Vector2(70, 0)
	slider.size = Vector2(140, 20)
	slider.focus_mode = Control.FOCUS_NONE
	var track := Style.box(Style.IRON, Style.BRASS_DARK, 1, 0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := Style.box(Style.BRASS, Style.BRASS, 0, 0)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	slider.value_changed.connect(func(v: float) -> void:
		setter.call(v)
		Audio.apply_volumes())
	# Save once when the drag ends, and play a tick so the level can be heard.
	slider.drag_ended.connect(func(_changed: bool) -> void:
		Save.write()
		Audio.play("tick"))
	add_child(slider)
