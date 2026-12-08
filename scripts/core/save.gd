extends Node
## Save (autoload): high scores, play counts and audio settings.
##
## Everything lives in one ConfigFile under user://, which Godot maps to
## AppData on desktop and to IndexedDB in the web export, so progress
## persists in the browser too.

const PATH := "user://dial_in_save.cfg"

var best := {}            # station id -> best score (0..100)
var plays := {}           # station id -> number of finished runs
var shifts := 0           # full shifts completed
var best_cupping := 0.0   # best cupping score from a full shift
var music_volume := 0.6
var sfx_volume := 0.9


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	best = cfg.get_value("progress", "best", {})
	plays = cfg.get_value("progress", "plays", {})
	shifts = cfg.get_value("progress", "shifts", 0)
	best_cupping = cfg.get_value("progress", "best_cupping", 0.0)
	music_volume = cfg.get_value("settings", "music_volume", music_volume)
	sfx_volume = cfg.get_value("settings", "sfx_volume", sfx_volume)


func write() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "best", best)
	cfg.set_value("progress", "plays", plays)
	cfg.set_value("progress", "shifts", shifts)
	cfg.set_value("progress", "best_cupping", best_cupping)
	cfg.set_value("settings", "music_volume", music_volume)
	cfg.set_value("settings", "sfx_volume", sfx_volume)
	cfg.save(PATH)


func best_for(id: String) -> float:
	return float(best.get(id, 0.0))


## Records a finished run. Returns true when it beat the stored best.
func submit(id: String, score: float) -> bool:
	plays[id] = int(plays.get(id, 0)) + 1
	var is_best := score > best_for(id)
	if is_best:
		best[id] = score
	write()
	return is_best


## Records a finished shift. Returns true when it is a new best cupping score.
func submit_shift(cupping: float) -> bool:
	shifts += 1
	var is_best := cupping > best_cupping
	if is_best:
		best_cupping = cupping
	write()
	return is_best


## Cups earned for a score: the same thresholds everywhere in the game.
static func cups(score: float) -> int:
	if score >= 90.0:
		return 3
	if score >= 75.0:
		return 2
	if score >= 50.0:
		return 1
	return 0
