extends Node

# --- Slot 0 = starting Dryad/forest world, always unlocked ---
# --- Slot 1 = unlocked by finishing world 0                    ---
# --- Slot 2 = sealed, cannot be unlocked in this release       ---
var unlocked: Array[bool] = [true, false, false]
## -1 = no character confirmed yet (the menu starts like that)
var selected_index: int = -1

# Fill in the real paths once you've duplicated world.tscn for the
# two new worlds (see INTEGRATION_NOTES.md).
const WORLD_SCENES := [
	"res://Scenes/world.tscn",
	"res://Scenes/world_3.tscn",
	"res://Scenes/world_2.tscn",
]

## New file name for this release: unlocks saved by earlier builds (progress.cfg) are ignored,
## so everyone starts with only world 0 open.
const SAVE_PATH := "user://progress_v2.cfg"
## High scores have their own file, so saving or deleting progress never touches them.
const SCORES_PATH := "user://highscores.cfg"

signal progress_changed


func _ready() -> void:
	load_progress()


# One best score per world (each world has its own character). 0 = nothing saved yet.
func get_high_score(index: int) -> int:
	var cfg = ConfigFile.new()
	cfg.load(SCORES_PATH)   # a missing file just leaves the config empty
	return int(cfg.get_value("highscores", "world_%d" % index, 0))


# Saves the score only if it beats the stored one.
func submit_score(index: int, score: int) -> void:
	if score <= get_high_score(index):
		return
	var cfg = ConfigFile.new()
	cfg.load(SCORES_PATH)
	cfg.set_value("highscores", "world_%d" % index, score)
	cfg.save(SCORES_PATH)


func is_unlocked(index: int) -> bool:
	if index < 0 or index >= unlocked.size():
		return false
	return unlocked[index]


# Highest slot that winning can open. Raise to 2 to release the third world/character.
const LAST_UNLOCKABLE := 1


func unlock(index: int) -> void:
	if index > LAST_UNLOCKABLE:
		return
	if index >= 0 and index < unlocked.size() and not unlocked[index]:
		unlocked[index] = true
		save_progress()
		emit_signal("progress_changed")


# Call this when a world is completed (win state) to open the next slot.
func unlock_next(current_index: int) -> void:
	unlock(current_index + 1)


func select(index: int) -> void:
	if is_unlocked(index):
		selected_index = index
		emit_signal("progress_changed")


func get_selected_world_scene() -> String:
	if selected_index < 0 or selected_index >= WORLD_SCENES.size():
		return WORLD_SCENES[0]
	return WORLD_SCENES[selected_index]


func save_progress() -> void:
	var cfg = ConfigFile.new()
	cfg.set_value("progress", "unlocked", unlocked)
	cfg.save(SAVE_PATH)


func load_progress() -> void:
	var cfg = ConfigFile.new()
	var err = cfg.load(SAVE_PATH)
	if err == OK:
		var loaded = cfg.get_value("progress", "unlocked", unlocked)
		# Saved array comes back untyped; copy element by element
		# (direct assignment to Array[bool] fails at runtime in Godot 4).
		if loaded is Array and loaded.size() == unlocked.size():
			# sealed slots stay locked even if an older save had them open
			for i in range(LAST_UNLOCKABLE + 1):
				unlocked[i] = bool(loaded[i])
		unlocked[0] = true
			
func toggle_lock(index: int) -> void:
	if index >= 0 and index < unlocked.size():
		if index == 0:
			return # starting world stays unlocked always
		unlocked[index] = not unlocked[index]
		save_progress()
		emit_signal("progress_changed")

func reset_progress() -> void:
	unlocked = [true, false, false]
	selected_index = -1
	save_progress()
	emit_signal("progress_changed")
