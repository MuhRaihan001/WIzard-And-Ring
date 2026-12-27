extends CanvasLayer
## Global Shop & Inventory UI autoload (`ShopUI`).
##
## Press `I` or `B` to toggle the Player Inventory.
## Call [method open_shop] from any NPC to open their live-stock Shop menu
## with relationship-based discounts or markups.

enum Mode { CLOSED, INVENTORY, SHOP_BUY, SHOP_SELL }

var mode: Mode = Mode.CLOSED
var _shop_npc_name: String = ""
var _shop_role: String = ""
var _shop_produces: String = ""

var _backdrop: ColorRect
var _panel: PanelContainer
var _title_lbl: Label
var _gold_lbl: Label
var _sub_row: HBoxContainer
var _relation_lbl: Label
var _buy_tab_btn: Button
var _sell_tab_btn: Button
var _list_vbox: VBoxContainer
var _status_lbl: Label


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	PlayerInventory.gold_changed.connect(_on_economy_updated)
	PlayerInventory.inventory_changed.connect(_refresh_view)
	VillageEconomy.resource_changed.connect(_on_village_stock_changed)


func is_open() -> bool:
	return mode != Mode.CLOSED


func open_inventory() -> void:
	if TextBox.is_active:
		return
	SFX.play("ui_click", -2.0, 0.03)
	mode = Mode.INVENTORY
	_backdrop.visible = true
	_panel.visible = true
	_status_lbl.text = "Tekan [I] atau [Esc] untuk tutup."
	_refresh_view()


func open_shop(npc_name: String, role: String, produces_resource: String) -> void:
	SFX.play("ui_click", -2.0, 0.03)
	_shop_npc_name = npc_name
	_shop_role = role
	_shop_produces = produces_resource
	mode = Mode.SHOP_BUY
	_backdrop.visible = true
	_panel.visible = true
	_status_lbl.text = "Beli hasil produksi desa atau jual barangmu!"
	_refresh_view()


func close() -> void:
	mode = Mode.CLOSED
	_backdrop.visible = false
	_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_ev := event as InputEventKey
		if key_ev.keycode == KEY_I:
			if mode == Mode.INVENTORY:
				close()
				get_viewport().set_input_as_handled()
			elif mode == Mode.CLOSED and not TextBox.is_active:
				open_inventory()
				get_viewport().set_input_as_handled()
			return
		if key_ev.keycode == KEY_ESCAPE and is_open():
			close()
			get_viewport().set_input_as_handled()
			return


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.03, 0.05, 0.52)
	_backdrop.visible = false
	add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -138.0
	_panel.offset_right = 138.0
	_panel.offset_top = -90.0
	_panel.offset_bottom = 90.0
	_panel.visible = false

	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.07, 0.08, 0.12, 0.96)
	st.border_color = Color(0.42, 0.62, 0.9, 0.9)
	st.set_border_width_all(1)
	st.set_corner_radius_all(5)
	st.content_margin_left = 7
	st.content_margin_right = 7
	st.content_margin_top = 6
	st.content_margin_bottom = 6
	_panel.add_theme_stylebox_override("panel", st)
	add_child(_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	_panel.add_child(root)

	# Header Row: Title | Gold | [X]
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	root.add_child(header)

	_title_lbl = Label.new()
	_title_lbl.text = "TAS INVENTORI"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 8)
	_title_lbl.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	header.add_child(_title_lbl)

	_gold_lbl = Label.new()
	_gold_lbl.text = "120 G"
	_gold_lbl.add_theme_font_size_override("font_size", 8)
	_gold_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.28))
	header.add_child(_gold_lbl)

	var close_btn := _make_small_button("X", Color(0.9, 0.35, 0.35), Vector2(16, 14))
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	# Sub-header Row (Shop only): Relation price modifier + [BELI] / [JUAL] tabs
	_sub_row = HBoxContainer.new()
	_sub_row.add_theme_constant_override("separation", 4)
	root.add_child(_sub_row)

	_relation_lbl = Label.new()
	_relation_lbl.text = "Netral: Harga Normal"
	_relation_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_relation_lbl.add_theme_font_size_override("font_size", 6)
	_sub_row.add_child(_relation_lbl)

	_buy_tab_btn = _make_small_button("BELI", Color(0.35, 0.85, 0.55), Vector2(34, 13))
	_buy_tab_btn.pressed.connect(func() -> void:
		mode = Mode.SHOP_BUY
		_refresh_view()
	)
	_sub_row.add_child(_buy_tab_btn)

	_sell_tab_btn = _make_small_button("JUAL", Color(0.95, 0.72, 0.25), Vector2(34, 13))
	_sell_tab_btn.pressed.connect(func() -> void:
		mode = Mode.SHOP_SELL
		_refresh_view()
	)
	_sub_row.add_child(_sell_tab_btn)

	# Scrollable item list
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 3)
	scroll.add_child(_list_vbox)

	# Footer status line
	_status_lbl = Label.new()
	_status_lbl.text = ""
	_status_lbl.add_theme_font_size_override("font_size", 6)
	_status_lbl.add_theme_color_override("font_color", Color(0.75, 0.84, 0.96))
	root.add_child(_status_lbl)


func _make_small_button(text: String, accent: Color, min_sz: Vector2) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_sz
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 6)
	btn.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(accent.r * 0.22 + 0.08, accent.g * 0.22 + 0.08, accent.b * 0.22 + 0.1, 0.92)
	normal.border_color = accent
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 3
	normal.content_margin_right = 3
	normal.content_margin_top = 1
	normal.content_margin_bottom = 1

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(accent.r * 0.38 + 0.1, accent.g * 0.38 + 0.1, accent.b * 0.38 + 0.12, 1.0)

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.12, 0.13, 0.16, 0.7)
	disabled.border_color = Color(0.28, 0.3, 0.36, 0.7)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	return btn


func _on_economy_updated(_new_gold: int, _delta: int) -> void:
	if is_open():
		_refresh_view()


func _on_village_stock_changed(_res_id: String, _new_amount: int) -> void:
	if mode == Mode.SHOP_BUY:
		_refresh_view()


func _refresh_view() -> void:
	if not is_open():
		return
	_gold_lbl.text = "%d G" % PlayerInventory.gold

	for child in _list_vbox.get_children():
		child.queue_free()

	if mode == Mode.INVENTORY:
		_title_lbl.text = "TAS INVENTORI (ATK +%d)" % int(PlayerInventory.equipped_weapon_bonus)
		_sub_row.visible = false
		_populate_inventory_rows()
	else:
		_title_lbl.text = "TOKO · %s" % _shop_npc_name
		_sub_row.visible = true
		var score := NpcRelation.get_score(_shop_npc_name)
		_relation_lbl.text = PlayerInventory.get_price_modifier_label(_shop_npc_name)
		_relation_lbl.add_theme_color_override("font_color", NpcRelation.get_tier_color(score))
		_buy_tab_btn.modulate = Color.WHITE if mode == Mode.SHOP_BUY else Color(0.65, 0.68, 0.75)
		_sell_tab_btn.modulate = Color.WHITE if mode == Mode.SHOP_SELL else Color(0.65, 0.68, 0.75)
		if mode == Mode.SHOP_BUY:
			_populate_shop_buy_rows()
		else:
			_populate_shop_sell_rows()


func _populate_inventory_rows() -> void:
	var keys := PlayerInventory.items.keys()
	if keys.is_empty():
		_add_empty_notice("Tas masih kosong. Kalahkan monster atau belanja di NPC!")
		return

	for item_id in keys:
		var qty: int = PlayerInventory.get_item_count(str(item_id))
		var info := PlayerInventory.get_item_info(str(item_id))
		var cat: String = str(info.get("category", "material"))
		var btn_lbl := "Pakai" if cat != "material" else "Bahan"
		var can_use := cat != "material"
		_add_item_row(
			str(info.get("name", item_id)) + " x%d" % qty,
			str(info.get("desc", "")),
			info.get("color", Color.WHITE),
			"",
			Color.WHITE,
			btn_lbl,
			Color(0.35, 0.9, 0.55) if can_use else Color(0.5, 0.55, 0.65),
			can_use,
			func() -> void:
				var player := _find_active_player()
				var msg := PlayerInventory.use_item(str(item_id), player)
				_status_lbl.text = msg
				if is_instance_valid(player) and player.is_using_item:
					close()
				else:
					_refresh_view()
		)


func _populate_shop_buy_rows() -> void:
	var catalog := PlayerInventory.get_npc_shop_items(_shop_role, _shop_produces)
	var mult := PlayerInventory.get_buy_multiplier(_shop_npc_name)
	var price_col := Color(0.95, 0.95, 0.98)
	if mult < 1.0:
		price_col = Color(0.42, 0.96, 0.58)
	elif mult > 1.0:
		price_col = Color(0.98, 0.42, 0.35)

	for item_id in catalog:
		var info := PlayerInventory.get_item_info(item_id)
		var stock := VillageEconomy.get_stock(item_id)
		var price := PlayerInventory.get_buy_price(item_id, _shop_npc_name)
		var can_buy := stock > 0 and PlayerInventory.gold >= price
		var title := "%s  [Stok:%d]" % [str(info.get("name", item_id)), stock]
		var desc := str(info.get("desc", ""))
		_add_item_row(
			title,
			desc,
			info.get("color", Color.WHITE),
			"%d G" % price,
			price_col,
			"Beli" if stock > 0 else "Habis",
			Color(0.35, 0.88, 0.55),
			can_buy,
			func() -> void:
				_buy_item(item_id)
		)


func _populate_shop_sell_rows() -> void:
	var keys := PlayerInventory.items.keys()
	if keys.is_empty():
		_add_empty_notice("Tidak ada barang di tas untuk dijual.")
		return

	var mult := PlayerInventory.get_sell_multiplier(_shop_npc_name)
	var price_col := Color(1.0, 0.88, 0.35)
	if mult > 1.0:
		price_col = Color(0.42, 0.96, 0.58)
	elif mult < 1.0:
		price_col = Color(0.98, 0.45, 0.35)

	for item_id in keys:
		var qty := PlayerInventory.get_item_count(str(item_id))
		var info := PlayerInventory.get_item_info(str(item_id))
		var price := PlayerInventory.get_sell_price(str(item_id), _shop_npc_name)
		_add_item_row(
			"%s x%d" % [str(info.get("name", item_id)), qty],
			str(info.get("desc", "")),
			info.get("color", Color.WHITE),
			"+%d G" % price,
			price_col,
			"Jual",
			Color(0.95, 0.72, 0.25),
			true,
			func() -> void:
				_sell_item(str(item_id))
		)


func _buy_item(item_id: String) -> void:
	var stock := VillageEconomy.get_stock(item_id)
	if stock <= 0:
		_status_lbl.text = "Stok desa habis! Tunggu NPC memproduksi lagi."
		return
	var price := PlayerInventory.get_buy_price(item_id, _shop_npc_name)
	if not PlayerInventory.spend_gold(price):
		_status_lbl.text = "Koin tidak cukup! Butuh %d G." % price
		return
	VillageEconomy.try_consume(item_id, 1)
	PlayerInventory.add_item(item_id, 1)
	SFX.play("coin", -1.5, 0.05)
	NpcRelation.change_score(_shop_npc_name, 2)
	_status_lbl.text = "Membeli %s (-%d G, +2 Relasi)" % [PlayerInventory.get_item_name(item_id), price]
	_refresh_view()


func _sell_item(item_id: String) -> void:
	if PlayerInventory.get_item_count(item_id) <= 0:
		return
	var price := PlayerInventory.get_sell_price(item_id, _shop_npc_name)
	PlayerInventory.remove_item(item_id, 1)
	PlayerInventory.add_gold(price)
	if VillageEconomy.stock.has(item_id):
		VillageEconomy.add_resource(item_id, 1)
	_status_lbl.text = "Menjual %s (+%d G)" % [PlayerInventory.get_item_name(item_id), price]
	_refresh_view()


func _add_item_row(
	title: String,
	desc: String,
	icon_color: Color,
	price_text: String,
	price_color: Color,
	btn_text: String,
	btn_accent: Color,
	btn_enabled: bool,
	on_press: Callable
) -> void:
	var row_panel := PanelContainer.new()
	var rst := StyleBoxFlat.new()
	rst.bg_color = Color(0.11, 0.13, 0.19, 0.9)
	rst.border_color = Color(0.24, 0.28, 0.38, 0.8)
	rst.set_border_width_all(1)
	rst.set_corner_radius_all(3)
	rst.content_margin_left = 4
	rst.content_margin_right = 4
	rst.content_margin_top = 3
	rst.content_margin_bottom = 3
	row_panel.add_theme_stylebox_override("panel", rst)
	_list_vbox.add_child(row_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 5)
	row_panel.add_child(hbox)

	var icon_wrap := CenterContainer.new()
	icon_wrap.custom_minimum_size = Vector2(10, 14)
	hbox.add_child(icon_wrap)

	var icon := ColorRect.new()
	icon.custom_minimum_size = Vector2(8, 8)
	icon.color = icon_color
	icon_wrap.add_child(icon)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 1)
	hbox.add_child(text_col)

	var name_lbl := Label.new()
	name_lbl.text = title
	name_lbl.add_theme_font_size_override("font_size", 6)
	name_lbl.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	text_col.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = desc
	desc_lbl.add_theme_font_size_override("font_size", 5)
	desc_lbl.add_theme_color_override("font_color", Color(0.7, 0.76, 0.86))
	text_col.add_child(desc_lbl)

	if price_text != "":
		var price_lbl := Label.new()
		price_lbl.text = price_text
		price_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		price_lbl.add_theme_font_size_override("font_size", 6)
		price_lbl.add_theme_color_override("font_color", price_color)
		hbox.add_child(price_lbl)

	var action_btn := _make_small_button(btn_text, btn_accent, Vector2(30, 14))
	action_btn.disabled = not btn_enabled
	action_btn.pressed.connect(on_press)
	hbox.add_child(action_btn)


func _add_empty_notice(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 6)
	lbl.add_theme_color_override("font_color", Color(0.65, 0.7, 0.8))
	_list_vbox.add_child(lbl)


func _find_active_player() -> BaseCharacter:
	var root := get_tree().current_scene
	if not root:
		return null
	return _find_player_recursive(root)


func _find_player_recursive(node: Node) -> BaseCharacter:
	if node is BaseCharacter and node.visible and node.is_physics_processing() and node.is_alive():
		return node as BaseCharacter
	for child in node.get_children():
		var found := _find_player_recursive(child)
		if found:
			return found
	return null
