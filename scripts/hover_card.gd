extends PanelContainer
## Carte d'infos qui suit la souris, affichée au survol d'une tuile.

const UI := preload("res://scripts/ui_style.gd")
const NpcUI := preload("res://scripts/npc_ui.gd")

static var current = null

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	top_level = true
	visible = false
	custom_minimum_size = Vector2(360, 0)
	var style: StyleBox = NpcUI.card_style(UI.GOLD)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	add_theme_stylebox_override("panel", style)

func show_card(info: Dictionary) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var box := VBoxContainer.new()
	add_child(box)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)

	var title_color: Color = info.get("color", UI.GOLD)
	var title_label := UI.label(str(info.get("title", "")), 19, title_color)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.custom_minimum_size = Vector2(340, 0)
	box.add_child(title_label)

	if info.has("subtitle") and str(info["subtitle"]) != "":
		var sub := UI.label(str(info["subtitle"]), 13, UI.BONE_DIM)
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.custom_minimum_size = Vector2(340, 0)
		box.add_child(sub)

	var lines: Array = info.get("lines", [])
	for line in lines:
		if line is String:
			var l := UI.label(line, 14, UI.BONE)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(340, 0)
			box.add_child(l)
		elif line is Array and line.size() == 2:
			var l := UI.label(str(line[0]), 14, line[1])
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(340, 0)
			box.add_child(l)

	var sections: Array = info.get("sections", [])
	for sec in sections:
		if sec is Dictionary:
			var header: String = str(sec.get("header", "")).to_upper()
			var h := UI.label(header, 13, UI.BRONZE)
			h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			h.custom_minimum_size = Vector2(340, 0)
			box.add_child(h)
			var sec_lines: Array = sec.get("lines", [])
			for sec_line in sec_lines:
				if sec_line is String:
					var l := UI.label(sec_line, 14, UI.BONE)
					l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					l.custom_minimum_size = Vector2(340, 0)
					box.add_child(l)
				elif sec_line is Array and sec_line.size() == 2:
					var l := UI.label(str(sec_line[0]), 14, sec_line[1])
					l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					l.custom_minimum_size = Vector2(340, 0)
					box.add_child(l)

	if info.has("footer") and str(info["footer"]) != "":
		var foot := UI.label(str(info["footer"]), 13, UI.BONE_DIM)
		foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		foot.custom_minimum_size = Vector2(340, 0)
		foot.add_theme_font_override("font", UI.serif_font(400, 0, true))
		box.add_child(foot)

	visible = true
	reset_size()
	_update_position()

func hide_card() -> void:
	visible = false

func _process(_delta: float) -> void:
	if visible:
		_update_position()

func _update_position() -> void:
	var pos := get_global_mouse_position() + Vector2(20, 20)
	var viewport_size := get_viewport_rect().size
	var size_after := size
	if pos.x + size_after.x > viewport_size.x:
		pos.x = get_global_mouse_position().x - size_after.x - 20
	if pos.y + size_after.y > viewport_size.y:
		pos.y = get_global_mouse_position().y - size_after.y - 20
	pos.x = clampf(pos.x, 4.0, maxf(4.0, viewport_size.x - size_after.x - 4.0))
	pos.y = clampf(pos.y, 4.0, maxf(4.0, viewport_size.y - size_after.y - 4.0))
	position = pos

static func attach(target: Control, build: Callable) -> void:
	if current == null:
		return
	if target.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		target.mouse_filter = Control.MOUSE_FILTER_PASS
	target.mouse_entered.connect(func() -> void:
		current.show_card(build.call())
	)
	target.mouse_exited.connect(func() -> void:
		current.hide_card()
	)
	target.tree_exiting.connect(func() -> void:
		current.hide_card()
	)
