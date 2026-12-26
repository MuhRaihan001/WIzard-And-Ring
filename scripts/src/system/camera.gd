extends Node
## Global Camera controller autoload (`Camera`).
##
## Provides smooth camera movement, zoom, screen shake, showcase zoom,
## and map boundary limits for the active [Camera2D].

var main_camera: Camera2D = null
var default_position: Vector2 = Vector2.ZERO
var default_zoom: Vector2 = Vector2.ONE
var is_shaking: bool = false

var _active_tween: Tween = null


func _ready() -> void:
	if is_instance_valid(main_camera):
		main_camera.enabled = true


## Registers the active [Camera2D] and stores its default position and zoom.
func set_camera(camera: Camera2D) -> void:
	main_camera = camera
	if is_instance_valid(camera):
		camera.enabled = true
		camera.make_current()
		default_position = camera.position
		default_zoom = camera.zoom


## Returns the currently active [Camera2D], or null if unset/freed.
func get_camera() -> Camera2D:
	return main_camera if is_instance_valid(main_camera) else null


## Returns true if a valid [Camera2D] is currently registered.
func has_camera() -> bool:
	return is_instance_valid(main_camera)


## Updates the stored default position and zoom used by [method return_camera_to_normal_state].
func set_default_state(pos: Vector2, zoom_val: Vector2) -> void:
	default_position = pos
	default_zoom = zoom_val


## Sets pixel limits on the active camera so it never shows empty space outside the map.
func set_limits(left: int, top: int, right: int, bottom: int) -> void:
	var cam := get_camera()
	if not cam:
		return
	cam.limit_left = left
	cam.limit_top = top
	cam.limit_right = right
	cam.limit_bottom = bottom


## Convenience wrapper to set camera limits from a [Rect2i].
func set_limits_from_rect(rect: Rect2i) -> void:
	set_limits(rect.position.x, rect.position.y, rect.end.x, rect.end.y)


## Moves the camera to [param target_position] (local to its parent). Awaitable.
func move_camera(target_position: Vector2, smooth: bool = true, duration: float = 0.5) -> void:
	var cam := get_camera()
	if not cam:
		return
	_kill_active_tween()
	if smooth and duration > 0.0:
		_active_tween = create_tween()
		_active_tween.tween_property(cam, "position", target_position, duration)
		await _active_tween.finished
	else:
		cam.position = target_position


## Moves the camera and adjusts zoom simultaneously. Awaitable.
func move_camera_with_zoom(
	target_position: Vector2,
	zoom_level: Vector2,
	smooth: bool = true,
	duration: float = 0.5
) -> void:
	var cam := get_camera()
	if not cam:
		return
	_kill_active_tween()
	if smooth and duration > 0.0:
		_active_tween = create_tween()
		_active_tween.set_parallel(true)
		_active_tween.tween_property(cam, "position", target_position, duration)
		_active_tween.tween_property(cam, "zoom", zoom_level, duration)
		await _active_tween.finished
	else:
		cam.position = target_position
		cam.zoom = zoom_level


## Smoothly changes camera zoom. Awaitable.
func set_zoom(zoom_level: Vector2, smooth: bool = true, duration: float = 0.3) -> void:
	var cam := get_camera()
	if not cam:
		return
	_kill_active_tween()
	if smooth and duration > 0.0:
		_active_tween = create_tween()
		_active_tween.tween_property(cam, "zoom", zoom_level, duration)
		await _active_tween.finished
	else:
		cam.zoom = zoom_level


## Resets camera position and zoom back to the stored defaults. Awaitable.
func return_camera_to_normal_state(smooth: bool = true, duration: float = 0.5) -> void:
	await move_camera_with_zoom(default_position, default_zoom, smooth, duration)


## Shakes the camera with random offset jitter. Awaitable.
func shake_camera(intensity: float = 10.0, duration: float = 0.3) -> void:
	var cam := get_camera()
	if not cam or is_shaking:
		return

	is_shaking = true
	var original_offset := cam.offset
	var step := 0.04
	var shake_count := maxi(1, int(duration / step))

	for i in range(shake_count):
		if not is_instance_valid(cam):
			break
		cam.offset = original_offset + Vector2(
			randf_range(-intensity, intensity),
			randf_range(-intensity, intensity)
		)
		await get_tree().create_timer(step, true, false, true).timeout

	if is_instance_valid(cam):
		cam.offset = original_offset
	is_shaking = false


## Zooms in for a dramatic showcase, holds briefly, then returns to normal. Awaitable.
func showcase_zoom(
	target_zoom: Vector2 = Vector2(2.0, 2.0),
	zoom_duration: float = 0.4,
	hold_duration: float = 0.5
) -> void:
	var cam := get_camera()
	if not cam:
		return
	await set_zoom(target_zoom, true, zoom_duration)
	if hold_duration > 0.0:
		await get_tree().create_timer(hold_duration, true, false, true).timeout
	await return_camera_to_normal_state(true, zoom_duration)


func _kill_active_tween() -> void:
	if _active_tween and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null
