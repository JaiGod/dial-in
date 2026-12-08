extends Control
## Shift summary: the cupping card.
##
## A full shift ends the way a real coffee is judged: on a cupping form.
## Each station feeds the attribute it actually affects in the cup, and the
## total uses the real 100-point scale where 80 marks specialty grade.

var _cupping := 0.0
var _is_best := false


func _ready() -> void:
	add_child(Backdrop.new())
	_cupping = Game.cupping_score()
	# Only a completed shift counts toward the record.
	if Game.shift_active and Game.shift_scores.size() == Game.STATIONS.size():
		_is_best = Save.submit_shift(_cupping)
	Game.shift_active = false
	Audio.play("fanfare" if _cupping >= 80.0 else "good")
	_build()


func _verdict() -> String:
	if _cupping >= 90.0:
		return "Outstanding. A coffee people would queue for."
	if _cupping >= 85.0:
		return "Excellent. Clean, sweet and well made."
	if _cupping >= 80.0:
		return "Specialty grade. You can put this on the menu."
	if _cupping >= 70.0:
		return "Commercial grade. One station let the cup down."
	return "Below grade. Practise the weak stations and work another shift."


func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Style.box(Color(0.105, 0.065, 0.04, 0.97), Style.BRASS_DARK, 1, 40))
	card.custom_minimum_size = Vector2(760, 0)
	center.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	card.add_child(col)

	col.add_child(Style.eyebrow("End of shift  ·  cupping card"))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 26)
	col.add_child(head)
	var number := Style.label("50.0", 104, Style.CREAM, Style.font("Fraunces", 700))
	head.add_child(number)
	create_tween().tween_method(func(v: float) -> void: number.text = "%.1f" % v, 50.0, _cupping, 1.1).set_ease(Tween.EASE_OUT)
	var side := VBoxContainer.new()
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 6)
	head.add_child(side)
	side.add_child(Style.label("out of 100", 16, Style.MUTED, Style.mono()))
	if _is_best:
		side.add_child(Style.eyebrow("New best shift", Style.GOOD))
	else:
		side.add_child(Style.label("Best shift: %.1f" % Save.best_cupping, 15, Style.MUTED, Style.mono()))
	var verdict := Style.label(_verdict(), 22, Style.BRASS, Style.serif())
	col.add_child(verdict)

	# One row per station: cupping attribute, station, bar, score.
	var rows := Control.new()
	rows.custom_minimum_size = Vector2(680, Game.STATIONS.size() * 46 + 8)
	rows.draw.connect(func() -> void:
		for i in Game.STATIONS.size():
			var info: Dictionary = Game.STATIONS[i]
			var score := float(Game.shift_scores.get(info["id"], 0.0))
			var y := 30.0 + i * 46.0
			rows.draw_line(Vector2(0, y - 26), Vector2(680, y - 26), Color(1, 1, 1, 0.08), 1.0)
			Style.text(rows, Vector2(0, y), info["cupping"], 19, Style.CREAM, Style.serif())
			Style.text(rows, Vector2(170, y), "from " + info["title"], 14, Style.MUTED)
			var bar := Rect2(300, y - 13, 300, 12)
			rows.draw_rect(bar, Style.IRON)
			rows.draw_rect(Rect2(bar.position, Vector2(bar.size.x * score / 100.0, bar.size.y)), Style.GOOD if score >= 75.0 else Style.BRASS)
			# Tick at 60: the station average that reaches specialty grade.
			rows.draw_line(Vector2(bar.position.x + bar.size.x * 0.6, bar.position.y - 4), Vector2(bar.position.x + bar.size.x * 0.6, bar.end.y + 4), Style.CREAM, 1.0)
			Style.text(rows, Vector2(620, y), "%d" % roundi(score), 18, Style.CREAM, Style.mono(), HORIZONTAL_ALIGNMENT_RIGHT, 60.0))
	col.add_child(rows)
	col.add_child(Style.label("The white tick marks the average needed for specialty grade (80).", 13, Style.MUTED))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	col.add_child(buttons)
	var menu := Style.button("Back to menu")
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.pressed.connect(Game.to_menu)
	buttons.add_child(menu)
	var again := Style.button("Work another shift", true)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.pressed.connect(Game.start_shift)
	buttons.add_child(again)
