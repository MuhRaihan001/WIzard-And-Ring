extends Node
## Global Combat VFX & Juice autoload (`CombatFX`).
##
## Provides procedural pixel-friendly effects with zero external textures:
## - Hitstop (freeze-frame)
## - Directional anime slash arcs
## - Impact sparks & expanding shockwave rings
## - Floating damage / crit / heal numbers
## - Lightning bolts, rising aura particles, screen flash & time-dilation tint

var _overlay_layer: CanvasLayer
var _flash_rect: ColorRect
var _tint_rect: ColorRect
var _hitstop_active: bool = false

# Combo counter HUD
var _combo_count: int = 0
var _combo_timer: float = 0.0
var _combo_label: Label

# Boss HP bar HUD
var _boss_bar_root: Control
var _boss_name_label: Label
var _boss_hp_fill: ColorRect
var _boss_bar_width: float = 190.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 90
	add_child(_overlay_layer)

	_tint_rect = ColorRect.new()
	_tint_rect.color = Color(0, 0, 0, 0)
	_tint_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(_tint_rect)

	_flash_rect = ColorRect.new()
	_flash_rect.color = Color(1, 1, 1, 0)
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(_flash_rect)

	_setup_combo_and_boss_ui()


func _setup_combo_and_boss_ui() -> void:
	# Combo Counter (top-right)
	_combo_label = Label.new()
	_combo_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_combo_label.offset_left = -84
	_combo_label.offset_right = -10
	_combo_label.offset_top = 12
	_combo_label.offset_bottom = 32
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_label.add_theme_font_size_override("font_size", 10)
	_combo_label.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.08))
	_combo_label.add_theme_constant_override("outline_size", 3)
	_combo_label.visible = false
	_combo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(_combo_label)

	# Boss HP Bar (top-center)
	_boss_bar_root = CenterContainer.new()
	_boss_bar_root.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_boss_bar_root.offset_top = 6
	_boss_bar_root.offset_bottom = 28
	_boss_bar_root.visible = false
	_boss_bar_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(_boss_bar_root)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar_root.add_child(vbox)

	_boss_name_label = Label.new()
	_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name_label.add_theme_font_size_override("font_size", 7)
	_boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.92))
	_boss_name_label.add_theme_color_override("font_outline_color", Color(0.06, 0.02, 0.08))
	_boss_name_label.add_theme_constant_override("outline_size", 2)
	vbox.add_child(_boss_name_label)

	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(_boss_bar_width + 2, 7)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.04, 0.12, 0.9)
	st.border_color = Color(0.75, 0.25, 0.55, 0.95)
	st.set_border_width_all(1)
	st.set_corner_radius_all(1)
	frame.add_theme_stylebox_override("panel", st)
	vbox.add_child(frame)

	_boss_hp_fill = ColorRect.new()
	_boss_hp_fill.position = Vector2(1, 1)
	_boss_hp_fill.size = Vector2(_boss_bar_width, 5)
	_boss_hp_fill.color = Color(0.78, 0.16, 0.42, 1.0)
	frame.add_child(_boss_hp_fill)


func _process(delta: float) -> void:
	if _combo_timer > 0.0:
		var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
		_combo_timer -= rd
		if _combo_timer <= 0.0:
			_combo_count = 0
			_combo_label.visible = false


## Increments the live Combo Counter HUD.
func register_combo_hit() -> void:
	_combo_count += 1
	_combo_timer = 2.6
	if _combo_count < 2:
		return
	_combo_label.visible = true
	_combo_label.text = "%d HIT!" % _combo_count
	if _combo_count >= 10:
		_combo_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.25))
	elif _combo_count >= 5:
		_combo_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	else:
		_combo_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))

	_combo_label.scale = Vector2(1.25, 1.25)
	var tw := _combo_label.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(_combo_label, "scale", Vector2.ONE, 0.14).set_ease(Tween.EASE_OUT)


func show_boss_bar(boss_name: String, current_hp: float, max_hp: float) -> void:
	_boss_name_label.text = boss_name.to_upper()
	_boss_bar_root.visible = true
	update_boss_bar(current_hp, max_hp, false)


func update_boss_bar(current_hp: float, max_hp: float, enraged: bool = false) -> void:
	var ratio: float = clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)
	_boss_hp_fill.size.x = _boss_bar_width * ratio
	_boss_hp_fill.color = Color(0.95, 0.16, 0.22, 1.0) if enraged else Color(0.72, 0.2, 0.88, 1.0)


func hide_boss_bar() -> void:
	_boss_bar_root.visible = false


## Brief freeze-frame on heavy impacts. Preserves any custom `Engine.time_scale` (e.g. Clock Up).
func hitstop(duration: float = 0.05) -> void:
	if _hitstop_active or duration <= 0.0:
		return
	_hitstop_active = true
	var prev_scale := Engine.time_scale
	var freeze_scale := minf(0.04, prev_scale * 0.2) if prev_scale > 0.0 else 0.04
	Engine.time_scale = freeze_scale
	await get_tree().create_timer(duration, true, false, true).timeout
	# Only restore if nothing else explicitly reset/changed time_scale during the hitstop
	if is_equal_approx(Engine.time_scale, freeze_scale):
		Engine.time_scale = prev_scale if prev_scale > 0.0 else 1.0
	_hitstop_active = false


## Brief full-screen flash for crits, transformations, or boss kills.
func screen_flash(color: Color = Color(1, 1, 1, 0.35), duration: float = 0.18) -> void:
	if not is_instance_valid(_flash_rect):
		return
	_flash_rect.color = color
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(_flash_rect, "color:a", 0.0, duration)


## Smoothly sets a persistent screen tint (e.g. cyan for Clock Up; pass alpha 0 to clear).
func set_screen_tint(color: Color, duration: float = 0.25) -> void:
	if not is_instance_valid(_tint_rect):
		return
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(_tint_rect, "color", color, duration)


## Spawns a dramatic directional crescent slash arc at [param world_pos].
func spawn_slash(
	world_pos: Vector2,
	direction: Vector2,
	color: Color = Color(0.8, 0.95, 1.0),
	radius: float = 20.0
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return

	var fx := _SlashArcFX.new()
	fx.global_position = world_pos + direction.normalized() * 10.0
	fx.rotation = direction.angle()
	fx.arc_color = color
	fx.radius = radius
	fx.z_index = 4
	parent.add_child(fx)


## Spawns radial hit sparks at [param world_pos].
func spawn_hit_spark(
	world_pos: Vector2,
	color: Color = Color(1.0, 0.9, 0.4),
	count: int = 8,
	speed: float = 95.0
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return

	var fx := _SparkBurstFX.new()
	fx.global_position = world_pos
	fx.spark_color = color
	fx.spark_count = count
	fx.spark_speed = speed
	fx.z_index = 5
	parent.add_child(fx)


## Spawns an expanding energy shockwave ring at [param world_pos].
func spawn_shockwave(
	world_pos: Vector2,
	max_radius: float = 48.0,
	color: Color = Color(1.0, 0.6, 0.2),
	duration: float = 0.35,
	line_width: float = 3.0
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return

	var fx := _ShockwaveFX.new()
	fx.global_position = world_pos
	fx.max_radius = max_radius
	fx.ring_color = color
	fx.duration = duration
	fx.line_width = line_width
	fx.z_index = 3
	parent.add_child(fx)


## Spawns a jagged electric lightning bolt between two world points.
func spawn_lightning(
	from_pos: Vector2,
	to_pos: Vector2,
	color: Color = Color(1.0, 0.92, 0.25),
	duration: float = 0.2
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return

	var fx := _LightningFX.new()
	fx.from_pos = from_pos
	fx.to_pos = to_pos
	fx.bolt_color = color
	fx.duration = duration
	fx.z_index = 5
	parent.add_child(fx)


## Spawns a single rising aura mote (for Rage fire, Blossom petals, or Clock Up motes).
func spawn_aura_particle(
	world_pos: Vector2,
	color: Color,
	rise_speed: float = 28.0,
	size: float = 3.0,
	lifetime: float = 0.45
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return

	var fx := _AuraMoteFX.new()
	fx.global_position = world_pos
	fx.mote_color = color
	fx.rise_speed = rise_speed
	fx.mote_size = size
	fx.lifetime = lifetime
	fx.z_index = 3
	parent.add_child(fx)


## Spawns an animated floating damage, crit, or heal number.
func spawn_damage_number(
	world_pos: Vector2,
	amount: int,
	color: Color = Color.WHITE,
	is_crit: bool = false,
	prefix: String = ""
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return

	var lbl := Label.new()
	lbl.text = ("%s%d!" % [prefix, amount]) if is_crit else ("%s%d" % [prefix, amount])
	lbl.z_index = 10
	lbl.global_position = world_pos + Vector2(randf_range(-6, 6), -18)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08, 1.0))
	lbl.add_theme_constant_override("outline_size", 3)
	lbl.add_theme_font_size_override("font_size", 11 if is_crit else 8)
	parent.add_child(lbl)

	var target_y := lbl.global_position.y - (24.0 if is_crit else 16.0)
	var tween := lbl.create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(lbl, "global_position:y", target_y, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(lbl, "modulate:a", 0.0, 0.55).set_delay(0.2)
	tween.chain().tween_callback(lbl.queue_free)


## Full dramatic transformation burst (magic circle + light pillar + double shockwave + sparks).
func spawn_transform_burst(world_pos: Vector2, theme_color: Color, form_label: String = "") -> void:
	screen_flash(Color(theme_color.r, theme_color.g, theme_color.b, 0.42), 0.28)
	spawn_magic_circle(world_pos + Vector2(0, 6), 28.0, theme_color, 0.75)
	spawn_transform_pillar(world_pos, theme_color, 0.48)
	spawn_shockwave(world_pos, 58.0, theme_color, 0.42, 4.0)
	spawn_shockwave(world_pos, 34.0, Color.WHITE, 0.28, 2.5)
	spawn_hit_spark(world_pos, theme_color, 16, 130.0)
	if form_label != "":
		spawn_floating_title(world_pos + Vector2(0, -24), form_label, theme_color)


## Spawns a rotating geometric arcane magic circle on the ground.
func spawn_magic_circle(
	world_pos: Vector2,
	radius: float = 26.0,
	color: Color = Color(0.4, 0.9, 1.0),
	duration: float = 0.65
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return
	var fx := _MagicCircleFX.new()
	fx.global_position = world_pos
	fx.max_radius = radius
	fx.circle_color = color
	fx.duration = duration
	fx.z_index = -1
	parent.add_child(fx)


## Spawns a vertical anime beam/pillar of light at [param world_pos].
func spawn_transform_pillar(
	world_pos: Vector2,
	color: Color = Color.WHITE,
	duration: float = 0.45
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return
	var fx := _LightPillarFX.new()
	fx.global_position = world_pos
	fx.pillar_color = color
	fx.duration = duration
	fx.z_index = 4
	parent.add_child(fx)


## Spawns a glowing styled callout label (e.g. form name or skill name).
func spawn_floating_title(world_pos: Vector2, text: String, color: Color) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return
	var lbl := Label.new()
	lbl.text = text.to_upper()
	lbl.z_index = 12
	lbl.global_position = world_pos - Vector2(36, 8)
	lbl.custom_minimum_size = Vector2(72, 14)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 8)
	lbl.add_theme_color_override("font_color", color.lightened(0.35))
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.08, 1.0))
	lbl.add_theme_constant_override("outline_size", 3)
	parent.add_child(lbl)

	var tween := lbl.create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(lbl, "global_position:y", lbl.global_position.y - 14.0, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(lbl, "modulate:a", 0.0, 0.45).set_delay(0.35)
	tween.chain().tween_callback(lbl.queue_free)


## Spawns an anime-style Ultimate Cut-In banner across the screen.
func spawn_ultimate_cutin(form_name: String, ult_name: String, theme_color: Color) -> void:
	if not is_instance_valid(_overlay_layer):
		return
	var strip := ColorRect.new()
	strip.color = Color(0.04, 0.04, 0.08, 0.82)
	strip.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	strip.anchor_top = 0.36
	strip.anchor_bottom = 0.54
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(strip)

	var top_bar := ColorRect.new()
	top_bar.color = theme_color
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_bottom = 2
	strip.add_child(top_bar)

	var bot_bar := ColorRect.new()
	bot_bar.color = theme_color
	bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_bar.offset_top = -2
	strip.add_child(bot_bar)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 1)
	strip.add_child(vbox)

	var sub := Label.new()
	sub.text = "%s · ULTIMATE" % form_name.to_upper()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 6)
	sub.add_theme_color_override("font_color", theme_color.lightened(0.35))
	vbox.add_child(sub)

	var main_lbl := Label.new()
	main_lbl.text = ult_name.to_upper()
	main_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main_lbl.add_theme_font_size_override("font_size", 12)
	main_lbl.add_theme_color_override("font_color", Color.WHITE)
	main_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.05))
	main_lbl.add_theme_constant_override("outline_size", 3)
	vbox.add_child(main_lbl)

	strip.modulate.a = 0.0
	var tween := strip.create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(strip, "modulate:a", 1.0, 0.12)
	tween.tween_interval(0.55)
	tween.tween_property(strip, "modulate:a", 0.0, 0.22)
	tween.tween_callback(strip.queue_free)


## Spawns a glowing elemental projectile that travels in [param direction] and damages enemies.
func spawn_projectile(
	world_pos: Vector2,
	direction: Vector2,
	speed: float,
	color: Color,
	damage: float,
	radius: float = 5.0,
	piercing: bool = false,
	lifetime: float = 1.1
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return
	var proj := _ProjectileFX.new()
	proj.global_position = world_pos
	proj.direction = direction.normalized()
	proj.speed = speed
	proj.proj_color = color
	proj.damage = damage
	proj.radius = radius
	proj.piercing = piercing
	proj.lifetime = lifetime
	proj.z_index = 4
	parent.add_child(proj)


## Spawns a massive directional energy beam (damages enemies along the beam line).
func spawn_beam(
	world_pos: Vector2,
	direction: Vector2,
	length: float,
	color: Color,
	width: float = 16.0,
	duration: float = 0.45
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return
	var fx := _BeamFX.new()
	fx.global_position = world_pos
	fx.rotation = direction.angle()
	fx.beam_length = length
	fx.beam_color = color
	fx.beam_width = width
	fx.duration = duration
	fx.z_index = 5
	parent.add_child(fx)


## Spawns a sky-to-ground meteor/energy strike at [param target_pos].
func spawn_meteor_strike(
	target_pos: Vector2,
	color: Color,
	blast_radius: float = 44.0,
	damage: float = 28.0
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return
	var fx := _MeteorFX.new()
	fx.target_pos = target_pos
	fx.global_position = target_pos + Vector2(28.0, -130.0)
	fx.meteor_color = color
	fx.blast_radius = blast_radius
	fx.damage = damage
	fx.z_index = 6
	parent.add_child(fx)


## Spawns a ground warning telegraph circle (used by Boss skills before detonation).
func spawn_telegraph_ring(
	world_pos: Vector2,
	radius: float,
	color: Color = Color(1.0, 0.2, 0.25),
	duration: float = 0.6
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return
	var fx := _TelegraphFX.new()
	fx.global_position = world_pos
	fx.max_radius = radius
	fx.ring_color = color
	fx.duration = duration
	fx.z_index = -1
	parent.add_child(fx)


## Spawns a hostile enemy/boss projectile that damages the active [BaseCharacter].
func spawn_enemy_projectile(
	world_pos: Vector2,
	direction: Vector2,
	speed: float,
	color: Color,
	damage: float,
	radius: float = 5.0,
	lifetime: float = 2.0
) -> void:
	var parent := _get_fx_parent()
	if not parent:
		return
	var proj := _EnemyProjectileFX.new()
	proj.global_position = world_pos
	proj.direction = direction.normalized()
	proj.speed = speed
	proj.proj_color = color
	proj.damage = damage
	proj.radius = radius
	proj.lifetime = lifetime
	proj.z_index = 4
	parent.add_child(proj)


func _get_fx_parent() -> Node:
	return get_tree().current_scene


# =============================================================================
# INTERNAL PROCEDURAL VFX NODES
# =============================================================================
class _SlashArcFX extends Node2D:
	var arc_color: Color = Color.WHITE
	var radius: float = 20.0
	var _t: float = 0.0
	var _duration: float = 0.16

	func _process(delta: float) -> void:
		var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
		_t += rd
		if _t >= _duration:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var p := _t / _duration
		var alpha := 1.0 - p
		var col := Color(arc_color.r, arc_color.g, arc_color.b, alpha)
		var core := Color(1.0, 1.0, 1.0, alpha)
		var sweep := lerpf(-1.2, 1.2, minf(1.0, p * 1.5))
		draw_arc(Vector2.ZERO, radius * (0.85 + p * 0.25), -1.2, sweep, 14, col, 4.5 * (1.0 - p * 0.5))
		draw_arc(Vector2.ZERO, radius * (0.88 + p * 0.25), -1.1, sweep, 14, core, 2.0 * (1.0 - p * 0.5))


class _SparkBurstFX extends Node2D:
	var spark_color: Color = Color.YELLOW
	var spark_count: int = 8
	var spark_speed: float = 95.0
	var _particles: Array[Dictionary] = []
	var _t: float = 0.0
	var _duration: float = 0.28

	func _ready() -> void:
		for i in range(spark_count):
			var angle := (TAU / float(maxi(1, spark_count))) * i + randf_range(-0.25, 0.25)
			var spd := spark_speed * randf_range(0.55, 1.25)
			_particles.append({
				"pos": Vector2.ZERO,
				"vel": Vector2(cos(angle), sin(angle)) * spd,
				"size": randf_range(1.8, 3.2),
			})

	func _process(delta: float) -> void:
		var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
		_t += rd
		if _t >= _duration:
			queue_free()
			return
		for p in _particles:
			p["pos"] += p["vel"] * rd
			p["vel"] *= 0.88
		queue_redraw()

	func _draw() -> void:
		var alpha := 1.0 - (_t / _duration)
		var col := Color(spark_color.r, spark_color.g, spark_color.b, alpha)
		for p in _particles:
			var s: float = p["size"] * alpha
			draw_rect(Rect2(p["pos"] - Vector2(s, s) * 0.5, Vector2(s, s)), col)
		if _t < 0.07:
			draw_circle(Vector2.ZERO, 6.0 * (1.0 - _t / 0.07), Color(1, 1, 1, 0.9))


class _ShockwaveFX extends Node2D:
	var max_radius: float = 48.0
	var ring_color: Color = Color.WHITE
	var duration: float = 0.35
	var line_width: float = 3.0
	var _t: float = 0.0

	func _process(delta: float) -> void:
		var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
		_t += rd
		if _t >= duration:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var p := _t / duration
		var eased := 1.0 - pow(1.0 - p, 3.0)
		var r := max_radius * eased
		var alpha := 1.0 - p
		var col := Color(ring_color.r, ring_color.g, ring_color.b, alpha)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, col, maxf(1.0, line_width * (1.0 - p * 0.7)))
		draw_circle(Vector2.ZERO, r * 0.92, Color(ring_color.r, ring_color.g, ring_color.b, alpha * 0.14))


class _LightningFX extends Node2D:
	var from_pos: Vector2 = Vector2.ZERO
	var to_pos: Vector2 = Vector2.ZERO
	var bolt_color: Color = Color.YELLOW
	var duration: float = 0.2
	var _points: PackedVector2Array = PackedVector2Array()
	var _t: float = 0.0

	func _ready() -> void:
		var segments := 7
		var diff := to_pos - from_pos
		var perp := Vector2(-diff.y, diff.x).normalized()
		_points.append(from_pos)
		for i in range(1, segments):
			var frac := float(i) / float(segments)
			var jitter := perp * randf_range(-10.0, 10.0)
			_points.append(from_pos.lerp(to_pos, frac) + jitter)
		_points.append(to_pos)

	func _process(delta: float) -> void:
		var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
		_t += rd
		if _t >= duration:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var alpha := 1.0 - (_t / duration)
		draw_polyline(_points, Color(bolt_color.r, bolt_color.g, bolt_color.b, alpha), 3.5)
		draw_polyline(_points, Color(1, 1, 1, alpha), 1.5)


class _AuraMoteFX extends Node2D:
	var mote_color: Color = Color.WHITE
	var rise_speed: float = 28.0
	var mote_size: float = 3.0
	var lifetime: float = 0.45
	var _drift_x: float = 0.0
	var _t: float = 0.0

	func _ready() -> void:
		_drift_x = randf_range(-12.0, 12.0)

	func _process(delta: float) -> void:
		var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
		_t += rd
		if _t >= lifetime:
			queue_free()
			return
		global_position += Vector2(_drift_x, -rise_speed) * rd
		queue_redraw()

	func _draw() -> void:
		var alpha := 1.0 - (_t / lifetime)
		var s := mote_size * (0.5 + 0.5 * alpha)
		draw_rect(Rect2(Vector2(-s * 0.5, -s * 0.5), Vector2(s, s)), Color(mote_color.r, mote_color.g, mote_color.b, alpha))


class _MagicCircleFX extends Node2D:
	var max_radius: float = 26.0
	var circle_color: Color = Color.CYAN
	var duration: float = 0.65
	var _t: float = 0.0

	func _process(delta: float) -> void:
		var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
		_t += rd
		rotation += rd * 2.8
		if _t >= duration:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var p := _t / duration
		var scale_in := minf(1.0, p * 4.0)
		var alpha := 1.0 - maxf(0.0, (p - 0.55) / 0.45)
		var r := max_radius * scale_in
		var col := Color(circle_color.r, circle_color.g, circle_color.b, alpha * 0.9)
		var inner_col := Color(1.0, 1.0, 1.0, alpha * 0.75)

		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, col, 2.0)
		draw_arc(Vector2.ZERO, r * 0.72, 0.0, TAU, 24, inner_col, 1.2)
		# Rotating 6-point arcane star (two triangles)
		for tri in range(2):
			var pts := PackedVector2Array()
			var offset := float(tri) * PI / 3.0
			for i in range(4):
				var ang := offset + float(i % 3) * (TAU / 3.0)
				pts.append(Vector2(cos(ang), sin(ang)) * (r * 0.92))
			draw_polyline(pts, col, 1.3)


class _LightPillarFX extends Node2D:
	var pillar_color: Color = Color.WHITE
	var duration: float = 0.45
	var _t: float = 0.0

	func _process(delta: float) -> void:
		var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
		_t += rd
		if _t >= duration:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var p := _t / duration
		var width_factor := sin(minf(1.0, p * 1.4) * PI * 0.5) * (1.0 - p * 0.85)
		var alpha := 1.0 - p
		var outer_w := 30.0 * width_factor
		var inner_w := 12.0 * width_factor
		var h := 220.0
		draw_rect(Rect2(-outer_w * 0.5, -h, outer_w, h + 12.0), Color(pillar_color.r, pillar_color.g, pillar_color.b, alpha * 0.55))
		draw_rect(Rect2(-inner_w * 0.5, -h, inner_w, h + 12.0), Color(1.0, 1.0, 1.0, alpha * 0.85))


class _ProjectileFX extends Node2D:
	var direction: Vector2 = Vector2.RIGHT
	var speed: float = 220.0
	var proj_color: Color = Color.ORANGE
	var damage: float = 15.0
	var radius: float = 5.0
	var piercing: bool = false
	var lifetime: float = 1.1
	var _t: float = 0.0
	var _trail_cd: float = 0.0
	var _hit_enemies: Array[BaseEnemy] = []

	func _process(delta: float) -> void:
		var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
		_t += rd
		if _t >= lifetime:
			queue_free()
			return
		global_position += direction * speed * rd
		rotation = direction.angle()

		_trail_cd -= rd
		if _trail_cd <= 0.0:
			_trail_cd = 0.04
			CombatFX.spawn_aura_particle(global_position, proj_color, 8.0, 2.5, 0.2)

		_check_enemy_hits()
		queue_redraw()

	func _check_enemy_hits() -> void:
		var root := get_tree().current_scene
		if not root:
			return
		var enemies: Array[BaseEnemy] = []
		_find_enemies(root, enemies)
		for e in enemies:
			if e in _hit_enemies:
				continue
			if global_position.distance_to(e.global_position) <= radius + 11.0:
				_hit_enemies.append(e)
				e.take_damage(damage, direction, proj_color, false)
				if not piercing:
					CombatFX.spawn_hit_spark(global_position, proj_color, 8, 95.0)
					queue_free()
					return

	func _find_enemies(node: Node, out: Array[BaseEnemy]) -> void:
		if node is BaseEnemy and node.is_alive() and not node.is_ally:
			out.append(node)
		for c in node.get_children():
			_find_enemies(c, out)

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius * 1.35, Color(proj_color.r, proj_color.g, proj_color.b, 0.35))
		draw_circle(Vector2.ZERO, radius, proj_color)
		draw_circle(Vector2(radius * 0.2, 0), radius * 0.55, Color.WHITE)


class _BeamFX extends Node2D:
	var beam_length: float = 200.0
	var beam_color: Color = Color.CYAN
	var beam_width: float = 16.0
	var duration: float = 0.45
	var _t: float = 0.0

	func _process(delta: float) -> void:
		var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
		_t += rd
		if _t >= duration:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var p := _t / duration
		var width_scale := sin(minf(1.0, p * 2.5) * PI * 0.5) * (1.0 - p * 0.85)
		var alpha := 1.0 - p
		var ow := beam_width * width_scale
		var iw := beam_width * 0.48 * width_scale
		draw_rect(Rect2(0, -ow * 0.5, beam_length, ow), Color(beam_color.r, beam_color.g, beam_color.b, alpha * 0.7))
		draw_rect(Rect2(0, -iw * 0.5, beam_length, iw), Color(1.0, 1.0, 1.0, alpha * 0.95))
		draw_circle(Vector2.ZERO, ow * 0.75, Color(1.0, 1.0, 1.0, alpha * 0.9))


class _MeteorFX extends Node2D:
	var target_pos: Vector2 = Vector2.ZERO
	var meteor_color: Color = Color.ORANGE_RED
	var blast_radius: float = 44.0
	var damage: float = 28.0
	var _t: float = 0.0
	var _fall_time: float = 0.24
	var _start_pos: Vector2 = Vector2.ZERO

	func _ready() -> void:
		_start_pos = global_position

	func _process(delta: float) -> void:
		var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
		_t += rd
		var p := clampf(_t / _fall_time, 0.0, 1.0)
		global_position = _start_pos.lerp(target_pos, p * p)
		queue_redraw()
		if p >= 1.0:
			_impact()
			queue_free()

	func _impact() -> void:
		CombatFX.spawn_shockwave(target_pos, blast_radius, meteor_color, 0.36, 4.0)
		CombatFX.spawn_hit_spark(target_pos, meteor_color, 14, 130.0)
		Camera.shake_camera(7.5, 0.18)
		var root := get_tree().current_scene
		if root:
			_damage_in_radius(root)

	func _damage_in_radius(node: Node) -> void:
		if node is BaseEnemy:
			var enemy := node as BaseEnemy
			if enemy.is_alive() and not enemy.is_ally and target_pos.distance_to(enemy.global_position) <= blast_radius:
				var kb: Vector2 = (enemy.global_position - target_pos).normalized()
				enemy.take_damage(damage, kb, meteor_color, true)
		for c in node.get_children():
			_damage_in_radius(c)

	func _draw() -> void:
		draw_circle(Vector2.ZERO, 9.0, Color(meteor_color.r, meteor_color.g, meteor_color.b, 0.5))
		draw_circle(Vector2.ZERO, 6.0, meteor_color)
		draw_circle(Vector2.ZERO, 3.0, Color.WHITE)


class _TelegraphFX extends Node2D:
	var max_radius: float = 50.0
	var ring_color: Color = Color(1.0, 0.2, 0.25)
	var duration: float = 0.6
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= duration:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var p: float = clampf(_t / duration, 0.0, 1.0)
		draw_circle(Vector2.ZERO, max_radius * p, Color(ring_color.r, ring_color.g, ring_color.b, 0.22 + 0.15 * p))
		draw_arc(Vector2.ZERO, max_radius, 0.0, TAU, 32, Color(ring_color.r, ring_color.g, ring_color.b, 0.85), 2.0)


class _EnemyProjectileFX extends Node2D:
	var direction: Vector2 = Vector2.RIGHT
	var speed: float = 150.0
	var proj_color: Color = Color(0.85, 0.2, 0.95)
	var damage: float = 12.0
	var radius: float = 5.0
	var lifetime: float = 2.0
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= lifetime:
			queue_free()
			return
		global_position += direction * speed * delta
		_check_player_hit()
		queue_redraw()

	func _check_player_hit() -> void:
		var root := get_tree().current_scene
		if not root:
			return
		for child in root.get_children():
			if child is BaseCharacter and child.visible and child.is_physics_processing():
				var player := child as BaseCharacter
				if global_position.distance_to(player.global_position) <= radius + 9.0:
					if player.try_parry_incoming(null, direction, damage):
						queue_free()
						return
					player.take_damage(damage)
					CombatFX.spawn_hit_spark(global_position, proj_color, 8, 90.0)
					queue_free()
					return

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius * 1.4, Color(proj_color.r, proj_color.g, proj_color.b, 0.35))
		draw_circle(Vector2.ZERO, radius, proj_color)
		draw_circle(Vector2.ZERO, radius * 0.45, Color(1.0, 0.85, 1.0))
