extends Station
## Sort: green coffee grading on a sorting belt.
##
## Why it plays the way it does: real graders pull defects by eye from a
## moving stream, and one full-black or full-sour bean is enough to fail a
## specialty lot. So the skill here is recognition under rising speed, and
## the two mistakes are punished differently: a defect that slips through
## hurts the lot, a good bean thrown away wastes coffee.

const DURATION := 45.0
const BELT := Rect2(150, 236, 900, 288)
const ROWS := 6
const DEFECTS := ["black", "sour", "broken", "insect", "shell"]
const NAMES := {
	"black": "Full black", "sour": "Full sour", "broken": "Broken",
	"insect": "Insect damage", "shell": "Shell",
}


class Bean:
	var pos: Vector2
	var rot: float
	var kind: String
	var tint: float
	var flicked := false
	var vel := Vector2.ZERO
	var age := 0.0


var beans: Array[Bean] = []
var spawn_in := 0.0
var last_row := -1
var belt_scroll := 0.0
var bin_flash := 0.0
var caught := 0
var slipped := 0
var wasted := 0
var total_defects := 0
var ending := false


func _setup() -> void:
	station_id = "sort"
	how_to = [
		"Click a defective bean to flick it into the reject tray.",
		"Leave the good beans alone. Each one you throw out costs you.",
		"The belt speeds up. The legend under it shows what to look for.",
	]
	fact = "Specialty grade allows zero full-black or full-sour beans in a 350 g sample."


func _tick(delta: float) -> void:
	var k := clampf(elapsed / DURATION, 0.0, 1.0)
	var speed := lerpf(170.0, 340.0, k)
	belt_scroll += speed * delta
	bin_flash = maxf(0.0, bin_flash - delta * 2.5)

	spawn_in -= delta
	if spawn_in <= 0.0 and elapsed < DURATION:
		_spawn()
		spawn_in = lerpf(0.52, 0.25, k)

	for i in range(beans.size() - 1, -1, -1):
		var b := beans[i]
		if b.flicked:
			b.age += delta
			b.pos += b.vel * delta
			b.rot += 11.0 * delta
			if b.age > 0.4:
				beans.remove_at(i)
			continue
		b.pos.x += speed * delta
		if b.pos.x > BELT.end.x + 24.0:
			# The bean has dropped into the lot. A defect here is the costly miss.
			if b.kind != "good":
				slipped += 1
				bin_flash = 1.0
				shake(5.0)
				Audio.play("bad")
				float_text(Vector2(BELT.end.x + 70, BELT.position.y + 40), NAMES[b.kind] + " got through", Style.BAD)
			beans.remove_at(i)

	var left := maxf(0.0, DURATION - elapsed)
	set_status("%02d s    caught %d    slipped %d    wasted %d" % [ceili(left), caught, slipped, wasted])

	if elapsed >= DURATION and not ending:
		var on_belt := beans.any(func(b: Bean) -> bool: return not b.flicked)
		if not on_belt:
			ending = true
			_end()


func _spawn() -> void:
	var b := Bean.new()
	# Never reuse the previous row, so two beans cannot overlap at spawn.
	var row := randi() % ROWS
	if row == last_row:
		row = (row + 1 + randi() % (ROWS - 1)) % ROWS
	last_row = row
	b.pos = Vector2(BELT.position.x - 30.0, BELT.position.y + 30.0 + row * ((BELT.size.y - 60.0) / (ROWS - 1)))
	b.rot = randf_range(-0.6, 0.6)
	b.tint = randf_range(-0.10, 0.10)
	if randf() < 0.30:
		b.kind = DEFECTS[randi() % DEFECTS.size()]
		total_defects += 1
	else:
		b.kind = "good"
	beans.append(b)


func _pointer(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var best: Bean = null
	var best_d := 34.0
	for b in beans:
		var d := b.pos.distance_to(event.position)
		if not b.flicked and d < best_d:
			best = b
			best_d = d
	if best == null:
		return
	best.flicked = true
	best.vel = Vector2(randf_range(-60.0, 60.0), -820.0)
	if best.kind == "good":
		wasted += 1
		shake(7.0)
		Audio.play("bad")
		float_text(best.pos, "Good bean wasted", Style.BAD)
	else:
		caught += 1
		Audio.play("pick")
		float_text(best.pos, NAMES[best.kind], Style.GOOD)


func _end() -> void:
	# Catching every defect scores 100; a wasted good bean costs more than a
	# miss gains, so clicking everything is never a winning strategy.
	var denom := maxf(1.0, float(total_defects))
	var score := 100.0 * (float(caught) - 1.5 * float(wasted)) / denom
	var verdict := "Rejected lot. Too many defects reached the sack."
	if slipped == 0 and wasted <= 1:
		verdict = "Specialty grade. A clean lot, ready to roast."
	elif slipped <= 2:
		verdict = "Premium grade. Nearly clean."
	elif slipped <= 5:
		verdict = "Exchange grade. Drinkable, not special."
	Audio.play("drop")
	finish(score, verdict, [
		"Defects caught     %d of %d" % [caught, total_defects],
		"Slipped through    %d" % slipped,
		"Good beans wasted  %d" % wasted,
	])


func _draw_stage() -> void:
	# Reject tray: a brass-edged channel above the belt.
	var tray := Rect2(BELT.position.x, 150, BELT.size.x, 56)
	Style.draw_panel(c, tray, Color(0.06, 0.04, 0.03), Style.BRASS)
	Style.text(c, tray.position + Vector2(16, 34), "REJECTS", 14, Style.BRASS, Style.sans_bold())
	Style.text(c, tray.position + Vector2(tray.size.x - 216, 34), "%d pulled" % (caught + wasted), 15, Style.MUTED, Style.mono(), HORIZONTAL_ALIGNMENT_RIGHT, 200.0)

	# Feed hopper on the left, lot bin on the right.
	var hopper := PackedVector2Array([Vector2(52, 250), Vector2(150, 290), Vector2(150, 470), Vector2(52, 510)])
	c.draw_colored_polygon(hopper, Style.IRON_LIGHT)
	Style.text(c, Vector2(40, 236), "GREEN", 13, Style.MUTED, Style.sans_bold())
	var bin := Rect2(BELT.end.x + 14, BELT.position.y - 14, 150, BELT.size.y + 28)
	Style.draw_panel(c, bin, Style.IRON, Style.BRASS_DARK)
	if bin_flash > 0.0:
		c.draw_rect(bin, Color(Style.BAD, bin_flash * 0.55))
	Style.text(c, bin.position + Vector2(0, bin.size.y * 0.5 - 6), "THE LOT", 15, Style.BRASS, Style.sans_bold(), HORIZONTAL_ALIGNMENT_CENTER, bin.size.x)
	Style.text(c, bin.position + Vector2(0, bin.size.y * 0.5 + 18), "%d defects in" % slipped, 14, Style.BAD if slipped > 0 else Style.MUTED, Style.mono(), HORIZONTAL_ALIGNMENT_CENTER, bin.size.x)

	# Belt: iron side rails, dark rubber surface, moving seam marks so the
	# speed is readable even when the belt is empty.
	c.draw_rect(Rect2(BELT.position + Vector2(0, 8), BELT.size), Color(0, 0, 0, 0.4))
	c.draw_rect(BELT, Color(0.105, 0.112, 0.105))
	var gap := 90.0
	for i in int(BELT.size.x / gap) + 1:
		var x := BELT.position.x + fposmod(belt_scroll + i * gap, BELT.size.x)
		c.draw_line(Vector2(x, BELT.position.y), Vector2(x, BELT.end.y), Color(1, 1, 1, 0.045), 2.0)
	c.draw_rect(Rect2(BELT.position.x - 6, BELT.position.y - 10, BELT.size.x + 12, 10), Style.IRON_LIGHT)
	c.draw_rect(Rect2(BELT.position.x - 6, BELT.end.y, BELT.size.x + 12, 10), Style.IRON_LIGHT)

	for b in beans:
		var s := 1.12
		if b.flicked:
			s *= 1.0 - b.age * 1.2
		Style.draw_bean(c, b.pos, b.rot, s, b.kind, b.tint)

	# Legend: the grader's defect card. It is reference, not decoration.
	var card := Rect2(150, 566, 900, 112)
	Style.draw_panel(c, card, Color(0.09, 0.055, 0.035, 0.92))
	Style.text(c, card.position + Vector2(18, 26), "DEFECT CARD", 12, Style.BRASS, Style.sans_bold())
	var kinds := ["good"] + DEFECTS
	for i in kinds.size():
		var cx := card.position.x + 90.0 + i * 148.0
		Style.draw_bean(c, Vector2(cx, card.position.y + 62), -0.2, 1.0, kinds[i])
		var caption: String = "Good: keep" if kinds[i] == "good" else NAMES[kinds[i]]
		Style.text(c, Vector2(cx - 70, card.position.y + 100), caption, 13, Style.GOOD if kinds[i] == "good" else Style.CREAM, null, HORIZONTAL_ALIGNMENT_CENTER, 140.0)
