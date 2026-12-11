extends Control
## Grimoire des bénédictions : récapitule toutes les améliorations qu'on peut obtenir
## en montant de niveau (valeurs selon la rareté, rang maximum) et les bénédictions
## de diamant. Ouvert depuis l'écran titre ou le menu pause ; en partie, il montre
## aussi le rang déjà obtenu de chacune.
##
## Utilisation : `var c := UpgradeCodex.new()`, l'ajouter, puis `c.setup(...)`.

signal closed

const UI := preload("res://scripts/ui_style.gd")
const Upgrades := preload("res://scripts/upgrades.gd")


## `levels` : rangs obtenus pendant la partie ({} hors partie).
## `weapon_style` : arme de la classe ("sword" change le nom de certaines améliorations).
## `in_run` : vrai en partie (affiche les rangs obtenus).
func setup(levels: Dictionary, weapon_style: String, in_run: bool) -> void:
	for child in get_children():
		child.queue_free()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_style(0.96))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 60
	panel.offset_right = -60
	panel.offset_top = 30
	panel.offset_bottom = -30
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var head := HBoxContainer.new()
	column.add_child(head)
	var title := UI.label("GRIMOIRE DES BÉNÉDICTIONS", 30, UI.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := UI.button("Fermer  [Échap]", Vector2(200, 44))
	close.pressed.connect(func(): closed.emit())
	head.add_child(close)

	column.add_child(_rarity_legend())

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 16)
	scroll.add_child(margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	margin.add_child(body)

	body.add_child(_section("Améliorations  ·  %d" % Upgrades.LIST.size(),
			"Proposées à chaque niveau, chacune avec une rareté tirée au hasard. On peut les reprendre jusqu'au rang maximum."))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	body.add_child(grid)
	for u in Upgrades.LIST:
		grid.add_child(_upgrade_card(u, levels.get(u.id, 0), weapon_style, in_run))

	body.add_child(_section("Bénédictions de diamant  ·  %d" % Upgrades.DIAMONDS.size(),
			"Inédites et bien plus fortes, une seule fois par partie. Chance qu'une proposition soit en diamant : %d %%, à tous les niveaux." % roundi(Upgrades.diamond_chance() * 100.0)))
	var dgrid := GridContainer.new()
	dgrid.columns = 2
	dgrid.add_theme_constant_override("h_separation", 12)
	dgrid.add_theme_constant_override("v_separation", 10)
	body.add_child(dgrid)
	for d in Upgrades.DIAMONDS:
		dgrid.add_child(_diamond_card(d, levels.has(d.id), in_run))

	body.add_child(_section("Fusions  ·  %d" % Upgrades.FUSIONS.size(),
			"Deux augments au rang 3 peuvent fusionner en une carte unique. Les recettes se débloquent au Reliquaire."))
	var fgrid := GridContainer.new()
	fgrid.columns = 2
	fgrid.add_theme_constant_override("h_separation", 12)
	fgrid.add_theme_constant_override("v_separation", 10)
	body.add_child(fgrid)
	for f in Upgrades.FUSIONS:
		fgrid.add_child(_fusion_card(f, in_run))

	close.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()


## Les trois raretés, leur multiplicateur et leur chance (identique à tous les niveaux).
func _rarity_legend() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	var total := 0.0
	for r in Upgrades.RARITIES:
		total += r.weight
	for r in Upgrades.RARITIES:
		var text := "■ %s : x%s  (%d %%)" % [r.name, _num(r.mult), roundi(r.weight / total * 100.0)]
		row.add_child(UI.label(text, 15, r.color))
	row.add_child(UI.label("◆ Diamant : bénédiction unique", 15, Upgrades.DIAMOND.color))
	var note := UI.label("Ces chances restent les mêmes du premier au dernier niveau.", 13, UI.BONE_DIM)
	var box := VBoxContainer.new()
	box.add_child(row)
	box.add_child(note)
	return box


func _upgrade_card(u: Dictionary, rank: int, weapon_style: String, in_run: bool) -> Control:
	var max_r: int = Upgrades.max_rank(u.id)
	var maxed: bool = rank >= max_r
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UI.box_style(Color(0.08, 0.07, 0.06, 0.95),
			UI.GOLD if rank > 0 else Color(0.25, 0.2, 0.14)))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	card.add_child(box)

	# Nom et description adaptés à l'arme (l'épée renomme certaines améliorations).
	var bronze := Upgrades.for_weapon(Upgrades.make(u, Upgrades.RARITIES[0]), weapon_style)
	var head := HBoxContainer.new()
	box.add_child(head)
	var name_label := UI.label(bronze.name, 17, UI.GOLD)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var rank_text := "rang max %d" % max_r
	if in_run:
		rank_text = ("rang %d / %d" % [rank, max_r]) + ("  ·  complet" if maxed else "")
	head.add_child(UI.label(rank_text, 13, UI.GOLD if rank > 0 else UI.BONE_DIM))
	var desc := UI.label(bronze.desc, 14, UI.BONE)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(desc)

	# Valeur selon la rareté.
	var values := RichTextLabel.new()
	values.bbcode_enabled = true
	values.fit_content = true
	values.scroll_active = false
	values.autowrap_mode = TextServer.AUTOWRAP_OFF
	values.add_theme_font_size_override("normal_font_size", 13)
	var parts := []
	for r in Upgrades.RARITIES:
		var o := Upgrades.make(u, r)
		parts.append("[color=#%s]%s %s[/color]" % [r.color.to_html(false), r.name, Upgrades._format(o.amount, u.kind)])
	values.text = "   ·   ".join(parts)
	box.add_child(values)
	if maxed:
		card.modulate = Color(1, 1, 1, 0.75)
	return card


func _diamond_card(d: Dictionary, owned: bool, in_run: bool) -> Control:
	var color: Color = Upgrades.DIAMOND.color
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := UI.box_style(Color(0.05, 0.1, 0.13, 0.95), color if owned else color.darkened(0.45))
	style.set_border_width_all(2 if owned else 1)
	card.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	card.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var name_label := UI.label("◆ " + d.name, 17, color)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	if in_run:
		head.add_child(UI.label("obtenue" if owned else "pas encore", 13, color if owned else UI.BONE_DIM))
	var desc := UI.label(d.desc, 14, UI.BONE)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(desc)
	return card


func _section(title: String, text: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 4)
	box.add_child(spacer)
	box.add_child(UI.label(title.to_upper(), 17, UI.GOLD))
	var line := ColorRect.new()
	line.color = Color(UI.BRONZE, 0.7)
	line.custom_minimum_size = Vector2(0, 1)
	box.add_child(line)
	var note := UI.label(text, 13, UI.BONE_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	return box


func _num(x: float) -> String:
	return ("%d" % roundi(x)) if is_equal_approx(x, roundf(x)) else ("%.1f" % x).replace(".", ",")


## Carte d'une fusion : recette connue ou « ??? ».
func _fusion_card(f: Dictionary, in_run: bool) -> Control:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var known: bool = GameData.fusion_known(f.id)
	var style := UI.box_style(Color(0.08, 0.07, 0.06, 0.95),
			Color(0.95, 0.78, 0.3) if known else Color(0.25, 0.2, 0.14))
	card.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	card.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var name_label := UI.label(f.name if known else "???", 17, Color(0.95, 0.78, 0.3) if known else UI.BONE_DIM)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	if known:
		var a_name: String = Upgrades.base_def(f.a).get("name", "???")
		var b_name: String = Upgrades.base_def(f.b).get("name", "???")
		head.add_child(UI.label("%s + %s" % [a_name, b_name], 13, UI.BONE_DIM))
	var desc := UI.label(f.desc, 14, UI.BONE)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(desc)
	return card
