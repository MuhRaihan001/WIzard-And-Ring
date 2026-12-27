extends Node2D
## Scene pembuka Prolog (`scene/prolog.tscn`).
## Menjalankan `story_prolog` lewat `StoryManager`, lalu otomatis masuk ke `main_scene.tscn`.

const MAIN_SCENE = preload("uid://b0biip11kcfm2")

var _transitioned: bool = false


func _ready() -> void:
	StoryManager.story_completed.connect(_on_prolog_finished)
	StoryManager.story_aborted.connect(_on_prolog_finished)
	call_deferred("_start_prolog")


func _start_prolog() -> void:
	if not StoryManager.play("story_prolog", true):
		_go_to_main_scene()


func _on_prolog_finished(sid: String) -> void:
	if sid == "story_prolog":
		_go_to_main_scene()


func _go_to_main_scene() -> void:
	if _transitioned:
		return
	_transitioned = true
	if StoryManager.story_completed.is_connected(_on_prolog_finished):
		StoryManager.story_completed.disconnect(_on_prolog_finished)
	if StoryManager.story_aborted.is_connected(_on_prolog_finished):
		StoryManager.story_aborted.disconnect(_on_prolog_finished)
	get_tree().change_scene_to_packed(MAIN_SCENE)
