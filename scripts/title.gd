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
var _inspect_box: VBoxContainer
var _inspected := ""
var _footer_box: VBoxContainer
var _class_group := ButtonGroup.new()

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
	_show(_main_view)
	_update_knight_look(GameData.selected_class)
	if "--smoke-test" in OS.get_cmdline_user_args():
		_run_smoke_test()


func _process(delta: float) -> void:
	_orbit += delta * 0.06
	var pos := Vector3(sin(_orbit) * 9.0, 3.2, cos(_orbit) * 9.0)
	_camera.look_at_from_position(pos, Vector3(0, 1.4, 0))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _main_view.visible:
		_show(_main_view)


func _show(view: Control) -> void:
	for v in [_main_view, _class_view, _challenge_view, _codex_view]:
		v.visible = v == view
	if view == _class_view:
		# Ouvre sur la dernière classe jouée (et met son bouton en focus).
		_inspected = ""
		_inspect(GameData.selected_class)
		return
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


## Volume par paliers de 25 % (0 = coupé), gardé dans la sauvegarde.
func _cycle_volume(button: Button, label: String, key: String) -> void:
	var v := float(GameData.data.get(key, 0.7))
	v = 0.0 if v >= 0.99 else snappedf(minf(v + 0.25, 1.0), 0.25)
	GameData.data[key] = v
	GameData.save_data()
	Sound.apply_volumes()
	_volume_text(button, label, key)


func _volume_text(button: Button, label: String, key: String) -> void:
	var v := float(GameData.data.get(key, 0.7))
	button.text = "%s : %s" % [label, "coupé" if v <= 0.001 else "%d %%" % roundi(v * 100.0)]


func _cycle_graphics() -> void:
	GameData.set_graphics_quality((GameData.graphics_quality() + 1) % GameData.GRAPHICS_LEVELS.size())
	get_tree().reload_current_scene()


func _start_game(class_id: String) -> void:
	GameData.selected_class = class_id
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
	var challenges := UI.button("Défis")
	challenges.pressed.connect(func(): _show(_challenge_view))
	menu.add_child(challenges)
	var codex := UI.button("Bénédictions")
	codex.pressed.connect(func(): _show(_codex_view))
	menu.add_child(codex)
	var graphics := UI.button("Graphismes : %s" % GameData.GRAPHICS_LEVELS[GameData.graphics_quality()])
	graphics.pressed.connect(_cycle_graphics)
	menu.add_child(graphics)
	var sound_row := HBoxContainer.new()
	sound_row.add_theme_constant_override("separation", 8)
	menu.add_child(sound_row)
	for pair in [["Musique", "music_volume"], ["Effets", "sfx_volume"]]:
		var vol := UI.button("", Vector2(146, 52))
		vol.add_theme_font_size_override("font_size", 17)
		vol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_volume_text(vol, pair[0], pair[1])
		vol.pressed.connect(_cycle_volume.bind(vol, pair[0], pair[1]))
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
	var hint := UI.label("Survole ou sélectionne une classe pour l'inspecter", 13, UI.BONE_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(hint)
	for c in GameData.CLASSES:
		list.add_child(_class_entry(c))
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_child(filler)
	var back := UI.button("Retour", Vector2(0, 44))
	back.pressed.connect(func(): _show(_main_view))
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
	b.pressed.connect(_inspect.bind(c.id))
	b.mouse_entered.connect(_inspect.bind(c.id))
	b.focus_entered.connect(_inspect.bind(c.id))
	if c.id == GameData.selected_class:
		b.button_pressed = true
	return b


## Arme de chaque style : nom affiché et explication.
const WEAPON_INFO := {
	"sword": {"name": "Épée", "desc": "Fauche en arc de 150° tous les ennemis à portée. Aucune magie."},
	"crossbow": {"name": "Arbalète", "desc": "Carreaux très rapides tirés sur l'ennemi le plus proche."},
	"orb": {"name": "Braises (magie)", "desc": "Un orbe flottant lance des braises sur les ennemis proches."},
	"axe": {"name": "Haches de lancer", "desc": "Haches qui tournoient et transpercent les rangs."},
	"knives": {"name": "Couteaux de lancer", "desc": "Lames rapides qui traversent plusieurs ennemis."},
	"greatsword": {"name": "Espadon", "desc": "Épée à deux mains : balaie un arc de 230° et repousse fort. Lent mais dévastateur."},
	"soul": {"name": "Âmes (magie)", "desc": "Des âmes lentes jaillissent de l'orbe et poursuivent les ennemis."},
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
		var choose := UI.button("Jouer : %s" % c.name, Vector2(0, 50))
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
	var sub := UI.label("Chaque défi accompli débloque une nouvelle classe ou un équipement.", 15, UI.BONE_DIM)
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
		col.add_child(UI.label("Récompense — %s" % GameData.reward_text(ch), 13, UI.SOUL if done else UI.BONE_DIM))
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
	_show(_challenge_view)
	await get_tree().create_timer(0.5).timeout
	_save_screenshot("smoke_challenges.png")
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
