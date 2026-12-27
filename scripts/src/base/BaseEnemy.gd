extends CharacterBody2D
class_name BaseEnemy
## Base class for hostile enemies with patrol, chase, melee attack, hurt/knockback,
## floating HP bar, and death animation.

enum State { IDLE, PATROL, CHASE, ATTACK, HURT, DEAD }

signal enemy_died(enemy: BaseEnemy)
signal health_changed(current_health: float, max_hp: float)

@export var enemy_name: String = "Slime"
@export var max_health: float = 50.0
@export var max_poise: float = 45.0
@export var speed: float = 55.0
@export var attack_damage: float = 8.0
@export var detection_radius: float = 110.0
@export var leash_radius: float = 210.0
@export var attack_range: float = 22.0
@export var attack_cooldown: float = 1.2
@export var patrol_radius: float = 42.0
@export var player_hit_range: float = 40.0
@export var show_hp_bar_always: bool = false
@export var knockback_resistance: float = 0.0
@export var respawn_cooldown: float = 45.0
@export var can_respawn: bool = true

var health: float = 50.0
var poise: float = 45.0
var is_staggered: bool = false
var _stagger_timer: float = 0.0
var _poise_regen_delay: float = 0.0
var _spawn_id: String = ""
var _respawn_timer: float = 0.0

# Shadow Domination / Shadow Summon ally state
var is_ally: bool = false
var is_shadow_summon: bool = false
var _ally_timer: float = 0.0
var _ally_owner: BaseCharacter = null
var _ally_enemy_target: BaseEnemy = null
var _shadow_aura_timer: float = 0.0

# Elemental statuses for Form Combo Synergies!
var frozen_timer: float = 0.0
var wet_timer: float = 0.0
var burn_timer: float = 0.0
var curse_timer: float = 0.0
var _burn_tick_timer: float = 0.0

var state: State = State.IDLE
var target: BaseCharacter = null
var home_position: Vector2 = Vector2.ZERO
var last_facing: String = "down"

var _attack_cd_timer: float = 0.0
var _state_timer: float = 0.0
var _patrol_target: Vector2 = Vector2.ZERO
var _knockback_velocity: Vector2 = Vector2.ZERO
var _base_modulate: Color = Color.WHITE
var _has_dealt_attack_hit: bool = false

@onready var animated_sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D")
@onready var collision: CollisionShape2D = get_node_or_null("CollisionShape2D")


func _ready() -> void:
	# Layer 3 (NPC/Enemy), Mask 1 (World) | 2 (Player) | 3 (NPC/Enemy)
	collision_layer = 1 << 2
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2)
	y_sort_enabled = true
	z_index = 0

	health = max_health
	poise = max_poise
	home_position = global_position
	_patrol_target = home_position
	_base_modulate = modulate
	_state_timer = randf_range(0.8, 2.2)

	if animated_sprite:
		animated_sprite.play("idle_front")
		if not animated_sprite.animation_finished.is_connected(_on_animation_finished):
			animated_sprite.animation_finished.connect(_on_animation_finished)

	# Compute persistent spawn ID so reloading the map respects remaining respawn cooldown!
	_spawn_id = _compute_spawn_id()
	if can_respawn:
		var rem := NpcRelation.get_enemy_respawn_remaining(_spawn_id)
		if rem > 0.0:
			state = State.DEAD
			health = 0.0
			_respawn_timer = rem
			visible = false
			if collision:
				collision.set_deferred("disabled", true)


func _compute_spawn_id() -> String:
	var map_key := "world"
	var p := get_parent()
	while p:
		if p.scene_file_path != "" and p != get_tree().current_scene:
			map_key = p.scene_file_path.get_file()
			break
		p = p.get_parent()
	return "%s::%s" % [map_key, name]


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		if can_respawn and _respawn_timer > 0.0:
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				_respawn()
		return

	if TextBox.is_active or ShopUI.is_open():
		velocity = Vector2.ZERO
		_play_anim("idle")
		return

	if _attack_cd_timer > 0.0:
		_attack_cd_timer = maxf(0.0, _attack_cd_timer - delta)

	if is_ally:
		_process_ally(delta)
		return

	_update_statuses_and_poise(delta)
	_acquire_target()

	match state:
		State.IDLE:
			_process_idle(delta)
		State.PATROL:
			_process_patrol(delta)
		State.CHASE:
			_process_chase()
		State.ATTACK:
			velocity = Vector2.ZERO
			move_and_slide()
		State.HURT:
			_state_timer -= delta
			velocity = _knockback_velocity
			_knockback_velocity = _knockback_velocity.move_toward(Vector2.ZERO, 350.0 * delta)
			move_and_slide()
			if _state_timer <= 0.0:
				if is_staggered:
					is_staggered = false
					poise = max_poise
					queue_redraw()
				state = State.CHASE if is_instance_valid(target) else State.IDLE


func _update_statuses_and_poise(delta: float) -> void:
	# Poise regen when not staggered and not recently hit
	if not is_staggered:
		if _poise_regen_delay > 0.0:
			_poise_regen_delay = maxf(0.0, _poise_regen_delay - delta)
		elif poise < max_poise:
			poise = minf(max_poise, poise + 14.0 * delta)
			queue_redraw()

	if frozen_timer > 0.0:
		frozen_timer = maxf(0.0, frozen_timer - delta)
		if frozen_timer <= 0.0:
			_refresh_status_tint()
	if wet_timer > 0.0:
		wet_timer = maxf(0.0, wet_timer - delta)
		if wet_timer <= 0.0:
			_refresh_status_tint()
	if curse_timer > 0.0:
		curse_timer = maxf(0.0, curse_timer - delta)
		if curse_timer <= 0.0:
			_refresh_status_tint()
	if burn_timer > 0.0:
		burn_timer = maxf(0.0, burn_timer - delta)
		_burn_tick_timer += delta
		if _burn_tick_timer >= 0.9:
			_burn_tick_timer = 0.0
			take_damage(5.0, Vector2.ZERO, Color(1.0, 0.45, 0.1), false, "", 0.0)
		if burn_timer <= 0.0:
			_refresh_status_tint()


func _refresh_status_tint() -> void:
	if state == State.DEAD:
		return
	if is_shadow_summon:
		modulate = Color(0.32, 0.14, 0.52, 0.92)
		queue_redraw()
		return
	if is_ally:
		modulate = Color(0.68, 0.4, 1.25, 1.0)
		queue_redraw()
		return
	if frozen_timer > 0.0:
		modulate = Color(0.55, 0.9, 1.35, 1.0)
	elif burn_timer > 0.0:
		modulate = Color(1.3, 0.72, 0.5, 1.0)
	elif wet_timer > 0.0:
		modulate = Color(0.7, 0.92, 1.15, 1.0)
	elif curse_timer > 0.0:
		modulate = Color(0.95, 0.65, 1.3, 1.0)
	else:
		modulate = _base_modulate
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if state == State.DEAD or is_ally or TextBox.is_active or ShopUI.is_open():
		return
	if not event.is_action_pressed("attack"):
		return

	var player := _find_active_player()
	if not is_instance_valid(player) or not player.can_attack() or not player.can_move:
		return

	if global_position.distance_to(player.global_position) <= player_hit_range:
		var kb_dir: Vector2 = (global_position - player.global_position).normalized()
		var is_finisher: bool = (player.combo_step == 3)
		var is_crit: bool = is_finisher or (randf() < 0.22)
		var dmg: float = player.get_total_damage() * player.get_combo_damage_multiplier() * (1.35 if (is_crit and not is_finisher) else 1.0)
		var poise_dmg: float = 24.0 if is_finisher else 12.0
		take_damage(dmg, kb_dir, player.get_theme_color(), is_crit, player.get_element_type(), poise_dmg)


## Applies damage with optional knockback direction, spark color, crit flag, element, and poise damage.
func take_damage(
	amount: float,
	knockback_dir: Vector2 = Vector2.ZERO,
	spark_color: Color = Color(1.0, 0.9, 0.4),
	is_crit: bool = false,
	element: String = "",
	poise_damage: float = 14.0
) -> void:
	if state == State.DEAD or amount <= 0.0:
		return

	var final_dmg := amount
	var final_poise_dmg := poise_damage * (1.4 if curse_timer > 0.0 else 1.0)
	var reaction_crit := is_crit

	# Stagger window bonus damage (1.65x)!
	if is_staggered:
		final_dmg *= 1.65
		reaction_crit = true

	# Elemental Form Combo Synergies!
	if element != "":
		if element in ["shadow", "heavy"] and frozen_timer > 0.0:
			# SHATTER! Onyx or Mecha shatters Frozen enemies for 2.0x damage + massive poise break!
			frozen_timer = 0.0
			final_dmg *= 2.0
			final_poise_dmg += 35.0
			reaction_crit = true
			CombatFX.spawn_floating_title(global_position + Vector2(0, -30), "SHATTER! 2x", Color(0.5, 0.95, 1.0))
			CombatFX.spawn_shockwave(global_position, 54.0, Color(0.45, 0.92, 1.0), 0.35, 4.0)
		elif element == "lightning" and wet_timer > 0.0:
			# ELECTROCUTE! Topaz zaps Wet enemies for 1.75x + chain lightning!
			wet_timer = 0.0
			final_dmg *= 1.75
			final_poise_dmg += 18.0
			reaction_crit = true
			CombatFX.spawn_floating_title(global_position + Vector2(0, -30), "ELECTROCUTE!", Color(1.0, 0.92, 0.2))
			CombatFX.spawn_shockwave(global_position, 48.0, Color(1.0, 0.92, 0.2), 0.3, 3.0)
		elif element == "fire" and frozen_timer > 0.0:
			# MELT! Ruby melts Frozen enemies for 1.65x!
			frozen_timer = 0.0
			final_dmg *= 1.65
			reaction_crit = true
			CombatFX.spawn_floating_title(global_position + Vector2(0, -30), "MELT! 1.65x", Color(1.0, 0.45, 0.15))
		elif element == "lightning" and burn_timer > 0.0:
			# OVERLOAD! Topaz triggers explosion on Burning enemies!
			burn_timer = 0.0
			final_dmg *= 1.55
			final_poise_dmg += 22.0
			reaction_crit = true
			CombatFX.spawn_floating_title(global_position + Vector2(0, -30), "OVERLOAD!", Color(1.0, 0.6, 0.15))
			CombatFX.spawn_shockwave(global_position, 52.0, Color(1.0, 0.55, 0.12), 0.32, 3.5)
		elif element == "bloom" and wet_timer > 0.0:
			# BLOOM! Rose heals player slightly + 1.5x damage on Wet enemies!
			wet_timer = 0.0
			final_dmg *= 1.5
			reaction_crit = true
			CombatFX.spawn_floating_title(global_position + Vector2(0, -30), "BLOOM!", Color(1.0, 0.48, 0.82))
			var p := _find_active_player()
			if is_instance_valid(p):
				p.add_health(10.0)
		else:
			# Apply base elemental status
			match element:
				"ice":
					frozen_timer = 4.5
					wet_timer = 5.5
				"fire":
					burn_timer = 4.0
				"shadow":
					curse_timer = 5.0
				"bloom":
					wet_timer = 5.0
		_refresh_status_tint()

	health = clampf(health - final_dmg, 0.0, max_health)
	health_changed.emit(health, max_health)
	queue_redraw()

	# Dramatic hit feedback
	CombatFX.register_combo_hit()
	CombatFX.spawn_hit_spark(global_position, spark_color, 12 if reaction_crit else 7, 125.0 if reaction_crit else 90.0)
	CombatFX.spawn_damage_number(
		global_position,
		int(round(final_dmg)),
		Color(1.0, 0.88, 0.2) if reaction_crit else Color.WHITE,
		reaction_crit,
		"CRIT " if reaction_crit else ""
	)
	if reaction_crit:
		SFX.play("hit_heavy", 1.5, 0.04)
		SFX.play("crit", 0.5, 0.04)
		CombatFX.screen_flash(Color(1.0, 0.95, 0.6, 0.2), 0.12)
		CombatFX.hitstop(0.055)
		Camera.shake_camera(7.5, 0.18)
	else:
		SFX.play("hit", 0.5, 0.06)
		CombatFX.hitstop(0.03)
		Camera.shake_camera(3.8, 0.11)

	if health <= 0.0:
		_die()
		return

	_flash_hit()

	# Poise system: normal hits do NOT stunlock! Only breaking poise triggers STAGGER!
	if not is_staggered and final_poise_dmg > 0.0:
		_poise_regen_delay = 2.8
		poise = maxf(0.0, poise - final_poise_dmg)
		if poise <= 0.0:
			is_staggered = true
			state = State.HURT
			_state_timer = 2.5
			_knockback_velocity = knockback_dir * 165.0 * (1.0 - clampf(knockback_resistance, 0.0, 0.8))
			_play_anim("hurt")
			SFX.play("stagger", 1.5, 0.04)
			CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "STAGGER!", Color(1.0, 0.92, 0.25))
			CombatFX.spawn_shockwave(global_position, 44.0, Color(1.0, 0.9, 0.25), 0.34, 3.5)
			CombatFX.hitstop(0.07)
			Camera.shake_camera(8.5, 0.2)
		else:
			# Subtle knockback push without interrupting enemy attack/action
			global_position += knockback_dir * 3.0 * (1.0 - clampf(knockback_resistance, 0.0, 0.9))
	elif is_staggered:
		_knockback_velocity = knockback_dir * 75.0 * (1.0 - clampf(knockback_resistance, 0.0, 0.85))


## Converts this non-boss enemy into a temporary player ally or Shadow Summon.
func convert_to_ally(owner_char: BaseCharacter, duration: float = 14.0, as_shadow_summon: bool = false) -> bool:
	if state == State.DEAD or self is BossEnemy:
		return false
	is_ally = true
	is_shadow_summon = as_shadow_summon
	_ally_owner = owner_char
	_ally_timer = duration
	_ally_enemy_target = null
	_shadow_aura_timer = 0.0
	target = null
	is_staggered = false
	state = State.CHASE
	collision_mask = (1 << 0) | (1 << 2)
	if as_shadow_summon:
		can_respawn = false
		show_hp_bar_always = true
		health = max_health
	_refresh_status_tint()
	queue_redraw()
	return true


func _process_ally(delta: float) -> void:
	_ally_timer -= delta
	_shadow_aura_timer -= delta
	if _shadow_aura_timer <= 0.0:
		_shadow_aura_timer = 0.11 if is_shadow_summon else 0.18
		var off := Vector2(randf_range(-8, 8), randf_range(-6, 6))
		var col := Color(0.45, 0.12, 0.85, 0.9) if is_shadow_summon else Color(0.72, 0.38, 1.0, 0.85)
		CombatFX.spawn_aura_particle(global_position + off, col, 22.0, 2.8, 0.42)

	if _ally_timer <= 0.0:
		if is_shadow_summon:
			CombatFX.spawn_shockwave(global_position, 28.0, Color(0.45, 0.12, 0.85), 0.28, 2.5)
			CombatFX.spawn_hit_spark(global_position, Color(0.65, 0.28, 1.0), 10, 90.0)
			queue_free()
			return
		# Temporary domination expires: return to normal hostile enemy
		is_ally = false
		_ally_owner = null
		_ally_enemy_target = null
		collision_mask = (1 << 0) | (1 << 1) | (1 << 2)
		_refresh_status_tint()
		CombatFX.spawn_floating_title(global_position + Vector2(0, -22), "FREED!", Color(0.85, 0.7, 1.0))
		state = State.IDLE
		queue_redraw()
		return

	if state == State.ATTACK:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	# Find nearest hostile enemy to attack
	_ally_enemy_target = _find_nearest_hostile_enemy(260.0)
	if is_instance_valid(_ally_enemy_target):
		var to_foe := _ally_enemy_target.global_position - global_position
		var dist := to_foe.length()
		_update_facing_from_vec(to_foe)
		if dist <= attack_range + 6.0 and _attack_cd_timer <= 0.0:
			_start_ally_attack(_ally_enemy_target)
			return
		if dist <= attack_range:
			velocity = Vector2.ZERO
			_play_anim("idle")
			return
		velocity = to_foe.normalized() * (speed * 1.25)
		_play_anim("walk")
		move_and_slide()
		return

	# Otherwise follow active player closely
	var follow_target := _find_active_player()
	if not is_instance_valid(follow_target):
		follow_target = _ally_owner
	if is_instance_valid(follow_target):
		var to_owner := follow_target.global_position - global_position
		var dist_owner := to_owner.length()
		if dist_owner > 36.0:
			_update_facing_from_vec(to_owner)
			velocity = to_owner.normalized() * (speed * 1.35)
			_play_anim("walk")
			move_and_slide()
			return

	velocity = Vector2.ZERO
	_play_anim("idle")


func _start_ally_attack(foe: BaseEnemy) -> void:
	state = State.ATTACK
	_attack_cd_timer = maxf(0.65, attack_cooldown * 0.8)
	velocity = Vector2.ZERO
	_play_anim("attack")

	await get_tree().create_timer(0.26).timeout
	if state == State.ATTACK and is_ally and is_instance_valid(foe) and foe.is_alive():
		if global_position.distance_to(foe.global_position) <= attack_range + 16.0:
			var kb := (foe.global_position - global_position).normalized()
			var dmg := attack_damage * (1.45 if is_shadow_summon else 1.25)
			foe.take_damage(dmg, kb, Color(0.68, 0.28, 1.0), false, "shadow", 14.0)
	if state == State.ATTACK:
		state = State.CHASE


func _find_nearest_hostile_enemy(radius: float) -> BaseEnemy:
	var root := get_tree().current_scene
	if not root:
		return null
	var best: Array = [null, radius]
	_scan_hostile_enemies(root, best)
	return best[0] as BaseEnemy


func _scan_hostile_enemies(node: Node, best: Array) -> void:
	if node is BaseEnemy and node != self:
		var e := node as BaseEnemy
		if e.is_alive() and not e.is_ally:
			var d := global_position.distance_to(e.global_position)
			if d < float(best[1]):
				best[0] = e
				best[1] = d
	for c in node.get_children():
		_scan_hostile_enemies(c, best)


## Returns true if the enemy is still alive.
func is_alive() -> bool:
	return state != State.DEAD and health > 0.0


func _process_idle(delta: float) -> void:
	velocity = Vector2.ZERO
	_play_anim("idle")
	if is_instance_valid(target):
		state = State.CHASE
		return

	_state_timer -= delta
	if _state_timer <= 0.0:
		var angle := randf() * TAU
		var dist := randf_range(12.0, patrol_radius)
		_patrol_target = home_position + Vector2(cos(angle), sin(angle)) * dist
		_state_timer = randf_range(1.5, 3.0)
		state = State.PATROL


func _process_patrol(delta: float) -> void:
	if is_instance_valid(target):
		state = State.CHASE
		return

	var to_goal := _patrol_target - global_position
	_state_timer -= delta
	if to_goal.length() <= 6.0 or _state_timer <= 0.0:
		velocity = Vector2.ZERO
		_state_timer = randf_range(1.2, 2.5)
		state = State.IDLE
		return

	var dir := to_goal.normalized()
	_update_facing_from_vec(dir)
	velocity = dir * (speed * 0.65)
	_play_anim("walk")
	move_and_slide()


func _process_chase() -> void:
	if not is_instance_valid(target) or not target.visible or not target.is_alive():
		target = null
		state = State.IDLE
		return

	if global_position.distance_to(home_position) > leash_radius:
		target = null
		_patrol_target = home_position
		_state_timer = 3.0
		state = State.PATROL
		return

	var to_target := target.global_position - global_position
	var dist := to_target.length()
	_update_facing_from_vec(to_target)

	if dist <= attack_range and _attack_cd_timer <= 0.0:
		_start_attack()
		return

	# Hold standoff distance while attack is on cooldown so enemies don't glue/push into the player
	if dist <= attack_range * 0.9:
		velocity = Vector2.ZERO
		_play_anim("idle")
		return

	var dir := to_target.normalized()
	var eff_speed := speed * (0.45 if frozen_timer > 0.0 else 1.0)
	velocity = dir * eff_speed
	_play_anim("walk")
	move_and_slide()


func _start_attack() -> void:
	state = State.ATTACK
	_attack_cd_timer = attack_cooldown
	_has_dealt_attack_hit = false
	velocity = Vector2.ZERO
	_play_anim("attack")

	# Telegraph ring so players can read the attack and Dodge (Q)!
	var windup := 0.55 if frozen_timer > 0.0 else 0.42
	var hit_radius := attack_range + 10.0
	CombatFX.spawn_telegraph_ring(global_position, hit_radius, Color(1.0, 0.22, 0.22), windup)

	await get_tree().create_timer(windup).timeout
	if state == State.ATTACK and not _has_dealt_attack_hit and is_instance_valid(target):
		if global_position.distance_to(target.global_position) <= hit_radius:
			_has_dealt_attack_hit = true
			target.take_damage_from(attack_damage, self)
			Camera.shake_camera(4.0, 0.15)
	if state == State.ATTACK:
		state = State.CHASE if is_instance_valid(target) else State.IDLE


func _die() -> void:
	state = State.DEAD
	velocity = Vector2.ZERO
	if collision:
		collision.set_deferred("disabled", true)
	queue_redraw()
	enemy_died.emit(self)
	SFX.play("enemy_die", 0.5, 0.06)

	# Award Gold & Loot Drops to PlayerInventory!
	var gold_drop := randi_range(75, 100) if show_hp_bar_always else randi_range(16, 28)
	PlayerInventory.add_gold(gold_drop)
	var loot_label := "+%d G" % gold_drop
	if show_hp_bar_always:
		PlayerInventory.add_item("rune", 1)
		loot_label += " +Kristal Rune!"
	elif randf() < 0.65:
		PlayerInventory.add_item("slime_gel", 1)
		loot_label += " +Inti Monster"
	CombatFX.spawn_floating_title(global_position + Vector2(0, -24), loot_label, Color(1.0, 0.88, 0.28))
	NpcRelation.notify_enemy_killed(enemy_name)

	if can_respawn:
		_respawn_timer = respawn_cooldown
		NpcRelation.register_enemy_death(_spawn_id, respawn_cooldown)

	# Dramatic defeat burst (extra big for Mini-Boss / KingSlime!)
	if show_hp_bar_always:
		CombatFX.hitstop(0.11)
		CombatFX.screen_flash(Color(1.0, 0.85, 1.0, 0.5), 0.35)
		CombatFX.spawn_shockwave(global_position, 72.0, Color(0.85, 0.45, 1.0), 0.48, 4.5)
		CombatFX.spawn_shockwave(global_position, 44.0, Color.WHITE, 0.32, 3.0)
		CombatFX.spawn_hit_spark(global_position, _base_modulate, 22, 150.0)
		Camera.shake_camera(14.0, 0.35)
	else:
		CombatFX.hitstop(0.055)
		CombatFX.spawn_shockwave(global_position, 32.0, _base_modulate, 0.28, 2.5)
		CombatFX.spawn_hit_spark(global_position, _base_modulate, 12, 105.0)
		Camera.shake_camera(6.0, 0.18)

	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("death"):
		animated_sprite.play("death")
	else:
		if can_respawn:
			visible = false
		else:
			queue_free()


func _respawn() -> void:
	global_position = home_position
	health = max_health
	poise = max_poise
	is_staggered = false
	frozen_timer = 0.0
	wet_timer = 0.0
	burn_timer = 0.0
	curse_timer = 0.0
	_attack_cd_timer = 0.0
	target = null
	velocity = Vector2.ZERO
	modulate = _base_modulate
	state = State.IDLE
	visible = true
	if collision:
		collision.set_deferred("disabled", false)
	_play_anim("idle")
	health_changed.emit(health, max_health)
	queue_redraw()
	CombatFX.spawn_shockwave(global_position, 28.0, Color(0.85, 0.45, 1.0), 0.32, 2.5)


func _on_animation_finished() -> void:
	if state == State.DEAD:
		if can_respawn:
			visible = false
		else:
			queue_free()
	elif state == State.ATTACK:
		state = State.CHASE if is_instance_valid(target) else State.IDLE


func _acquire_target() -> void:
	var player := _find_active_player()
	if not is_instance_valid(player):
		target = null
		return
	var dist := global_position.distance_to(player.global_position)
	if dist <= detection_radius:
		target = player
	elif target == player and dist > leash_radius:
		target = null


func _find_active_player() -> BaseCharacter:
	var root := get_tree().current_scene
	if not root:
		return null
	for child in root.get_children():
		if child is BaseCharacter and child.visible and child.is_physics_processing():
			return child
	return null


func _update_facing_from_vec(vec: Vector2) -> void:
	if abs(vec.x) > abs(vec.y):
		last_facing = "right" if vec.x > 0.0 else "left"
	else:
		last_facing = "down" if vec.y > 0.0 else "up"


func _play_anim(prefix: String) -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	var anim_name: String
	var flip := false
	match last_facing:
		"up":
			anim_name = prefix + "_back"
		"left":
			anim_name = prefix + "_side"
			flip = true
		"right":
			anim_name = prefix + "_side"
			flip = false
		_:
			anim_name = prefix + "_front"

	if animated_sprite.sprite_frames.has_animation(anim_name):
		if animated_sprite.animation != anim_name:
			animated_sprite.play(anim_name)
		animated_sprite.flip_h = flip


func _flash_hit() -> void:
	modulate = Color(1.8, 0.5, 0.5, 1.0)
	var tween := create_tween()
	tween.tween_callback(_refresh_status_tint).set_delay(0.14)


func _draw() -> void:
	if state == State.DEAD:
		return
	if not show_hp_bar_always and health >= max_health and poise >= max_poise:
		return

	var bar_w := 20.0
	var bar_h := 3.0
	var pos := Vector2(-bar_w * 0.5, -16.0)
	var ratio := clampf(health / max_health, 0.0, 1.0)

	draw_rect(Rect2(pos - Vector2(1, 1), Vector2(bar_w + 2, bar_h + 2)), Color(0.08, 0.08, 0.1, 0.85))
	draw_rect(Rect2(pos, Vector2(bar_w, bar_h)), Color(0.18, 0.1, 0.25, 0.9) if is_ally else Color(0.25, 0.1, 0.1, 0.9))
	var hp_col := Color(0.68, 0.3, 1.0, 1.0) if is_ally else Color(0.9, 0.22, 0.22, 1.0)
	draw_rect(Rect2(pos, Vector2(bar_w * ratio, bar_h)), hp_col)

	# Poise bar right below HP bar (gold normally, bright cyan when STAGGERED!)
	var p_pos := Vector2(-bar_w * 0.5, -12.0)
	var p_ratio := clampf(poise / maxf(1.0, max_poise), 0.0, 1.0)
	draw_rect(Rect2(p_pos - Vector2(1, 0), Vector2(bar_w + 2, 2.5)), Color(0.06, 0.06, 0.09, 0.85))
	var p_col := Color(0.45, 0.95, 1.0, 1.0) if is_staggered else Color(0.96, 0.82, 0.22, 1.0)
	draw_rect(Rect2(p_pos, Vector2(bar_w * (1.0 if is_staggered else p_ratio), 1.8)), p_col)
