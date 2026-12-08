class_name Backdrop
extends Control
## The walnut counter every screen sits on, lit by one warm pendant lamp.
##
## The planks are drawn once (the node never redraws), then two cheap
## overlays add the lighting: an additive warm pool and a dark vignette.

## Where the lamp pool is centred, in viewport fractions.
var light_at := Vector2(0.5, 0.42)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var pool := TextureRect.new()
	pool.texture = Style.dot()
	pool.modulate = Color(1.0, 0.72, 0.42, 0.20)
	pool.stretch_mode = TextureRect.STRETCH_SCALE
	pool.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pool.size = Vector2(1500, 1050)
	pool.position = Vector2(1280, 720) * light_at - pool.size * 0.5
	pool.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	pool.material = additive
	add_child(pool)

	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.12), Color(0, 0, 0, 0.78)])
	var vt := GradientTexture2D.new()
	vt.gradient = g
	vt.fill = GradientTexture2D.FILL_RADIAL
	vt.fill_from = Vector2(0.5, 0.45)
	vt.fill_to = Vector2(1.05, 1.0)
	vt.width = 256
	vt.height = 144
	var vignette := TextureRect.new()
	vignette.texture = vt
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)


func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1896
	var w := 1280.0
	var plank_h := 720.0 / 5.0
	for i in 5:
		var y := i * plank_h
		var base := Style.WALNUT.lerp(Style.WALNUT_LIGHT, rng.randf_range(0.0, 0.35))
		draw_rect(Rect2(0, y, w, plank_h), base)
		# Grain: long, nearly straight strokes that fade in and out.
		for j in 26:
			var gy := y + rng.randf_range(5.0, plank_h - 5.0)
			var x0 := rng.randf_range(-200.0, w * 0.8)
			var run := rng.randf_range(180.0, 900.0)
			var drift := rng.randf_range(-3.0, 3.0)
			var dark := rng.randf() < 0.75
			var col := Color(0, 0, 0, rng.randf_range(0.05, 0.16)) if dark else Color(1, 0.8, 0.6, rng.randf_range(0.02, 0.05))
			draw_line(Vector2(x0, gy), Vector2(x0 + run, gy + drift), col, 1.0)
		# Seam between planks, plus one butt joint per plank.
		draw_rect(Rect2(0, y, w, 2), Color(0, 0, 0, 0.5))
		var joint := rng.randf_range(200.0, w - 200.0)
		draw_rect(Rect2(joint, y, 2, plank_h), Color(0, 0, 0, 0.4))
