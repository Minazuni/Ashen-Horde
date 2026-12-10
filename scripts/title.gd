extends Node3D
## Écran titre : menu principal, choix de la classe et liste des défis.
## Le décor de l'arène tourne lentement en fond.

const UI := preload("res://scripts/ui_style.gd")
const GAME_SCENE := "res://scenes/main.tscn"

var _orbit := 0.6
var _main_view: Control
var _class_view: Control
var _challenge_view: Control
var _codex_view: Control
var _mp_view: Control
var _inspect_box: VBoxContainer
var _inspected := ""
var _footer_box: VBoxContainer
var _class_group := ButtonGroup.new()
## Classe fixée par un clic ("" = aucune : le survol change la fiche).
var _locked_class := ""
var _pins := {}
var _class_hint: Label

@onready var _camera: Camera3D = $Camera3D
@onready var _knight: Node3D = $Knight
@onready var _ui: CanvasLayer = $UI


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	Sound.music("menu")
	_main_view = _build_main_view()
	_class_view = _build_class_view()
	_challenge_view = _build_challenge_view()
	_codex_view = _build_codex_view()
	_mp_view = _build_mp_view()
	_show(_mp_view if Net.active or Net.last_error != "" else _main_view)
	_update_knight_look(GameData.selected_class)
	if "--smoke-test" in OS.get_cmdline_user_args():
		_run_smoke_test()
	if "--mp-host" in OS.get_cmdline_user_args():
		_mp_test_lobby(true)
	elif "--mp-join" in OS.get_cmdline_user_args():
		_mp_test_lobby(false)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mp-bench="):
			_mp_bench_lobby(int(a.substr(11)))
		elif a == "--mp-bench-join":
			_mp_bench_lobby(0)


func _process(delta: float) -> void:
	_orbit += delta * 0.06
	var pos := Vector3(sin(_orbit) * 9.0, 3.2, cos(_orbit) * 9.0)
	_camera.look_at_from_position(pos, Vector3(0, 1.4, 0))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _main_view.visible:
		_show(_mp_view if Net.active and _class_view.visible else _main_view)


func _show(view: Control) -> void:
	for v in [_main_view, _class_view, _challenge_view, _codex_view, _mp_view]:
		v.visible = v == view
	if view == _class_view:
		# Ouvre sur la dernière classe jouée (et met son bouton en focus).
		_inspected = ""
		_locked_class = ""
		_inspect(GameData.selected_class)
		_update_class_lock()
		return
	if view == _mp_view:
		_refresh_mp()
	var first := _first_button(view)
	if first:
		first.grab_focus()


func _first_button(node: Node) -> Button:
	for child in node.get_children():
		if child is Button and not child.disabled:
			return child
		var found := _first_button(child)
		if found:
			return found
	return null


## Réglage du volume au pour cent près : un curseur de 0 à 100 %, appliqué en direct
## et gardé dans la sauvegarde quand on le relâche.
func _volume_slider(label: String, key: String) -> Control:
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
	var name_label := UI.label(label, 16, UI.BONE)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var value_label := UI.label("", 16, UI.GOLD)
	head.add_child(value_label)

	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = roundi(float(GameData.data.get(key, 0.7)) * 100.0)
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
		Sound.apply_volumes()
		show_value.call(v))
	slider.drag_ended.connect(func(_changed: bool) -> void:
		GameData.save_data()
		Sound.play("click"))
	# Clavier / molette : pas de drag_ended, on sauvegarde en quittant le curseur.
	slider.focus_exited.connect(func() -> void: GameData.save_data())
	return panel


## Bouton rond du curseur de volume.
func _knob(color: Color) -> ImageTexture:
	var s := 16
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var c := Vector2(s, s) * 0.5 - Vector2(0.5, 0.5)
	for y in s:
		for x in s:
			var d := Vector2(x, y).distance_to(c)
			if d <= s * 0.5 - 0.5:
				img.set_pixel(x, y, color if d < s * 0.5 - 2.5 else color.darkened(0.45))
	return ImageTexture.create_from_image(img)


func _cycle_graphics() -> void:
	GameData.set_graphics_quality((GameData.graphics_quality() + 1) % GameData.GRAPHICS_LEVELS.size())
	get_tree().reload_current_scene()


func _start_game(class_id: String) -> void:
	GameData.selected_class = class_id
	GameData.reset_run_maps()
	get_tree().change_scene_to_file(GAME_SCENE)


func _update_knight_look(class_id: String) -> void:
	var c := GameData.get_class_data(class_id)
	_knight.apply_class(c)
	_knight.get_node("Visual/Model").process_mode = Node.PROCESS_MODE_ALWAYS


func _full_rect() -> Control:
	var root := Control.new()
	_ui.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return root


# ---------- menu principal ----------

func _build_main_view() -> Control:
	var root := _full_rect()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	root.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	box.offset_left = 90
	box.offset_top = -290
	box.offset_bottom = 250

	box.add_child(UI.label("ASHEN HORDE", 84, UI.GOLD))
	box.add_child(UI.label("Survis à la nuit sans fin", 22, UI.BONE_DIM))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	box.add_child(spacer)
	# Boutons à largeur fixe : ils ne s'étirent pas sous le titre (le héros reste visible).
	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 10)
	menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	menu.custom_minimum_size = Vector2(330, 0)
	box.add_child(menu)

	var play := UI.button("Commencer")
	play.pressed.connect(func(): _show(_class_view))
	menu.add_child(play)
	var multi := UI.button("Multijoueur")
	multi.pressed.connect(func(): _show(_mp_view))
	menu.add_child(multi)
	var challenges := UI.button("Défis")
	challenges.pressed.connect(func(): _show(_challenge_view))
	menu.add_child(challenges)
	var codex := UI.button("Bénédictions")
	codex.pressed.connect(func(): _show(_codex_view))
	menu.add_child(codex)
	var graphics := UI.button("Graphismes : %s" % GameData.GRAPHICS_LEVELS[GameData.graphics_quality()])
	graphics.pressed.connect(_cycle_graphics)
	menu.add_child(graphics)
	var attack := UI.button("")
	var attack_text := func() -> void:
		attack.text = "Attaque : %s" % ("automatique" if GameData.data.get("auto_attack", false) else "manuelle (clic)")
	attack_text.call()
	attack.pressed.connect(func() -> void:
		GameData.data["auto_attack"] = not GameData.data.get("auto_attack", false)
		GameData.save_data()
		attack_text.call())
	menu.add_child(attack)
	var sound_row := HBoxContainer.new()
	sound_row.add_theme_constant_override("separation", 8)
	menu.add_child(sound_row)
	for pair in [["Musique", "music_volume"], ["Effets", "sfx_volume"]]:
		var vol := _volume_slider(pair[0], pair[1])
		vol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sound_row.add_child(vol)
	var quit := UI.button("Quitter")
	quit.pressed.connect(func(): get_tree().quit())
	menu.add_child(quit)

	var d := GameData.data
	var stats := UI.label("Parties : %d     Meilleur temps : %s     Niveau max : %d     Zone max : %d     Abattus : %d" % [
		d.runs, GameData.format_time(d.best_time), d.best_level, int(d.best_zone), d.total_kills], 15, UI.BONE_DIM)
	root.add_child(stats)
	stats.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	stats.offset_left = 90
	stats.offset_top = -50
	stats.offset_bottom = -24
	stats.offset_right = 900
	return root


# ---------- choix de la classe ----------

## Écran en trois parties : la liste des classes à gauche, le personnage en 3D au
## centre, et la fiche détaillée de la classe inspectée à droite (stats, arme,
## compétences, condition de déblocage).
func _build_class_view() -> Control:
	var root := _full_rect()

	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", UI.panel_style(0.88))
	root.add_child(left)
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = 36
	left.offset_right = 356
	left.offset_top = 36
	left.offset_bottom = -36
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	left.add_child(list)
	list.add_child(UI.label("CLASSES", 28, UI.GOLD))
	_class_hint = UI.label("", 13, UI.BONE_DIM)
	_class_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(_class_hint)
	_class_group.allow_unpress = true
	for c in GameData.CLASSES:
		list.add_child(_class_entry(c))
	_update_class_lock()
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_child(filler)
	var back := UI.button("Retour", Vector2(0, 44))
	back.pressed.connect(func(): _show(_mp_view if Net.active else _main_view))
	list.add_child(back)

	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", UI.panel_style(0.9))
	root.add_child(right)
	right.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	right.offset_left = -500
	right.offset_right = -36
	right.offset_top = 36
	right.offset_bottom = -36
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	right.add_child(column)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	# Marge à droite : la barre de défilement ne recouvre pas les valeurs.
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 16)
	scroll.add_child(margin)
	_inspect_box = VBoxContainer.new()
	_inspect_box.add_theme_constant_override("separation", 10)
	margin.add_child(_inspect_box)
	# Bas de la fiche, toujours visible : bouton Jouer ou défi à relever.
	_footer_box = VBoxContainer.new()
	_footer_box.add_theme_constant_override("separation", 6)
	column.add_child(_footer_box)
	_inspect(GameData.selected_class)
	return root


## Ligne de la liste : couleurs de la classe, nom, arme, cadenas si verrouillée.
func _class_entry(c: Dictionary) -> Button:
	var unlocked := GameData.is_unlocked(c.id)
	var b := UI.button("", Vector2(0, 54))
	b.toggle_mode = true
	b.button_group = _class_group
	b.set_meta("class_id", c.id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -10
	var stripe := VBoxContainer.new()
	stripe.add_theme_constant_override("separation", 2)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for col in [c.armor, c.cape, c.ember]:
		var r := ColorRect.new()
		r.color = col if unlocked else col.darkened(0.7)
		r.custom_minimum_size = Vector2(6, 0)
		r.size_flags_vertical = Control.SIZE_EXPAND_FILL
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stripe.add_child(r)
	stripe.custom_minimum_size = Vector2(6, 0)
	row.add_child(stripe)
	var texts := VBoxContainer.new()
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", 0)
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(texts)
	var name_label := UI.label(c.name, 17, UI.GOLD if unlocked else UI.LOCKED)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(name_label)
	var sub := UI.label(WEAPON_INFO.get(c.get("weapon", "orb"), {}).get("name", "") if unlocked else "Verrouillée",
			13, UI.BONE_DIM if unlocked else UI.BLOOD)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(sub)
	# Marque « fixée » : visible quand la classe est verrouillée par un clic.
	var pin := UI.label("◆ FIXÉE", 12, UI.GOLD)
	pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pin.visible = false
	row.add_child(pin)
	_pins[c.id] = pin
	b.pressed.connect(_toggle_class_lock.bind(c.id))
	b.mouse_entered.connect(_hover_class.bind(c.id))
	b.focus_entered.connect(_hover_class.bind(c.id))
	if c.id == GameData.selected_class:
		b.button_pressed = true
	return b


## Survol ou focus : inspecte la classe, sauf si une autre est fixée.
func _hover_class(class_id: String) -> void:
	if _locked_class == "":
		_inspect(class_id)


## Clic : fixe la classe (le survol des autres ne change plus la fiche) ;
## un second clic sur la classe fixée la libère.
func _toggle_class_lock(class_id: String) -> void:
	_locked_class = "" if _locked_class == class_id else class_id
	_inspect(class_id)
	Sound.play("click", 0.0, 1.3 if _locked_class != "" else 0.8)
	_update_class_lock()


func _update_class_lock() -> void:
	for id in _pins:
		_pins[id].visible = id == _locked_class
	for b in _class_group.get_buttons():
		b.set_pressed_no_signal(b.get_meta("class_id") == _inspected)
	if _class_hint:
		if _locked_class == "":
			_class_hint.text = "Survole une classe pour l'inspecter, clique pour la fixer"
			_class_hint.add_theme_color_override("font_color", UI.BONE_DIM)
		else:
			_class_hint.text = "%s fixée : clique à nouveau dessus pour la libérer" % GameData.get_class_data(_locked_class).name
			_class_hint.add_theme_color_override("font_color", UI.GOLD)


## Arme de chaque style : nom affiché et explication.
const WEAPON_INFO := {
	"sword": {"name": "Épée", "desc": "Fauche en arc de 150° tous les ennemis à portée. Aucune magie."},
	"crossbow": {"name": "Arbalète", "desc": "Carreaux très rapides tirés sur l'ennemi le plus proche."},
	"orb": {"name": "Braises (magie)", "desc": "Son bâton lance des braises sur les ennemis proches."},
	"axe": {"name": "Haches de lancer", "desc": "Haches qui tournoient et transpercent les rangs."},
	"knives": {"name": "Couteaux de lancer", "desc": "Lames rapides qui traversent plusieurs ennemis."},
	"greatsword": {"name": "Espadon", "desc": "Épée à deux mains : balaie un arc de 230° et repousse fort. Lent mais dévastateur."},
	"soul": {"name": "Âmes (magie)", "desc": "Des âmes lentes jaillissent de son bâton et poursuivent les ennemis."},
}


## Remplit la fiche de droite avec la classe `class_id` et habille le personnage 3D.
func _inspect(class_id: String) -> void:
	if _inspected == class_id and _inspect_box.get_child_count() > 0:
		return
	_inspected = class_id
	var c := GameData.get_class_data(class_id)
	var unlocked := GameData.is_unlocked(class_id)
	_update_knight_look(class_id)
	for child in _inspect_box.get_children() + _footer_box.get_children():
		child.queue_free()
	# Une seule classe en surbrillance : la case inspectée prend aussi le focus.
	for b in _class_group.get_buttons():
		b.set_pressed_no_signal(b.get_meta("class_id") == class_id)
		if b.get_meta("class_id") == class_id:
			if b.is_inside_tree() and not b.has_focus():
				b.grab_focus()

	_inspect_box.add_child(UI.label(c.name.to_upper(), 26, UI.GOLD if unlocked else UI.LOCKED))
	_inspect_box.add_child(_wrapped(c.desc, 15, UI.BONE))

	# Compétences : deux variantes par emplacement, au choix (gardé pour la partie).
	_inspect_box.add_child(_section("Compétences"))
	_inspect_box.add_child(_wrapped("Choisis une variante pour chaque touche : clique sur une carte.", 13, UI.BONE_DIM))
	var keys := ["E", "R"]
	var slots: Array = preload("res://scripts/skills.gd").DEFS.get(class_id, [])
	var choice := GameData.skill_choice(class_id)
	for i in slots.size():
		var variants: Array = slots[i]
		var cards := []
		for v in variants.size():
			var s: Dictionary = variants[v]
			var card := _choice_card("[%s]  %s" % [keys[i], s.name], "recharge %d s" % s.cooldown, s.desc, not unlocked)
			cards.append(card)
			_inspect_box.add_child(card)
		for v in cards.size():
			var slot := i
			var variant := v
			_pick_on_click(cards[v], func() -> void:
				GameData.set_skill_choice(class_id, slot, variant)
				for k in cards.size():
					_style_choice(cards[k], k == variant, not unlocked))
			_style_choice(cards[v], v == choice[i], not unlocked)

	# Statistiques, comparées à la meilleure classe dans chaque domaine.
	_inspect_box.add_child(_section("Caractéristiques"))
	var dps := func(k: Dictionary) -> float: return k.damage * k.projectile_count / k.fire_interval
	var best := {"hp": 0.0, "speed": 0.0, "dps": 0.0, "range": 0.0}
	for k in GameData.CLASSES:
		best.hp = maxf(best.hp, k.max_health)
		best.speed = maxf(best.speed, k.move_speed)
		best.dps = maxf(best.dps, dps.call(k))
		best.range = maxf(best.range, k.attack_range)
	_stat_row("Vie", c.max_health, best.hp, "%d PV" % c.max_health, UI.BLOOD.lightened(0.2))
	_stat_row("Vitesse", c.move_speed, best.speed, "%.1f m/s" % c.move_speed, UI.SOUL)
	_stat_row("Puissance", dps.call(c), best.dps, "%.1f dégâts/s" % dps.call(c), UI.GOLD)
	var reach := "corps à corps (%.1f m)" % c.attack_range if c.get("weapon", "") in ["sword", "greatsword"] else "%d m" % c.attack_range
	_stat_row("Portée", c.attack_range, best.range, reach, UI.BONE_DIM)
	if c.regen > 0.0:
		_inspect_box.add_child(_wrapped("Régénère %.1f PV par seconde." % c.regen, 13, UI.BONE_DIM))

	# Arme.
	var w: Dictionary = WEAPON_INFO.get(c.get("weapon", "orb"), {})
	_inspect_box.add_child(_section("Arme : %s" % w.get("name", "")))
	_inspect_box.add_child(_wrapped(w.get("desc", ""), 14, UI.BONE))
	var detail := "Un coup toutes les %.2f s  ·  %s dégâts  ·  arc de %d°" % [c.fire_interval, str(c.damage), 230 if c.weapon == "greatsword" else 150]
	if not c.get("weapon", "") in ["sword", "greatsword"]:
		detail = "Un tir toutes les %.2f s  ·  %s dégâts  ·  %d projectile(s)  ·  traverse %d ennemi(s)" % [
			c.fire_interval, str(c.damage), c.projectile_count, c.pierce]
	_inspect_box.add_child(_wrapped(detail, 13, UI.BONE_DIM))


	# Équipement rechargeable (commun à toutes les classes).
	_inspect_box.add_child(_section("Équipement  [F]"))
	_inspect_box.add_child(_wrapped("Un objet à recharge, utilisable avec F. Les défis en débloquent d'autres.", 13, UI.BONE_DIM))
	var items := []
	var chosen_item := GameData.selected_equipment()
	for it in GameData.Equipment.ITEMS:
		var item_ok := GameData.is_item_unlocked(it.id)
		var desc: String = it.desc
		if not item_ok:
			var ch := GameData.get_challenge(it.challenge)
			desc = "Verrouillé — défi « %s » : %s" % [ch.name, ch.desc]
		var card := _choice_card(it.name, "recharge %d s" % it.cooldown, desc, not item_ok)
		items.append(card)
		_inspect_box.add_child(card)
	for k in items.size():
		var it: Dictionary = GameData.Equipment.ITEMS[k]
		var item_ok := GameData.is_item_unlocked(it.id)
		_style_choice(items[k], it.id == chosen_item, not item_ok)
		if item_ok:
			var index := k
			_pick_on_click(items[k], func() -> void:
				GameData.set_equipment(it.id)
				for j in items.size():
					var other: Dictionary = GameData.Equipment.ITEMS[j]
					_style_choice(items[j], j == index, not GameData.is_item_unlocked(other.id)))

	# Bas de la fiche : jouer, ou défi à relever.
	if unlocked:
		var choose := UI.button(("Choisir : %s" if Net.active else "Jouer : %s") % c.name, Vector2(0, 50))
		if Net.active:
			# Salon multijoueur : on choisit sa classe puis on revient au salon.
			choose.pressed.connect(func() -> void:
				Net.set_class(class_id)
				_update_knight_look(class_id)
				_show(_mp_view))
		else:
			choose.pressed.connect(_start_game.bind(class_id))
		_footer_box.add_child(choose)
	else:
		var ch := GameData.get_challenge(c.challenge)
		_footer_box.add_child(UI.label("VERROUILLÉE", 15, UI.BLOOD))
		_footer_box.add_child(_wrapped("Défi « %s » : %s" % [ch.name, ch.desc], 14, UI.BONE))
		var value := GameData.challenge_progress(ch)
		var progress := HBoxContainer.new()
		progress.add_theme_constant_override("separation", 10)
		var bar := UI.progress_bar(value, ch.target, UI.BRONZE)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		progress.add_child(bar)
		progress.add_child(UI.label(GameData.format_progress(ch, value), 13, UI.BONE_DIM))
		_footer_box.add_child(progress)


func _wrapped(text: String, size: int, color: Color) -> Label:
	var l := UI.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 0)
	return l


## Titre de section avec un filet doré.
func _section(text: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 4)
	box.add_child(spacer)
	box.add_child(UI.label(text.to_upper(), 15, UI.GOLD))
	var line := ColorRect.new()
	line.color = Color(UI.BRONZE, 0.7)
	line.custom_minimum_size = Vector2(0, 1)
	box.add_child(line)
	return box


## Ligne de statistique : nom, jauge comparée au meilleur, valeur.
func _stat_row(label: String, value: float, best: float, text: String, color: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var name_label := UI.label(label, 14, UI.BONE)
	name_label.custom_minimum_size = Vector2(90, 0)
	row.add_child(name_label)
	var bar := UI.progress_bar(value, best, color)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size = Vector2(0, 10)
	row.add_child(bar)
	var value_label := UI.label(text, 13, UI.BONE_DIM)
	value_label.custom_minimum_size = Vector2(150, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	_inspect_box.add_child(row)


# ---------- défis ----------

func _build_challenge_view() -> Control:
	var root := _full_rect()
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_style(0.9))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	var title := UI.label("DÉFIS", 32, UI.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := UI.label("Toutes les classes sont jouables ; certains défis débloquent un équipement.", 15, UI.BONE_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(660, 500)
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	for ch in GameData.CHALLENGES:
		var done := GameData.is_completed(ch.id)
		var value := GameData.challenge_progress(ch)
		var row := PanelContainer.new()
		row.custom_minimum_size = Vector2(620, 0)
		row.add_theme_stylebox_override("panel", UI.box_style(Color(0.07, 0.065, 0.06, 0.95),
				UI.GOLD if done else Color(0.25, 0.2, 0.14)))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		row.add_child(col)
		var head := HBoxContainer.new()
		col.add_child(head)
		var name_label := UI.label(ch.name, 20, UI.GOLD if done else UI.BONE)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name_label)
		head.add_child(UI.label("ACCOMPLI" if done else GameData.format_progress(ch, value), 15,
				UI.GOLD if done else UI.BONE_DIM))
		col.add_child(UI.label(ch.desc, 15, UI.BONE_DIM))
		col.add_child(UI.progress_bar(value, ch.target, UI.GOLD if done else UI.BRONZE))
		var reward := GameData.reward_text(ch)
		if reward != "":
			col.add_child(UI.label("Récompense — %s" % reward, 13, UI.SOUL if done else UI.BONE_DIM))
		list.add_child(row)

	var back := UI.button("Retour", Vector2(200, 44))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): _show(_main_view))
	box.add_child(back)
	return root


# ---------- test automatique ----------

func _run_smoke_test() -> void:
	await get_tree().create_timer(1.5).timeout
	_save_screenshot("smoke_title.png")
	_show(_class_view)
	await get_tree().create_timer(0.5).timeout
	_save_screenshot("smoke_classes.png")
	_inspect("pyro")
	await get_tree().create_timer(0.3).timeout
	_save_screenshot("smoke_classes_pyro.png")
	_inspect("wraith")
	await get_tree().create_timer(0.3).timeout
	_save_screenshot("smoke_classes_locked.png")
	# Fixer une classe : le survol d'une autre ne change plus la fiche.
	_toggle_class_lock("pyro")
	_hover_class("ranger")
	var held := _inspected
	await get_tree().create_timer(0.3).timeout
	_save_screenshot("smoke_classes_pinned.png")
	_toggle_class_lock("pyro")
	_hover_class("ranger")
	print("SMOKE class_lock held=%s after_unlock=%s" % [held, _inspected])
	_show(_challenge_view)
	await get_tree().create_timer(0.5).timeout
	_save_screenshot("smoke_challenges.png")
	_show(_mp_view)
	await get_tree().create_timer(0.3).timeout
	_save_screenshot("smoke_multi.png")
	_start_game("knight")


func _save_screenshot(file_name: String) -> void:
	var path := ProjectSettings.globalize_path("user://" + file_name)
	get_viewport().get_texture().get_image().save_png(path)
	print("SMOKE screenshot=", path)


# ---------- grimoire des bénédictions ----------

func _build_codex_view() -> Control:
	var codex := preload("res://scripts/upgrade_codex.gd").new()
	_ui.add_child(codex)
	codex.setup({}, "", false)
	codex.closed.connect(func(): _show(_main_view))
	return codex


## Carte de choix (variante de compétence, équipement) : titre, info à droite, texte.
func _choice_card(title: String, info: String, desc: String, locked: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)
	var name_label := UI.label(title, 16, UI.LOCKED if locked else UI.GOLD)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(name_label)
	var mark := UI.label("", 13, UI.SOUL)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(mark)
	var info_label := UI.label("   " + info, 13, UI.BONE_DIM)
	info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(info_label)
	var text := _wrapped(desc, 14, UI.LOCKED if locked else UI.BONE)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(text)
	card.set_meta("mark", mark)
	return card


## Met en avant la carte choisie (bord doré, « choisie »), estompe les autres.
func _style_choice(card: PanelContainer, chosen: bool, locked: bool) -> void:
	var border: Color = UI.GOLD if chosen else (Color(0.2, 0.19, 0.18) if locked else Color(0.35, 0.28, 0.2))
	var style := UI.box_style(Color(0.1, 0.085, 0.06, 0.97) if chosen else Color(0.06, 0.055, 0.05, 0.92), border)
	style.set_border_width_all(2 if chosen else 1)
	card.add_theme_stylebox_override("panel", style)
	card.modulate = Color.WHITE if chosen else Color(1, 1, 1, 0.72)
	(card.get_meta("mark") as Label).text = "✓ choisie" if chosen else ""


func _pick_on_click(card: Control, callback: Callable) -> void:
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			callback.call())


# ---------- multijoueur ----------

var _mp_connect_box: VBoxContainer
var _mp_lobby_box: VBoxContainer
var _mp_players: VBoxContainer
var _mp_info: Label
var _mp_status: Label
var _mp_start: Button
var _mp_address: LineEdit
var _mp_port: LineEdit


## Écran multijoueur : pseudo, héberger ou rejoindre, puis salon (joueurs, classes,
## adresse à partager, lancement par l'hôte).
func _build_mp_view() -> Control:
	var root := _full_rect()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_style(0.9))
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 36
	panel.offset_right = 616
	panel.offset_top = 36
	panel.offset_bottom = -36
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)

	box.add_child(UI.label("MULTIJOUEUR", 28, UI.GOLD))
	box.add_child(_wrapped("Coopération de 2 à %d joueurs. Un joueur héberge la partie, ses amis la rejoignent avec son adresse. Chacun garde sa classe, ses âmes et ses bénédictions ; un allié à terre se relève si on reste près de lui." % Net.MAX_PLAYERS, 14, UI.BONE_DIM))

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	box.add_child(name_row)
	var name_label := UI.label("Pseudo", 16, UI.BONE)
	name_label.custom_minimum_size = Vector2(90, 0)
	name_row.add_child(name_label)
	var name_edit := _line_edit(str(GameData.data.get("player_name", "")), "Ton nom en jeu")
	name_edit.max_length = 16
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(t: String) -> void:
		GameData.data["player_name"] = t.strip_edges()
		GameData.save_data())
	name_edit.text_submitted.connect(func(_t: String) -> void:
		if Net.active:
			Net.set_class(GameData.selected_class))
	name_row.add_child(name_edit)

	# Connexion : héberger ou rejoindre.
	_mp_connect_box = VBoxContainer.new()
	_mp_connect_box.add_theme_constant_override("separation", 8)
	box.add_child(_mp_connect_box)
	_mp_connect_box.add_child(_section("Héberger"))
	_mp_connect_box.add_child(_wrapped("Tes amis te rejoindront avec ton adresse. Le port est ouvert automatiquement si ta box le permet (UPnP).", 13, UI.BONE_DIM))
	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 8)
	_mp_connect_box.add_child(host_row)
	_mp_port = _line_edit(str(GameData.data.get("mp_port", Net.DEFAULT_PORT)), "Port")
	_mp_port.custom_minimum_size = Vector2(110, 44)
	host_row.add_child(_mp_port)
	var host_btn := UI.button("Héberger une partie", Vector2(0, 44))
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.pressed.connect(_mp_host)
	host_row.add_child(host_btn)

	_mp_connect_box.add_child(_section("Rejoindre"))
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	_mp_connect_box.add_child(join_row)
	_mp_address = _line_edit(str(GameData.data.get("mp_address", "")), "Adresse de l'hôte (ex. 26.12.34.56)")
	_mp_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_address.text_submitted.connect(func(_t: String) -> void: _mp_join())
	join_row.add_child(_mp_address)
	var join_btn := UI.button("Rejoindre", Vector2(150, 44))
	join_btn.pressed.connect(_mp_join)
	join_row.add_child(join_btn)

	# Salon.
	_mp_lobby_box = VBoxContainer.new()
	_mp_lobby_box.add_theme_constant_override("separation", 8)
	box.add_child(_mp_lobby_box)
	_mp_lobby_box.add_child(_section("Salon"))
	_mp_players = VBoxContainer.new()
	_mp_players.add_theme_constant_override("separation", 4)
	_mp_lobby_box.add_child(_mp_players)
	_mp_info = _wrapped("", 13, UI.BONE_DIM)
	_mp_lobby_box.add_child(_mp_info)
	var copy := UI.button("Copier mon adresse", Vector2(0, 40))
	copy.name = "Copy"
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_mp_share_address())
		if Net.public_ip == "":
			_mp_set_status("Adresse locale copiée : %s — elle ne marche que sur le même réseau ou via un VPN (Radmin)." % _mp_share_address(), UI.BLOOD)
		else:
			_mp_set_status("Adresse copiée : %s" % _mp_share_address(), UI.GOLD))
	_mp_lobby_box.add_child(copy)
	var class_btn := UI.button("Changer de classe", Vector2(0, 44))
	class_btn.pressed.connect(func(): _show(_class_view))
	_mp_lobby_box.add_child(class_btn)
	_mp_start = UI.button("Lancer la partie", Vector2(0, 50))
	_mp_start.pressed.connect(func() -> void: Net.start_game())
	_mp_lobby_box.add_child(_mp_start)
	var leave := UI.button("Quitter le salon", Vector2(0, 44))
	leave.pressed.connect(func() -> void:
		Net.leave()
		_mp_set_status("Salon quitté.", UI.BONE_DIM))
	_mp_lobby_box.add_child(leave)

	_mp_status = _wrapped("", 14, UI.BONE_DIM)
	box.add_child(_mp_status)
	var back := UI.button("Retour", Vector2(0, 44))
	back.pressed.connect(func(): _show(_main_view))
	box.add_child(back)

	Net.lobby_changed.connect(_refresh_mp)
	Net.status_changed.connect(func(t: String) -> void: _mp_set_status(t, UI.BONE_DIM))
	Net.disconnected.connect(func(reason: String) -> void: _mp_set_status(reason, UI.BLOOD))
	if Net.last_error != "":
		_mp_set_status(Net.last_error, UI.BLOOD)
		Net.last_error = ""
	_refresh_mp()
	return root


func _line_edit(text: String, placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(0, 44)
	e.add_theme_font_size_override("font_size", 16)
	e.add_theme_color_override("font_color", UI.BONE)
	e.add_theme_color_override("font_placeholder_color", Color(UI.BONE_DIM, 0.6))
	e.add_theme_color_override("caret_color", UI.GOLD)
	var normal := UI.box_style(Color(0.07, 0.06, 0.05, 0.95), Color(0.3, 0.24, 0.16))
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	var focus := UI.box_style(Color(0.07, 0.06, 0.05, 0.95), UI.GOLD)
	focus.content_margin_left = 12
	focus.content_margin_right = 12
	e.add_theme_stylebox_override("normal", normal)
	e.add_theme_stylebox_override("focus", focus)
	return e


func _mp_port_value() -> int:
	var p := _mp_port.text.strip_edges().to_int()
	return p if p > 1024 and p < 65536 else Net.DEFAULT_PORT


func _mp_host() -> void:
	var p := _mp_port_value()
	GameData.data["mp_port"] = p
	GameData.save_data()
	var err := Net.host(p)
	if err != OK:
		_mp_set_status("Impossible d'héberger sur le port %d (déjà utilisé ?)." % p, UI.BLOOD)
	else:
		_mp_set_status("Salon ouvert. Partage ton adresse à tes amis, puis lance la partie.", UI.GOLD)


func _mp_join() -> void:
	var address := _mp_address.text.strip_edges()
	if address == "":
		_mp_set_status("Entre l'adresse de l'hôte.", UI.BLOOD)
		return
	var p := _mp_port_value()
	# « adresse:port » accepté aussi.
	if address.count(":") == 1:
		p = address.get_slice(":", 1).to_int()
		address = address.get_slice(":", 0)
	GameData.data["mp_address"] = _mp_address.text.strip_edges()
	GameData.save_data()
	if Net.join(address, p) != OK:
		_mp_set_status("Adresse invalide.", UI.BLOOD)


## Adresse à donner aux amis : publique si l'UPnP l'a trouvée, sinon la première locale.
func _mp_share_address() -> String:
	var ip := Net.public_ip
	if ip == "":
		var locals := Net.local_addresses()
		ip = locals[0] if not locals.is_empty() else "127.0.0.1"
	return ip if Net.port == Net.DEFAULT_PORT else "%s:%d" % [ip, Net.port]


func _mp_set_status(text: String, color: Color) -> void:
	_mp_status.text = text
	_mp_status.add_theme_color_override("font_color", color)


func _refresh_mp() -> void:
	if _mp_connect_box == null:
		return
	_mp_connect_box.visible = not Net.active
	_mp_lobby_box.visible = Net.active
	for child in _mp_players.get_children():
		child.queue_free()
	if not Net.active:
		return
	var ids := Net.players.keys()
	ids.sort()
	if ids.is_empty():
		_mp_players.add_child(UI.label("Connexion en cours…", 15, UI.BONE_DIM))
	for id in ids:
		var p: Dictionary = Net.players[id]
		var c := GameData.get_class_data(p.get("class", "knight"))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var swatch := ColorRect.new()
		swatch.color = c.ember
		swatch.custom_minimum_size = Vector2(6, 28)
		row.add_child(swatch)
		var who: String = p.get("name", "Joueur")
		if id == 1:
			who += "  (hôte)"
		if id == Net.my_id():
			who += "  · toi"
		var name_label := UI.label(who, 17, UI.GOLD if id == Net.my_id() else UI.BONE)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		row.add_child(UI.label(c.name, 15, c.ember.lerp(UI.BONE, 0.4)))
		_mp_players.add_child(row)
	_mp_start.visible = Net.is_host
	var copy: Button = _mp_lobby_box.get_node("Copy")
	copy.visible = Net.is_host
	# Tant que la box n'a pas répondu, on n'a que l'adresse locale (inutile hors de
	# la maison) : le bouton attend l'adresse Internet.
	copy.disabled = Net.upnp_pending
	copy.text = "Recherche de ton adresse Internet…" if Net.upnp_pending else "Copier mon adresse"
	if Net.is_host:
		var lines := ["Joueurs : %d / %d" % [ids.size(), Net.MAX_PLAYERS], ""]
		if Net.public_ip != "":
			lines.append("Adresse Internet : %s   (port %d)" % [Net.public_ip, Net.port])
		lines.append("Adresses locales / VPN : %s" % ", ".join(Net.local_addresses()))
		lines.append(Net.upnp_status)
		lines.append("Sans UPnP : ouvre le port %d en UDP sur ta box, ou utilisez tous un VPN de jeu gratuit (Radmin VPN, ZeroTier, Tailscale) et donne l'adresse VPN (Radmin : 26.x.x.x)." % Net.port)
		_mp_info.text = "\n".join(lines)
	else:
		_mp_info.text = "En attente du lancement par l'hôte…" if not ids.is_empty() else ""


## Test multijoueur (voir README) : une fenêtre héberge, l'autre rejoint
## 127.0.0.1, et l'hôte lance la partie dès que l'invité est là.
func _mp_test_lobby(as_host: bool) -> void:
	Net.set_meta("test_saved_name", GameData.data.get("player_name", ""))
	GameData.data["player_name"] = "Hote" if as_host else "Invite"
	GameData.selected_class = "knight" if as_host else "pyro"
	if as_host:
		Net.host(Net.DEFAULT_PORT + 7)
		for i in 200:
			await get_tree().create_timer(0.1).timeout
			if Net.players.size() >= 2:
				break
		print("MP lobby players=%d" % Net.players.size())
		await get_tree().create_timer(0.5).timeout
		Net.start_game()
	else:
		await get_tree().create_timer(1.0).timeout
		Net.join("127.0.0.1", Net.DEFAULT_PORT + 7)
		for i in 100:
			await get_tree().create_timer(0.1).timeout
			if Net.players.size() >= 2:
				break
		print("MP joined players=%d class=%s" % [Net.players.size(), Net.players.get(Net.my_id(), {}).get("class", "?")])


## Banc d'essai multijoueur (voir bench.gd) : l'hôte attend `players - 1` invités sur
## 127.0.0.1, puis lance la partie. `players` = 0 : on rejoint. Le pseudo n'est pas
## enregistré. Classe : --class=<id> (sinon une classe différente par joueur).
func _mp_bench_lobby(players: int) -> void:
	var as_host := players > 0
	GameData.data["player_name"] = "Hote" if as_host else "Invite%d" % (OS.get_process_id() % 100)
	var ranged := ["pyro", "ranger", "warden", "wraith", "necro"]
	GameData.selected_class = preload("res://scripts/bench.gd").arg_value("class", ranged[OS.get_process_id() % ranged.size()])
	if as_host:
		Net.host(Net.DEFAULT_PORT + 7)
		for i in 600:
			await get_tree().create_timer(0.1).timeout
			if Net.players.size() >= players:
				break
		print("BENCH lobby players=%d" % Net.players.size())
		await get_tree().create_timer(0.5).timeout
		Net.start_game()
	else:
		await get_tree().create_timer(1.0).timeout
		Net.join("127.0.0.1", Net.DEFAULT_PORT + 7)
