extends BaseNpc
class_name VillageNpc
## Living Village NPC with:
## - Exact workstation positioning (always works AT their actual workstation!)
## - Physical hand-delivery of produced goods to the NPC who needs them
## - Visiting the village dining table/stools after work to sit and eat
## - Live progress bar, role-specific `"work"` sprite animation, and economy dialog

enum ActivityState { TO_WORK, WORKING, DELIVERING, TO_DINING, DINING, RESTING, APPROACHING_PLAYER, DEFENDING, CHATTING_NPC, STORY_DIRECTED }

signal story_move_finished(npc: VillageNpc)

@export var npc_name: String = "Villager"
@export var dialog_lines: PackedStringArray = PackedStringArray(["Halo, petualang!"])
@export var default_facing: String = "down"
@export var heals_player: bool = false

## Activity role: "study_magic", "gather_herbs", "farming", "fishing",
## "blacksmith", "alchemy", "patrol_guard", "baking", "cooking", "mining", "merchant", "courier"
@export var activity_role: String = ""
@export var work_label: String = "Bekerja"
@export var output_item_name: String = "Hasil"
@export var produces_resource: String = ""
@export var consumes_resource: String = ""
@export var supplier_name: String = ""
## Sibling NPC node name to physically walk to and hand-deliver produced goods!
@export var delivery_target_name: String = ""
## Optional world-space seat position beside a village dining table to eat after work.
@export var dining_seat_pos: Vector2 = Vector2.ZERO
## True = seated on left stool facing RIGHT toward table; False = right stool facing LEFT.
@export var dining_face_right: bool = true
@export var work_duration: float = 4.2
@export var work_color: Color = Color(0.45, 0.88, 1.0)
## Optional secondary work spots (e.g., Bram's 6 tilled farm plots or Thorne's patrol posts).
## If empty, the NPC always works right at their spawn/workstation position (`home_pos`).
@export var patrol_offsets: PackedVector2Array = PackedVector2Array()

var home_pos: Vector2 = Vector2.ZERO
var act_state: ActivityState = ActivityState.TO_WORK
var _waypoint_idx: int = 0
var _work_progress: float = 0.0
var _state_timer: float = 0.0
var _fx_timer: float = 0.0
var _bob_time: float = 0.0
var _is_supplied_boost: bool = false
var _carrying_qty: int = 0
var _cycles_since_meal: int = 0
var completed_count: int = 0

var _work_prop_container: Node2D = null
var _placed_props: int = 0
var _nav_path: PackedVector2Array = PackedVector2Array()
var _nav_idx: int = 0
var _nav_goal: Vector2 = Vector2.INF
var _stuck_timer: float = 0.0
var _last_check_pos: Vector2 = Vector2.ZERO

var _approach_target: BaseCharacter = null
var _approach_timeout: float = 0.0
var _personal_approach_cooldown: float = 0.0
var _approach_check_timer: float = 1.5

# Overhead NPC-to-NPC eavesdrop banter & Defender raid AI
var _overhead_panel: PanelContainer = null
var _overhead_label: Label = null
var _overhead_timer: float = 0.0
var _banter_check_timer: float = 3.0
var _chat_partner: VillageNpc = null
var _chat_timer: float = 0.0
var _chat_resume_state: ActivityState = ActivityState.TO_WORK
var _defend_attack_cd: float = 0.0
var _is_playing_attack_anim: bool = false

# StoryMode / StoryManager directing & persistent state overrides
var story_state: String = "normal"
var story_trigger_id: String = ""
var story_dialog_override: PackedStringArray = PackedStringArray()
var _story_target_pos: Vector2 = Vector2.INF
var _story_arrive_dist: float = 6.0
var _story_follow_player: bool = false
var _story_follow_dist: float = 26.0
var _story_locked_ai: bool = false
var _story_saved_speed: float = 42.0

static var _cached_pathfinder: VillagePathfinder = null
static var _cached_map_id: int = -1
static var _next_global_approach_time: float = 12.0
static var _next_global_banter_time: float = 6.0


func _on_npc_ready() -> void:
	is_attackable = false
	speed = 42.0
	home_pos = global_position
	_update_facing(default_facing)
	act_state = ActivityState.RESTING
	_state_timer = randf_range(0.4, 1.4)
	_personal_approach_cooldown = randf_range(8.0, 22.0)
	_approach_check_timer = randf_range(1.2, 2.8)
	_banter_check_timer = randf_range(2.5, 6.0)
	_setup_overhead_bubble()

	if animated_sprite and not animated_sprite.animation_finished.is_connected(_on_npc_anim_finished):
		animated_sprite.animation_finished.connect(_on_npc_anim_finished)

	if activity_role == "farming":
		_work_prop_container = Node2D.new()
		_work_prop_container.name = name + "_Crops"
		_work_prop_container.z_index = -1
		get_parent().call_deferred("add_child", _work_prop_container)

	call_deferred("_apply_initial_story_state")


func _apply_initial_story_state() -> void:
	if is_instance_valid(StoryManager):
		StoryManager.apply_npc_state_to_node(self)


## Mengarahkan NPC berjalan ke koordinat tertentu lewat A* pathfinding untuk StoryMode.
func story_walk_to(target_pos: Vector2, speed_override: float = -1.0, arrive_dist: float = 6.0) -> void:
	if _story_saved_speed <= 0.0:
		_story_saved_speed = speed
	if speed_override > 0.0:
		speed = speed_override
	_story_follow_player = false
	_story_target_pos = target_pos
	_story_arrive_dist = maxf(4.0, arrive_dist)
	_nav_goal = Vector2.INF
	act_state = ActivityState.STORY_DIRECTED


## Membuat NPC mengikuti (escort) player aktif selama story berlangsung.
func story_follow_player(enable: bool, follow_dist: float = 26.0, speed_override: float = -1.0) -> void:
	if enable:
		if _story_saved_speed <= 0.0:
			_story_saved_speed = speed
		if speed_override > 0.0:
			speed = speed_override
		_story_follow_player = true
		_story_follow_dist = maxf(16.0, follow_dist)
		_story_target_pos = Vector2.INF
		act_state = ActivityState.STORY_DIRECTED
	else:
		_story_follow_player = false
		if not _story_locked_ai:
			story_release_control()


## Menahan NPC tetap di tempat (mode cutscene / pos jaga story) tanpa balik ke rutinitas desa.
func story_lock_in_place(facing: String = "") -> void:
	_story_locked_ai = true
	_story_follow_player = false
	_story_target_pos = Vector2.INF
	velocity = Vector2.ZERO
	act_state = ActivityState.STORY_DIRECTED
	if facing != "":
		_update_facing(facing)


## Mengubah arah hadap NPC dari StoryMode (`"up"`, `"down"`, `"left"`, `"right"`).
func story_set_facing(dir: String) -> void:
	if dir != "":
		default_facing = dir
		_update_facing(dir)


## Melepas kendali cutscene & mengembalikan NPC ke rutinitas normal (atau tetap terkunci jika `lock_ai`).
func story_release_control() -> void:
	speed = _story_saved_speed if _story_saved_speed > 0.0 else 42.0
	_story_follow_player = false
	_story_target_pos = Vector2.INF
	_story_locked_ai = false
	velocity = Vector2.ZERO
	act_state = ActivityState.RESTING
	_state_timer = 0.4


func _physics_process(delta: float) -> void:
	if not is_alive():
		return

	if act_state == ActivityState.STORY_DIRECTED:
		if _story_follow_player:
			var p: BaseCharacter = _find_active_player_for_story()
			if is_instance_valid(p):
				if global_position.distance_to(p.global_position) > _story_follow_dist:
					_walk_toward_point(p.global_position, _story_follow_dist)
				else:
					velocity = Vector2.ZERO
					face_target(p)
			else:
				velocity = Vector2.ZERO
		elif _story_target_pos != Vector2.INF:
			if _walk_toward_point(_story_target_pos, _story_arrive_dist):
				velocity = Vector2.ZERO
				_story_target_pos = Vector2.INF
				speed = _story_saved_speed if _story_saved_speed > 0.0 else 42.0
				story_move_finished.emit(self)
		else:
			velocity = Vector2.ZERO
			if is_instance_valid(player_nearby) and (is_dialog_active or TextBox.is_active):
				face_target(player_nearby)
		return

	if activity_role == "":
		return

	if is_dialog_active or TextBox.is_active or ShopUI.is_open():
		velocity = Vector2.ZERO
		if is_instance_valid(player_nearby):
			face_target(player_nearby)
		elif is_instance_valid(_approach_target):
			face_target(_approach_target)
		return

	if _personal_approach_cooldown > 0.0:
		_personal_approach_cooldown = maxf(0.0, _personal_approach_cooldown - delta)
	if _defend_attack_cd > 0.0:
		_defend_attack_cd = maxf(0.0, _defend_attack_cd - delta)

	# Village Monster Raid reaction: Guards & Mages defend, civilians call for help!
	if VillageRaid.is_raid_active():
		if _is_defender_role():
			if act_state != ActivityState.DEFENDING:
				act_state = ActivityState.DEFENDING
				show_overhead_text("Lindungi desa!", 2.5, Color(1.0, 0.85, 0.35))
			_process_defending(delta)
			return
		elif _overhead_timer <= 0.0 and randf() < 0.015:
			show_overhead_text("Tolong! Ada monster!", 2.4, Color(1.0, 0.5, 0.45))
	elif act_state == ActivityState.DEFENDING:
		act_state = ActivityState.TO_WORK

	if act_state != ActivityState.APPROACHING_PLAYER and act_state != ActivityState.CHATTING_NPC:
		if is_instance_valid(player_nearby) and global_position.distance_to(player_nearby.global_position) < 22.0:
			velocity = Vector2.ZERO
			face_target(player_nearby)
			return
		_try_initiate_player_approach(delta)
		_try_npc_banter(delta)

	match act_state:
		ActivityState.DEFENDING:
			_process_defending(delta)

		ActivityState.CHATTING_NPC:
			velocity = Vector2.ZERO
			_chat_timer -= delta
			if is_instance_valid(_chat_partner) and _chat_partner.is_alive():
				face_target(_chat_partner)
			if _chat_timer <= 0.0 or not is_instance_valid(_chat_partner) or not _chat_partner.is_alive():
				_chat_partner = null
				act_state = _chat_resume_state

		ActivityState.APPROACHING_PLAYER:
			_process_approaching_player(delta)

		ActivityState.RESTING:
			velocity = Vector2.ZERO
			_state_timer -= delta
			if _state_timer <= 0.0:
				act_state = ActivityState.TO_WORK

		ActivityState.TO_WORK:
			var work_pos := _get_current_work_spot()
			if _walk_toward_point(work_pos, 5.0):
				act_state = ActivityState.WORKING
				_work_progress = 0.0
				_fx_timer = 0.0
				_check_supply_consumption()
				_play_work_sprite_anim()

		ActivityState.WORKING:
			velocity = Vector2.ZERO
			_play_work_sprite_anim()
			var speed_mult: float = VillageEconomy.get_village_morale_multiplier()
			if _is_supplied_boost:
				speed_mult *= 1.5
			_work_progress += delta * speed_mult
			_fx_timer -= delta
			if _fx_timer <= 0.0:
				_fx_timer = 0.45
				_spawn_work_particle()
			queue_redraw()
			if _work_progress >= work_duration:
				_finish_work_at_station()

		ActivityState.DELIVERING:
			var recipient := _find_delivery_target()
			if not is_instance_valid(recipient):
				# Fallback: deposit directly if recipient not present
				_complete_delivery(null)
				return
			var drop_pos: Vector2 = recipient.home_pos + Vector2(0, 18)
			if _walk_toward_point(drop_pos, 22.0):
				_complete_delivery(recipient)

		ActivityState.TO_DINING:
			if dining_seat_pos == Vector2.ZERO:
				act_state = ActivityState.TO_WORK
				return
			var seat_world: Vector2 = get_parent().to_global(dining_seat_pos) if get_parent() is Node2D else dining_seat_pos
			if _walk_toward_point(seat_world, 5.0):
				global_position = seat_world
				act_state = ActivityState.DINING
				_state_timer = 4.1
				_fx_timer = 0.0
				_play_eat_sprite_anim()
				CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "Istirahat Makan", Color(1.0, 0.85, 0.45))

		ActivityState.DINING:
			velocity = Vector2.ZERO
			_state_timer -= delta
			_fx_timer -= delta
			if _fx_timer <= 0.0:
				_fx_timer = 0.9
				CombatFX.spawn_aura_particle(global_position + Vector2(0, -10), Color(1.0, 0.9, 0.5), 14.0, 2.0, 0.35)
			queue_redraw()
			if _state_timer <= 0.0:
				_cycles_since_meal = 0
				act_state = ActivityState.TO_WORK


func _process(delta: float) -> void:
	super._process(delta)
	_bob_time += delta * 5.0
	if _overhead_timer > 0.0:
		_overhead_timer -= delta
		if _overhead_timer <= 0.0 and is_instance_valid(_overhead_panel):
			_overhead_panel.visible = false
	if is_instance_valid(player_nearby) or act_state in [ActivityState.WORKING, ActivityState.DELIVERING, ActivityState.DINING, ActivityState.APPROACHING_PLAYER]:
		queue_redraw()


func _setup_overhead_bubble() -> void:
	_overhead_panel = PanelContainer.new()
	_overhead_panel.z_index = 20
	_overhead_panel.position = Vector2(-52, -38)
	_overhead_panel.custom_minimum_size = Vector2(104, 12)
	_overhead_panel.visible = false
	_overhead_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.07, 0.11, 0.88)
	st.border_color = Color(0.7, 0.78, 0.92, 0.85)
	st.set_border_width_all(1)
	st.set_corner_radius_all(3)
	st.content_margin_left = 4
	st.content_margin_right = 4
	st.content_margin_top = 1
	st.content_margin_bottom = 1
	_overhead_panel.add_theme_stylebox_override("panel", st)
	add_child(_overhead_panel)

	_overhead_label = Label.new()
	_overhead_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overhead_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overhead_label.custom_minimum_size = Vector2(96, 8)
	_overhead_label.add_theme_font_size_override("font_size", 5)
	_overhead_label.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	_overhead_panel.add_child(_overhead_label)


func show_overhead_text(text: String, duration: float = 3.0, text_color: Color = Color(0.96, 0.97, 1.0)) -> void:
	if not is_instance_valid(_overhead_panel) or not is_instance_valid(_overhead_label):
		return
	_overhead_label.text = text
	_overhead_label.add_theme_color_override("font_color", text_color)
	_overhead_panel.visible = true
	_overhead_timer = duration


func _is_defender_role() -> bool:
	return activity_role in ["study_magic", "gather_herbs", "patrol_guard", "alchemy"]


func _on_npc_anim_finished() -> void:
	if _is_playing_attack_anim:
		_is_playing_attack_anim = false


func _process_defending(_delta: float) -> void:
	var raider := VillageRaid.get_nearest_raider(global_position)
	if not is_instance_valid(raider):
		velocity = Vector2.ZERO
		act_state = ActivityState.TO_WORK
		return

	var is_melee := (activity_role == "patrol_guard")
	var desired_range := 26.0 if is_melee else 82.0
	var dist := global_position.distance_to(raider.global_position)

	if dist > desired_range:
		if not _is_playing_attack_anim:
			_walk_toward_point(raider.global_position, desired_range * 0.85)
		return

	velocity = Vector2.ZERO
	face_target(raider)
	if _defend_attack_cd <= 0.0:
		_defend_attack_cd = 1.15 if is_melee else 1.45
		_perform_defender_attack(raider, is_melee)


func _perform_defender_attack(raider: BaseEnemy, is_melee: bool) -> void:
	var dir := (raider.global_position - global_position).normalized()
	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("attack"):
		_is_playing_attack_anim = true
		animated_sprite.flip_h = dir.x < 0.0
		animated_sprite.play("attack")

	if is_melee:
		CombatFX.spawn_slash(global_position, dir, Color(1.0, 0.85, 0.35), 26.0)
		raider.take_damage(18.0, dir, Color(1.0, 0.85, 0.35), false, "heavy", 20.0)
	else:
		var col := work_color
		CombatFX.spawn_projectile(global_position + dir * 10.0, dir, 220.0, col, 16.0, 4.5, false, 1.0)
		CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), 16.0, col, 0.35)


func start_npc_chat(partner: VillageNpc, duration: float = 4.6) -> void:
	if act_state != ActivityState.CHATTING_NPC:
		_chat_resume_state = act_state
	act_state = ActivityState.CHATTING_NPC
	_chat_partner = partner
	_chat_timer = duration
	velocity = Vector2.ZERO
	if is_instance_valid(partner):
		face_target(partner)


func _try_npc_banter(delta: float) -> void:
	if act_state in [ActivityState.DINING, ActivityState.APPROACHING_PLAYER, ActivityState.DEFENDING, ActivityState.CHATTING_NPC, ActivityState.STORY_DIRECTED]:
		return
	if is_instance_valid(StoryManager) and StoryManager.is_playing():
		return
	_banter_check_timer -= delta
	if _banter_check_timer > 0.0:
		return
	_banter_check_timer = randf_range(3.5, 6.0)

	var now := Time.get_ticks_msec() * 0.001
	if now < _next_global_banter_time or _overhead_timer > 0.0 or not get_parent():
		return

	# Look for a nearby sibling VillageNpc who is free to stop and chat face-to-face!
	var partner: VillageNpc = null
	for sib in get_parent().get_children():
		if sib is VillageNpc and sib != self and sib.is_alive():
			var peer := sib as VillageNpc
			if peer.act_state in [ActivityState.DINING, ActivityState.APPROACHING_PLAYER, ActivityState.DEFENDING, ActivityState.CHATTING_NPC]:
				continue
			if global_position.distance_to(peer.global_position) <= 66.0 and peer._overhead_timer <= 0.0:
				partner = peer
				break
	if not is_instance_valid(partner):
		return

	_next_global_banter_time = now + randf_range(10.0, 16.0)
	var pair := _pick_banter_lines(partner)
	# Both NPCs stop walking and face each other directly for the entire conversation!
	start_npc_chat(partner, 4.7)
	partner.start_npc_chat(self, 4.7)
	show_overhead_text(pair[0], 3.0)
	var reply_text: String = pair[1]
	get_tree().create_timer(1.6).timeout.connect(func() -> void:
		if is_instance_valid(partner) and partner.is_alive() and partner.act_state == ActivityState.CHATTING_NPC:
			partner.face_target(self)
			partner.show_overhead_text(reply_text, 3.0)
	)


func _pick_banter_lines(partner: VillageNpc) -> Array[String]:
	var p_name := NpcRelation.get_active_player_name()
	var my_score := NpcRelation.get_score(npc_name)
	if my_score <= -20:
		return [
			"Si %s itu kemarin ketus banget ke aku..." % p_name,
			"Serius? Aku bakal naikkan harga buat %s!" % p_name,
		]
	if my_score >= 30:
		return [
			"%s baik banget, selalu bantu desa kita!" % p_name,
			"Iya! Kalau %s mampir, kasih diskon spesial ya!" % p_name,
		]
	if VillageEconomy.get_stock("meal") > 0:
		return [
			"Sup di kedai hari ini wangi banget ya, %s!" % partner.npc_name,
			"Betul! Habis kerja nanti kita makan bareng!",
		]
	return [
		"Kerjaan hari ini lancar, %s?" % partner.npc_name,
		"Lancar! Pasokan desa harus tetap jalan!",
	]


func _find_active_player() -> BaseCharacter:
	if is_instance_valid(player_nearby) and player_nearby.visible and player_nearby.is_physics_processing():
		return player_nearby
	var root := get_tree().current_scene
	if not root:
		return null
	return _find_active_player_recursive(root)


func _find_active_player_recursive(node: Node) -> BaseCharacter:
	if node is BaseCharacter and node.visible and node.is_physics_processing() and node.is_alive():
		return node as BaseCharacter
	for child in node.get_children():
		var found := _find_active_player_recursive(child)
		if found:
			return found
	return null


func _try_initiate_player_approach(delta: float) -> void:
	if act_state not in [ActivityState.RESTING, ActivityState.TO_WORK]:
		return
	if _personal_approach_cooldown > 0.0:
		return
	_approach_check_timer -= delta
	if _approach_check_timer > 0.0:
		return
	_approach_check_timer = randf_range(2.2, 3.6)

	var now := Time.get_ticks_msec() * 0.001
	if now < _next_global_approach_time:
		return

	var player := _find_active_player()
	if not is_instance_valid(player) or not player.can_move or player.is_attacking:
		return

	var dist := global_position.distance_to(player.global_position)
	if dist < 38.0 or dist > 155.0:
		return

	# Natural chance so villagers approach occasionally, not constantly
	if randf() > 0.42:
		return

	_approach_target = player
	_approach_timeout = 6.5
	_next_global_approach_time = now + randf_range(22.0, 34.0)
	_personal_approach_cooldown = 48.0
	act_state = ActivityState.APPROACHING_PLAYER
	_nav_path.clear()
	_nav_goal = Vector2.INF

	var tier := NpcRelation.get_npc_tier(npc_name)
	var callout := "Hei, kau!" if tier == NpcRelation.Tier.HOSTILE else "Hei, tunggu sebentar!"
	var callout_col := NpcRelation.get_tier_color(NpcRelation.get_score(npc_name))
	CombatFX.spawn_floating_title(global_position + Vector2(0, -26), callout, callout_col)
	queue_redraw()


func _process_approaching_player(delta: float) -> void:
	_approach_timeout -= delta
	if (
		not is_instance_valid(_approach_target)
		or not _approach_target.visible
		or not _approach_target.can_move
		or _approach_timeout <= 0.0
		or global_position.distance_to(_approach_target.global_position) > 195.0
	):
		_approach_target = null
		act_state = ActivityState.TO_WORK
		queue_redraw()
		return

	if _walk_toward_point(_approach_target.global_position, 26.0):
		velocity = Vector2.ZERO
		face_target(_approach_target)
		var target := _approach_target
		_approach_target = null
		act_state = ActivityState.RESTING
		_state_timer = 1.4
		_start_approach_dialog(target)


func _start_approach_dialog(target: BaseCharacter) -> void:
	if TextBox.is_active:
		return
	NpcRelation.set_active_player(target)
	is_dialog_active = true
	face_target(target)
	queue_redraw()
	var entries := _build_interactive_question_entries(true)
	TextBox.start_dialog(entries, false)


func _personalize_line_for_active_player(line: String) -> String:
	if NpcRelation.active_player_id != "Rein":
		return line
	var out := line
	out = out.replace("Cincin sihir milikmu menyimpan kekuatan besar — tekan Tab untuk memilih cincin.", "Armor Mecha milikmu sangat tangguh — tekan Shift+F kapan saja untuk mengaktifkannya.")
	out = out.replace("Aku lihat Reinhard sedang berlatih di dekat rumah timur laut.", "Aku lihat Han sedang berkeliling di sekitar desa.")
	out = out.replace("Sekarang dia juga sudah mahir bertarung dalam wujud manusianya!", "Kalian berdua makin kompak menjaga keamanan desa ini!")
	out = out.replace("Hai Han!", "Hai Reinhard!")
	out = out.replace(", Han.", ", Reinhard.")
	out = out.replace("Han", "Reinhard")
	return out


func _get_current_work_spot() -> Vector2:
	if patrol_offsets.size() > 0:
		return home_pos + patrol_offsets[_waypoint_idx]
	return home_pos


func _get_pathfinder() -> VillagePathfinder:
	var map_root := get_parent().get_parent() as Node2D if get_parent() else null
	if not is_instance_valid(map_root):
		return null
	var mid := map_root.get_instance_id()
	if _cached_pathfinder == null or _cached_map_id != mid:
		_cached_pathfinder = VillagePathfinder.new()
		_cached_pathfinder.build_from_map(map_root)
		_cached_map_id = mid
	return _cached_pathfinder


func _walk_toward_point(goal: Vector2, arrival: float) -> bool:
	if global_position.distance_to(goal) <= arrival:
		_nav_path.clear()
		_nav_goal = Vector2.INF
		velocity = Vector2.ZERO
		return true

	# Recompute smart A* road-preferring path whenever goal changes
	if _nav_goal.distance_to(goal) > 8.0 or _nav_idx >= _nav_path.size():
		var pf := _get_pathfinder()
		_nav_goal = goal
		_nav_idx = 0
		_stuck_timer = 0.0
		_last_check_pos = global_position
		if pf:
			_nav_path = pf.find_path(global_position, goal)
		else:
			_nav_path = PackedVector2Array([goal])

	var next_pt: Vector2 = _nav_path[_nav_idx]
	var saved_mask := collision_mask
	collision_mask = 1  # Collide with World only during routine navigation
	var step_arrival := arrival if (_nav_idx == _nav_path.size() - 1) else 7.0
	var reached_step := move_to(next_pt, step_arrival)
	collision_mask = saved_mask

	if reached_step:
		_nav_idx += 1
		if _nav_idx >= _nav_path.size():
			_nav_path.clear()
			_nav_goal = Vector2.INF
			return true
	else:
		# Unstuck guard: if blocked for >0.8s, nudge around or refresh path
		_stuck_timer += get_physics_process_delta_time()
		if _stuck_timer >= 0.8:
			_stuck_timer = 0.0
			if global_position.distance_to(_last_check_pos) < 3.0:
				_nav_goal = Vector2.INF
			_last_check_pos = global_position

	return false


func _play_eat_sprite_anim() -> void:
	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("eat"):
		animated_sprite.flip_h = not dining_face_right
		animated_sprite.play("eat")
	else:
		_update_facing("right" if dining_face_right else "left")


func _find_delivery_target() -> VillageNpc:
	if delivery_target_name == "" or not get_parent():
		return null
	return get_parent().get_node_or_null(delivery_target_name) as VillageNpc


func _check_supply_consumption() -> void:
	_is_supplied_boost = false
	if consumes_resource == "":
		return
	if VillageEconomy.try_consume(consumes_resource, 1):
		_is_supplied_boost = true
		var item_lbl := VillageEconomy.get_label(consumes_resource)
		CombatFX.spawn_floating_title(
			global_position + Vector2(0, -26),
			"PAKAI %s!" % item_lbl,
			Color(0.55, 1.0, 0.7)
		)


func _finish_work_at_station() -> void:
	completed_count += 1
	_cycles_since_meal += 1
	_work_progress = 0.0
	var qty := 2 if _is_supplied_boost else 1
	_is_supplied_boost = false

	if activity_role == "farming":
		_plant_wheat_crop()

	if patrol_offsets.size() > 0:
		_waypoint_idx = (_waypoint_idx + 1) % patrol_offsets.size()

	# If this NPC has a physical recipient in the village, CARRY the goods there manually!
	if delivery_target_name != "" and is_instance_valid(_find_delivery_target()):
		_carrying_qty = qty
		act_state = ActivityState.DELIVERING
		CombatFX.spawn_floating_title(
			global_position + Vector2(0, -24),
			"Bawa %s -> %s" % [output_item_name, delivery_target_name],
			work_color
		)
	else:
		if produces_resource != "":
			VillageEconomy.add_resource(produces_resource, qty)
		CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "+%d %s" % [qty, output_item_name], work_color)
		CombatFX.spawn_hit_spark(global_position + Vector2(0, -2), work_color, 6, 55.0)
		_choose_next_after_cycle()
	queue_redraw()


func _complete_delivery(recipient: VillageNpc) -> void:
	var qty := maxi(1, _carrying_qty)
	_carrying_qty = 0
	if produces_resource != "":
		VillageEconomy.add_resource(produces_resource, qty)

	var target_lbl := recipient.npc_name if is_instance_valid(recipient) else "Gudang"
	CombatFX.spawn_floating_title(
		global_position + Vector2(0, -24),
		"+%d %s -> %s!" % [qty, output_item_name, target_lbl],
		Color(0.55, 1.0, 0.65)
	)
	CombatFX.spawn_hit_spark(global_position + Vector2(0, -4), work_color, 8, 65.0)
	_choose_next_after_cycle()
	queue_redraw()


func _choose_next_after_cycle() -> void:
	# Every 2 completed cycles, walk to the village dining table to sit and eat!
	if dining_seat_pos != Vector2.ZERO and _cycles_since_meal >= 2:
		act_state = ActivityState.TO_DINING
	else:
		act_state = ActivityState.RESTING
		_state_timer = randf_range(0.8, 1.6)
		_update_facing(default_facing)


func _play_work_sprite_anim() -> void:
	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("work"):
		animated_sprite.flip_h = false
		if animated_sprite.animation != "work":
			animated_sprite.play("work")
	else:
		_update_facing(default_facing)


func _spawn_work_particle() -> void:
	match activity_role:
		"blacksmith":
			CombatFX.spawn_hit_spark(global_position + Vector2(8, 2), Color(1.0, 0.65, 0.15), 5, 65.0)
			CombatFX.spawn_aura_particle(global_position + Vector2(6, -2), Color(1.0, 0.45, 0.1), 24.0, 2.5, 0.35)
		"farming":
			CombatFX.spawn_aura_particle(global_position + Vector2(randf_range(-8, 8), 4), Color(0.35, 0.85, 1.0), 14.0, 2.2, 0.35)
		"fishing":
			# Exact ripple IN THE BLUE WATER left of the pier!
			CombatFX.spawn_shockwave(global_position + Vector2(-20, 10), 10.0, Color(0.5, 0.92, 1.0), 0.45, 1.5)
		"alchemy":
			var c := Color(1.0, 0.45, 0.8) if randf() < 0.5 else Color(0.35, 1.0, 0.65)
			CombatFX.spawn_aura_particle(global_position + Vector2(randf_range(-6, 6), -2), c, 22.0, 2.8, 0.5)
		"study_magic":
			CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), 14.0, Color(0.75, 0.45, 1.0), 0.45)
		"gather_herbs":
			CombatFX.spawn_aura_particle(global_position + Vector2(randf_range(-7, 7), 4), Color(0.45, 0.95, 0.45), 18.0, 2.4, 0.4)
		"baking":
			CombatFX.spawn_aura_particle(global_position + Vector2(randf_range(-6, 6), -4), Color(1.0, 0.88, 0.55), 22.0, 2.5, 0.45)
		"cooking":
			CombatFX.spawn_aura_particle(global_position + Vector2(randf_range(-5, 5), -6), Color(1.0, 0.95, 0.85), 26.0, 2.8, 0.5)
		"mining":
			CombatFX.spawn_hit_spark(global_position + Vector2(8, 2), Color(0.85, 0.9, 1.0), 5, 65.0)
		"merchant":
			CombatFX.spawn_aura_particle(global_position + Vector2(randf_range(-6, 6), -2), Color(1.0, 0.88, 0.25), 20.0, 2.4, 0.4)
		"courier":
			CombatFX.spawn_aura_particle(global_position + Vector2(0, 4), Color(0.45, 0.9, 1.0), 18.0, 2.2, 0.35)


func _plant_wheat_crop() -> void:
	if not is_instance_valid(_work_prop_container) or _placed_props >= 8:
		return
	var crop := _WheatCropProp.new()
	crop.global_position = global_position + Vector2(randf_range(-6, 6), 6)
	_work_prop_container.add_child(crop)
	_placed_props += 1


func _on_body_entered(body: Node2D) -> void:
	super._on_body_entered(body)
	if body is BaseCharacter:
		queue_redraw()


func _on_body_exited(body: Node2D) -> void:
	super._on_body_exited(body)
	if body is BaseCharacter:
		queue_redraw()


func _can_interact() -> bool:
	return true


func _find_active_player_for_story() -> BaseCharacter:
	var root := get_tree().current_scene
	if not root:
		return null
	for child in root.get_children():
		if child is BaseCharacter and child.visible and child.is_physics_processing():
			return child
	for child in root.get_children():
		if child is BaseCharacter and child.visible:
			return child
	return null


func _interact_with_player() -> void:
	if is_instance_valid(StoryManager):
		StoryManager.notify_npc_interacted(npc_name, self)
		if story_trigger_id != "" and not StoryManager.is_completed(story_trigger_id) and not StoryManager.is_playing():
			is_dialog_active = false
			if StoryManager.play(story_trigger_id):
				return

	super._interact_with_player()
	if is_instance_valid(player_nearby):
		NpcRelation.set_active_player(player_nearby)
	queue_redraw()

	var score := NpcRelation.get_score(npc_name)
	var tier := NpcRelation.get_tier(score)
	var badge := NpcRelation.get_badge_text(npc_name)
	var badge_col := NpcRelation.get_tier_color(score)

	var entries: Array = []

	# 1. Check if player is turning in a completed Economy Request!
	if NpcRelation.is_request_ready_to_turn_in(npc_name):
		var done_req := NpcRelation.complete_active_request()
		var r_gold: int = int(done_req.get("reward_gold", 50))
		var r_res: String = str(done_req.get("reward_resource", ""))
		var r_qty: int = int(done_req.get("reward_qty", 2))
		var new_sc := NpcRelation.get_score(npc_name)
		var new_badge := NpcRelation.get_badge_text(npc_name)
		var new_col := NpcRelation.get_tier_color(new_sc)
		CombatFX.spawn_floating_title(global_position + Vector2(0, -28), "MISI SELESAI! +%d G" % r_gold, Color(0.45, 1.0, 0.6))
		entries.append({
			"name": npc_name,
			"text": "Luar biasa! Terima kasih sudah membereskan monster itu! Ini bayaran %d G untukmu, dan pasokan %s (+%d) desa kembali aman!" % [r_gold, VillageEconomy.get_label(r_res), r_qty],
			"relation_badge": new_badge,
			"relation_color": new_col,
		})
		TextBox.start_dialog(entries, false)
		return

	# Healing logic reacts to relationship tier!
	if heals_player and is_instance_valid(player_nearby):
		if tier == NpcRelation.Tier.HOSTILE:
			entries.append({
				"name": npc_name,
				"text": "Maaf, setelah sikapmu padaku, aku tidak mau membuang sihir penyembuhku untukmu.",
				"relation_badge": badge,
				"relation_color": badge_col,
			})
		else:
			player_nearby.heal(BaseCharacter.MAX_HEALTH)
			if tier == NpcRelation.Tier.TRUSTED:
				player_nearby.add_stamina(BaseCharacter.MAX_STAMINA)
			CombatFX.spawn_shockwave(player_nearby.global_position, 34.0, Color(0.35, 1.0, 0.55), 0.35, 2.5)

	# Tier-aware greeting (personalized for Han vs Reinhard! Respects Story dialog override!)
	var active_lines := story_dialog_override if story_dialog_override.size() > 0 else dialog_lines
	var base_line := _personalize_line_for_active_player(active_lines[0] if active_lines.size() > 0 else "Halo, petualang!")
	var greeting := NpcRelation.get_tier_greeting(npc_name, base_line)
	entries.append({
		"name": npc_name,
		"text": greeting,
		"relation_badge": badge,
		"relation_color": badge_col,
	})

	# Only share extra lore & work progress if not Hostile
	if tier != NpcRelation.Tier.HOSTILE:
		for i in range(1, active_lines.size()):
			entries.append({
				"name": npc_name,
				"text": _personalize_line_for_active_player(active_lines[i]),
				"relation_badge": badge,
				"relation_color": badge_col,
			})

		if activity_role != "":
			var pct: int = int(round(clampf(_work_progress / maxf(0.1, work_duration), 0.0, 1.0) * 100.0))
			var stock_val: int = VillageEconomy.get_stock(produces_resource) if produces_resource != "" else completed_count
			var state_desc := work_label
			if act_state == ActivityState.DELIVERING:
				state_desc = "Mengantar %s ke %s" % [output_item_name, delivery_target_name]
			elif act_state in [ActivityState.TO_DINING, ActivityState.DINING]:
				state_desc = "Istirahat makan di meja kedai"
			var status_text := "[%s (%d%%) | Stok %s: %d]" % [state_desc, pct, output_item_name, stock_val]
			if consumes_resource != "":
				var in_lbl := VillageEconomy.get_label(consumes_resource)
				var in_stock := VillageEconomy.get_stock(consumes_resource)
				status_text += "\nPasokan %s dari %s: %d" % [in_lbl, supplier_name, in_stock]
			entries.append({
				"name": npc_name,
				"text": status_text,
				"relation_badge": badge,
				"relation_color": badge_col,
			})

	# Append interactive response prompt (or Economy Request if stock is low!)
	var avail_req := NpcRelation.get_available_economy_request(npc_name, activity_role)
	if not avail_req.is_empty() and tier != NpcRelation.Tier.HOSTILE:
		entries.append({
			"name": npc_name,
			"text": str(avail_req.get("prompt", "")),
			"relation_badge": badge,
			"relation_color": badge_col,
			"choices": [
				{
					"label": "Siap, aku bantu bereskan! (+%d G)" % int(avail_req.get("reward_gold", 50)),
					"tone": "neutral",
					"callback": func() -> void:
						NpcRelation.accept_economy_request(avail_req)
						CombatFX.spawn_floating_title(global_position + Vector2(0, -28), "Misi Diterima!", Color(0.45, 0.95, 1.0)),
					"next_lines": [
						{
							"name": npc_name,
							"text": "Terima kasih banyak! Kabari aku lagi setelah 2 monster di luar desa kalah ya!",
							"relation_badge": badge,
							"relation_color": badge_col,
						}
					],
				},
				{
					"label": "Buka Toko (%s)" % PlayerInventory.get_price_modifier_label(npc_name),
					"tone": "neutral",
					"callback": func() -> void:
						ShopUI.call_deferred("open_shop", npc_name, activity_role, produces_resource),
					"next_lines": [],
				},
				{
					"label": "Maaf, aku belum sempat sekarang.",
					"tone": "neutral",
					"next_lines": [
						{
							"name": npc_name,
							"text": "Tidak apa-apa, kabari saja kalau sempat nanti.",
							"relation_badge": badge,
							"relation_color": badge_col,
						}
					],
				},
			],
		})
	else:
		var q_entries := _build_interactive_question_entries(false)
		for q in q_entries:
			entries.append(q)

	TextBox.start_dialog(entries, false)


func _build_interactive_question_entries(is_approach: bool) -> Array:
	var prompt_data := NpcRelation.get_interactive_prompt(npc_name, activity_role, is_approach)
	var score := NpcRelation.get_score(npc_name)
	var badge := NpcRelation.get_badge_text(npc_name)
	var badge_col := NpcRelation.get_tier_color(score)

	var built_choices: Array = []
	for ch in prompt_data.get("choices", []):
		var delta_val: int = int(ch.get("delta", 0))
		var reply_text: String = str(ch.get("reply", "..."))
		var mem_text: String = str(ch.get("memory", ""))
		var tone: String = str(ch.get("tone", "neutral"))
		var effective_delta := delta_val
		if delta_val > 0 and not NpcRelation.can_gain_chat_relation_today(npc_name):
			effective_delta = 0
		var new_score_preview := clampi(score + effective_delta, NpcRelation.MIN_SCORE, NpcRelation.MAX_SCORE)
		var new_badge := "[%s] %s (%s%d) · H%d" % [
			NpcRelation.active_player_id,
			NpcRelation.get_tier_label(new_score_preview),
			"+" if new_score_preview > 0 else "",
			new_score_preview,
			NpcRelation.current_day,
		]
		var new_badge_col := NpcRelation.get_tier_color(new_score_preview)
		var final_reply := reply_text
		if delta_val > 0 and effective_delta == 0:
			final_reply += "\n(Relasi obrolan hari ini sudah maks—coba lagi besok!)"

		built_choices.append({
			"label": str(ch.get("label", "...")),
			"tone": tone,
			"callback": _on_relation_choice_picked.bind(delta_val, mem_text),
			"next_lines": [
				{
					"name": npc_name,
					"text": final_reply,
					"relation_badge": new_badge,
					"relation_color": new_badge_col,
				}
			],
		})

	var price_tag := PlayerInventory.get_price_modifier_label(npc_name)
	built_choices.append({
		"label": "Buka Toko (%s)" % price_tag,
		"tone": "neutral",
		"callback": func() -> void:
			ShopUI.call_deferred("open_shop", npc_name, activity_role, produces_resource),
		"next_lines": [],
	})

	return [
		{
			"name": npc_name,
			"text": str(prompt_data.get("prompt", "Bagaimana kabarmu?")),
			"relation_badge": badge,
			"relation_color": badge_col,
			"choices": built_choices,
		}
	]


func _on_relation_choice_picked(delta_val: int, mem_text: String) -> void:
	var old_score := NpcRelation.get_score(npc_name)
	var new_score := NpcRelation.change_score(npc_name, delta_val, true, mem_text)
	var actual_delta := new_score - old_score
	var tier_lbl := NpcRelation.get_tier_label(new_score)
	if actual_delta > 0:
		CombatFX.spawn_floating_title(
			global_position + Vector2(0, -28),
			"+%d Relasi (%s)" % [actual_delta, tier_lbl],
			Color(0.38, 0.96, 0.56)
		)
		CombatFX.spawn_aura_particle(global_position + Vector2(0, -10), Color(0.42, 0.96, 0.6), 24.0, 3.0, 0.55)
	elif actual_delta < 0:
		CombatFX.spawn_floating_title(
			global_position + Vector2(0, -28),
			"%d Relasi (%s)" % [actual_delta, tier_lbl],
			Color(0.96, 0.28, 0.28)
		)
		CombatFX.spawn_hit_spark(global_position + Vector2(0, -8), Color(0.96, 0.3, 0.28), 8, 65.0)
	queue_redraw()


func _draw() -> void:
	# 0. Golden Story Quest "!" marker above NPC when they have an active uncompleted Story trigger!
	if story_trigger_id != "" and is_instance_valid(StoryManager) and not StoryManager.is_completed(story_trigger_id) and not TextBox.is_active:
		var bob := sin(_bob_time * 1.8) * 1.6
		var pos := Vector2(-6.0, -35.0 + bob)
		var gold := Color(1.0, 0.86, 0.24)
		draw_rect(Rect2(pos, Vector2(12.0, 12.0)), Color(0.1, 0.07, 0.02, 0.94))
		draw_rect(Rect2(pos, Vector2(12.0, 12.0)), gold, false, 1.0)
		draw_rect(Rect2(pos + Vector2(5.0, 2.0), Vector2(2.0, 5.0)), gold)
		draw_rect(Rect2(pos + Vector2(5.0, 8.5), Vector2(2.0, 2.0)), gold)

	# 1. Carried item bundle visible above NPC while physically delivering!
	if act_state == ActivityState.DELIVERING and _carrying_qty > 0:
		var bob := sin(_bob_time * 1.5) * 1.2
		var p := Vector2(-5.0, -24.0 + bob)
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(12, 9)), Color(0.08, 0.07, 0.11, 0.95))
		draw_rect(Rect2(p, Vector2(10, 7)), work_color)
		draw_rect(Rect2(p + Vector2(2, 2), Vector2(6, 2)), Color(1, 1, 1, 0.75))

	# 2. Live work progress bar while working AT their workstation
	elif activity_role != "" and act_state == ActivityState.WORKING and not is_dialog_active and not TextBox.is_active:
		var ratio: float = clampf(_work_progress / maxf(0.1, work_duration), 0.0, 1.0)
		var bw := 22.0
		var bh := 3.0
		var bp := Vector2(-bw * 0.5, -20.0)
		draw_rect(Rect2(bp - Vector2(1, 1), Vector2(bw + 2, bh + 2)), Color(0.06, 0.06, 0.1, 0.85))
		draw_rect(Rect2(bp, Vector2(bw, bh)), Color(0.16, 0.16, 0.22, 0.9))
		draw_rect(Rect2(bp, Vector2(bw * ratio, bh)), work_color)

	# 3. Approaching-player floating alert bubble ("?" or "!")
	if act_state == ActivityState.APPROACHING_PLAYER and not is_dialog_active and not TextBox.is_active:
		var bob := sin(_bob_time * 1.6) * 1.6
		var pos := Vector2(-6.0, -33.0 + bob)
		var tier_col := NpcRelation.get_tier_color(NpcRelation.get_score(npc_name))
		draw_rect(Rect2(pos, Vector2(12.0, 11.0)), Color(0.08, 0.09, 0.14, 0.94))
		draw_rect(Rect2(pos, Vector2(12.0, 11.0)), tier_col, false, 1.0)
		# Crisp pixel "!" / "?" mark inside bubble
		draw_rect(Rect2(pos + Vector2(5.0, 2.0), Vector2(2.0, 4.5)), tier_col)
		draw_rect(Rect2(pos + Vector2(5.0, 7.5), Vector2(2.0, 1.8)), tier_col)

	# 4. Floating speech bubble indicator when player is nearby (tinted by relationship tier!)
	elif is_instance_valid(player_nearby) and not is_dialog_active and not TextBox.is_active:
		var bob := sin(_bob_time) * 1.5
		var pos := Vector2(-8.0, -33.0 + bob)
		var tier_col := NpcRelation.get_tier_color(NpcRelation.get_score(npc_name))
		var bg_rect := Rect2(pos, Vector2(16.0, 10.0))
		draw_rect(bg_rect, Color(0.08, 0.09, 0.14, 0.9))
		draw_rect(bg_rect, tier_col, false, 1.0)
		for i in range(3):
			draw_rect(Rect2(pos + Vector2(3.5 + i * 4.0, 4.0), Vector2(2.0, 2.0)), tier_col)


class _WheatCropProp extends Node2D:
	func _ready() -> void:
		scale = Vector2(0.1, 0.1)
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		draw_rect(Rect2(-4, -2, 8, 4), Color(0.22, 0.55, 0.2))
		draw_rect(Rect2(-3, -6, 2, 5), Color(0.92, 0.78, 0.24))
		draw_rect(Rect2(0, -7, 2, 6), Color(0.98, 0.85, 0.3))
		draw_rect(Rect2(2, -5, 2, 4), Color(0.88, 0.72, 0.2))
