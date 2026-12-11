extends Control
## Menu Paramètres, partagé par l'écran titre et le menu pause : graphismes, plein
## écran (aussi F11 / Alt+Entrée), mode d'attaque, volumes, sensibilité de la souris, et page des touches.
## Tout s'applique tout de suite (y compris en pleine partie) et est sauvegardé.

const UI := preload("res://scripts/ui_style.gd")

signal closed

var _general: VBoxContainer
var _keys: VBoxContainer
var _graphics_btn: Button
var _fullscreen_btn: Button
var _attack_btn: Button
var _grid: GridContainer
var _keys_hint: Label
## Emplacement en attente d'une touche : [action, emplacement, bouton], ou [].
var _waiting: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_style(0.97))
	center.add_child(panel)
	var pages := VBoxContainer.new()
	panel.add_child(pages)
	_general = _build_general()
	pages.add_child(_general)
	_keys = _build_keys()
	pages.add_child(_keys)
	InputSetup.bindings_changed.connect(_refresh_keys)
	GameData.window_mode_changed.connect(_refresh_general)
	visible = false


func open() -> void:
	visible = true
	_show_page(_general)


func close() -> void:
	_cancel_wait()
	visible = false
	GameData.save_data()
	closed.emit()


func _show_page(page: Control) -> void:
	_cancel_wait()
	_general.visible = page == _general
	_keys.visible = page == _keys
	if page == _keys:
		_refresh_keys()
	var first := _first_button(page)
	if first:
		first.grab_focus()


# ---------- page générale ----------

func _build_general() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size = Vector2(420, 0)
	var title := UI.label("PARAMÈTRES", 32, UI.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	_graphics_btn = UI.button("", Vector2(0, 46))
	_graphics_btn.pressed.connect(_cycle_graphics)
	box.add_child(_graphics_btn)
	_fullscreen_btn = UI.button("", Vector2(0, 46))
	_fullscreen_btn.pressed.connect(GameData.toggle_fullscreen)
	box.add_child(_fullscreen_btn)
	_attack_btn = UI.button("", Vector2(0, 46))
	_attack_btn.pressed.connect(_toggle_attack)
	box.add_child(_attack_btn)
	_refresh_general()

	box.add_child(_slider("Musique", "music_volume", 0.7, 0.0, 100.0, func(_v: float) -> void: Sound.apply_volumes()))
	box.add_child(_slider("Effets", "sfx_volume", 0.8, 0.0, 100.0, func(_v: float) -> void: Sound.apply_volumes()))
	box.add_child(_slider("Sensibilité de la souris", "mouse_sens", 1.0, 20.0, 300.0, Callable()))

	var keys := UI.button("Touches", Vector2(0, 46))
	keys.pressed.connect(func(): _show_page(_keys))
	box.add_child(keys)
	var back := UI.button("Retour", Vector2(0, 46))
	back.pressed.connect(close)
	box.add_child(back)
	return box


func _refresh_general() -> void:
	_graphics_btn.text = "Graphismes : %s" % GameData.GRAPHICS_LEVELS[GameData.graphics_quality()]
	_fullscreen_btn.text = "Plein écran : %s  (F11)" % ("oui" if GameData.is_fullscreen() else "non")
	_attack_btn.text = "Attaque : %s" % ("automatique" if GameData.data.get("auto_attack", false) else "manuelle (clic)")


## Qualité graphique appliquée tout de suite à la scène en cours (titre ou partie).
func _cycle_graphics() -> void:
	var q := (GameData.graphics_quality() + 1) % GameData.GRAPHICS_LEVELS.size()
	GameData.set_graphics_quality(q)
	var scene := get_tree().current_scene
	if scene:
		var arena := scene.get_node_or_null("Arena")
		if arena and arena.has_method("apply_quality"):
			arena.apply_quality(q)
		var spawner := scene.get_node_or_null("EnemySpawner")
		if spawner and spawner.has_method("apply_quality"):
			spawner.apply_quality(q)
	_refresh_general()


func _toggle_attack() -> void:
	var auto: bool = not GameData.data.get("auto_attack", false)
	GameData.data["auto_attack"] = auto
	GameData.save_data()
	# En partie : l'arme du héros change de mode tout de suite.
	var player := get_tree().get_first_node_in_group("player")
	if player:
		var weapon := player.get_node_or_null("AutoWeapon")
		if weapon and "manual" in weapon:
			weapon.manual = not auto
	_refresh_general()


## Curseur en pour cent (de `lo` à `hi`), appliqué en direct et sauvegardé.
func _slider(text: String, key: String, fallback: float, lo: float, hi: float, on_change: Callable) -> Control:
	var panel := PanelContainer.new()
	var style := UI.box_style(Color(0.09, 0.08, 0.07, 0.95), Color(0.25, 0.2, 0.14))
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 6
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	panel.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var name_label := UI.label(text, 16, UI.BONE)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var value_label := UI.label("", 16, UI.GOLD)
	head.add_child(value_label)

	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = 1
	slider.value = roundi(float(GameData.data.get(key, fallback)) * 100.0)
	slider.custom_minimum_size = Vector2(0, 22)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.2, 0.17, 0.13)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = UI.BRONZE
	var fill_hot := track.duplicate() as StyleBoxFlat
	fill_hot.bg_color = UI.GOLD
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hot)
	slider.add_theme_icon_override("grabber", _knob(UI.BONE))
	slider.add_theme_icon_override("grabber_highlight", _knob(UI.GOLD))
	col.add_child(slider)

	var show_value := func(v: float) -> void:
		value_label.text = "coupé" if v <= 0.0 else "%d %%" % roundi(v)
		value_label.add_theme_color_override("font_color", UI.BONE_DIM if v <= 0.0 else UI.GOLD)
	show_value.call(slider.value)
	slider.value_changed.connect(func(v: float) -> void:
		GameData.data[key] = v / 100.0
		if on_change.is_valid():
			on_change.call(v)
		show_value.call(v))
	slider.drag_ended.connect(func(_changed: bool) -> void:
		GameData.save_data()
		Sound.play("click"))
	slider.focus_exited.connect(func() -> void: GameData.save_data())
	return panel


## Bouton rond des curseurs.
static func _knob(color: Color) -> ImageTexture:
	var s := 16
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var c := Vector2(s, s) * 0.5 - Vector2(0.5, 0.5)
	for y in s:
		for x in s:
			var d := Vector2(x, y).distance_to(c)
			if d <= s * 0.5 - 0.5:
				img.set_pixel(x, y, color if d < s * 0.5 - 2.5 else color.darkened(0.45))
	return ImageTexture.create_from_image(img)


# ---------- page des touches ----------

func _build_keys() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size = Vector2(620, 0)
	var title := UI.label("TOUCHES", 32, UI.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_keys_hint = UI.label("", 14, UI.BONE_DIM)
	_keys_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_keys_hint)

	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 4)
	box.add_child(_grid)
	for pair in InputSetup.REBINDABLE:
		var name_label := UI.label(pair[1], 17, UI.BONE)
		name_label.custom_minimum_size = Vector2(220, 0)
		_grid.add_child(name_label)
		for slot in InputSetup.SLOTS:
			var b := UI.button("", Vector2(180, 34))
			b.add_theme_font_size_override("font_size", 16)
			b.name = "%s_%d" % [pair[0], slot]
			b.pressed.connect(_start_wait.bind(pair[0], slot, b))
			_grid.add_child(b)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var reset := UI.button("Par défaut", Vector2(200, 46))
	reset.pressed.connect(func() -> void:
		_cancel_wait()
		InputSetup.reset_defaults())
	row.add_child(reset)
	var back := UI.button("Retour", Vector2(200, 46))
	back.pressed.connect(func(): _show_page(_general))
	row.add_child(back)
	return box


func _refresh_keys() -> void:
	if _grid == null:
		return
	for pair in InputSetup.REBINDABLE:
		var slots := InputSetup.get_slots(pair[0])
		for slot in InputSetup.SLOTS:
			var b: Button = _grid.get_node(NodePath("%s_%d" % [pair[0], slot]))
			var d: Dictionary = slots[slot]
			b.text = InputSetup.label_of(d) if not d.is_empty() else "—"
	_keys_hint.text = "Clique sur une case, puis appuie sur une touche ou un bouton de la souris."
	_keys_hint.add_theme_color_override("font_color", UI.BONE_DIM)


func _start_wait(action: String, slot: int, button: Button) -> void:
	_cancel_wait()
	_waiting = [action, slot, button]
	button.text = "…"
	_keys_hint.text = "Appuie sur la nouvelle touche  ·  Échap : annuler  ·  Suppr : vider la case"
	_keys_hint.add_theme_color_override("font_color", UI.GOLD)


func _cancel_wait() -> void:
	if not _waiting.is_empty():
		_waiting = []
		_refresh_keys()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not _waiting.is_empty():
		_capture(event)
		return
	if event.is_action_pressed("ui_cancel"):
		if _keys.visible:
			_show_page(_general)
		else:
			close()
		get_viewport().set_input_as_handled()


## Touche ou bouton choisi pour l'emplacement en attente.
func _capture(event: InputEvent) -> void:
	var desc := {}
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_cancel_wait()
		elif event.keycode == KEY_DELETE or event.keycode == KEY_BACKSPACE:
			var w := _waiting
			_waiting = []
			InputSetup.set_slot(w[0], w[1], {})
		else:
			desc = InputSetup.describe(event)
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
				MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		desc = InputSetup.describe(event)
	else:
		return
	get_viewport().set_input_as_handled()
	if not desc.is_empty():
		var w := _waiting
		_waiting = []
		InputSetup.set_slot(w[0], w[1], desc)
		Sound.play("click")


func _first_button(node: Node) -> Button:
	for child in node.get_children():
		if child is Button and not child.disabled:
			return child
		var found := _first_button(child)
		if found:
			return found
	return null
