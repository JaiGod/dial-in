extends Node
## Game (autoload): station registry, shift flow and scene transitions.
##
## A "shift" plays the four stations in order with one coffee and ends on
## the cupping card. Stations can also be practised alone from the menu.

const MENU := "res://scenes/main_menu.tscn"
const SUMMARY := "res://scenes/shift_summary.tscn"

## Order matters: this is the real path a coffee takes from sack to cup.
const STATIONS := [
	{
		"id": "sort", "title": "Sort", "sub": "Green grading",
		"scene": "res://scenes/stations/sort.tscn",
		"line": "Pull the defects off the belt before they reach the lot.",
		"cupping": "Clean cup",
	},
	{
		"id": "roast", "title": "Roast", "sub": "Drum roaster",
		"scene": "res://scenes/stations/roast.tscn",
		"line": "Ride the gas to follow the curve, then drop after first crack.",
		"cupping": "Sweetness",
	},
	{
		"id": "pull", "title": "Pull", "sub": "Dialing in espresso",
		"scene": "res://scenes/stations/pull.tscn",
		"line": "Find the grind: 18 g in, 36 g out, 25 to 30 seconds.",
		"cupping": "Balance",
	},
	{
		"id": "pour", "title": "Pour", "sub": "Latte art",
		"scene": "res://scenes/stations/pour.tscn",
		"line": "Pour slow to pool the milk, fast to cut a thin line.",
		"cupping": "Presentation",
	},
]

var shift_active := false
var shift_index := 0
var shift_scores := {}

var _fade: ColorRect
var _busy := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The fade lives on its own top CanvasLayer so it covers every scene.
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Style.ESPRESSO
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	var t := create_tween()
	t.tween_property(_fade, "color:a", 0.0, 0.5)


func station(id: String) -> Dictionary:
	for s in STATIONS:
		if s["id"] == id:
			return s
	return {}


func station_number(id: String) -> int:
	for i in STATIONS.size():
		if STATIONS[i]["id"] == id:
			return i + 1
	return 0


func start_shift() -> void:
	shift_active = true
	shift_index = 0
	shift_scores = {}
	goto(STATIONS[0]["scene"])


func play_single(id: String) -> void:
	shift_active = false
	goto(station(id)["scene"])


func station_done(id: String, score: float) -> void:
	if shift_active:
		shift_scores[id] = score


## Called by a station's result card. In a shift this advances to the next
## station or to the cupping card; in practice it returns to the menu.
func advance() -> void:
	if not shift_active:
		goto(MENU)
		return
	shift_index += 1
	if shift_index < STATIONS.size():
		goto(STATIONS[shift_index]["scene"])
	else:
		goto(SUMMARY)


func to_menu() -> void:
	shift_active = false
	goto(MENU)


## Maps the average station score onto the 100-point cupping scale, where
## 80 is the real threshold for specialty grade.
func cupping_score() -> float:
	var total := 0.0
	for s in STATIONS:
		total += float(shift_scores.get(s["id"], 0.0))
	return 50.0 + (total / STATIONS.size()) * 0.5


## Fades to dark, swaps the scene, fades back in.
func goto(path: String) -> void:
	if _busy:
		return
	_busy = true
	Audio.stop_loops()
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.22)
	await t.finished
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	t = create_tween()
	t.tween_property(_fade, "color:a", 0.0, 0.3)
	await t.finished
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false
