extends Control
## Guide du joueur, construit entièrement en code.
## Utilisation : `var guide := GameGuide.new(); add_child(guide); guide.setup()`.
## Le parent peut écouter `closed` et appeler `open_chapter(index)` si besoin.

signal closed

const UI := preload("res://scripts/ui_style.gd")
const NpcUI := preload("res://scripts/npc_ui.gd")

const CHAPTERS := [
	{"title": "Commencer", "intro": "Une partie alterne préparation à la Taverne et expédition. Chaque choix doit aider à tenir jusqu'au prochain gardien.", "points": [
		"Ramasse les âmes d'XP : à chaque niveau, choisis une bénédiction parmi trois cartes.",
		"Reste mobile, vise les groupes et garde le dash pour sortir d'un encerclement.",
		"Après deux minutes dans une zone, son gardien arrive. Bats-le puis emprunte son portail pour continuer.",
		"Pour débuter : garde les Braises éteintes, apprends les attaques, puis investis tes premières Cendres dans une affinité utile à ta classe.",
		"À la mort, tes bénédictions de partie disparaissent. Tu conserves ta collection, tes Cendres et tes achats permanents."
	]},
	{"title": "Commandes", "intro": "Les touches peuvent être changées dans Paramètres. Les libellés ci-dessous suivent ta configuration actuelle.", "points": [], "commands": [
		["move_forward", "Avancer"], ["move_back", "Reculer"], ["move_left", "Gauche"], ["move_right", "Droite"],
		["attack", "Attaquer"], ["jump", "Sauter"], ["dash", "Dash"], ["skill_1", "Compétence 1"],
		["skill_2", "Compétence 2"], ["equipment", "Équipement actif"], ["aim_cancel", "Annuler la visée"], ["party_toggle", "Replier le groupe"]
	], "note": "Maintiens une compétence pour viser, puis relâche pour la lancer ; un appui bref conserve le ciblage automatique. Souris : caméra ; molette : zoom dans la Taverne. Échap ferme le livre."},
	{"title": "La Taverne", "intro": "La Taverne prépare la prochaine expédition et conserve tes progrès.", "points": [
		"Le Reliquaire dépense les Cendres pour les affinités, les rangs maximum, les bénédictions diamant et les recettes de fusion.",
		"La Forge transforme les ressources en objets mythiques, améliore une pièce, retouche un affixe ou récupère une pièce contre des Cendres.",
		"Les Contrats proposent trois objectifs actifs : un contrat rempli donne sa récompense immédiatement et est remplacé.",
		"Approche un PNJ ou un pupitre et utilise la touche indiquée. Le livre se trouve au pupitre à droite, dans la salle.",
		"Les personnages et leurs compétences se choisissent avant le départ ; la maîtrise est suivie séparément pour chaque classe."
	]},
	{"title": "Cendres & reliquaire", "intro": "Les Cendres sont la progression persistante : elles restent après la partie et servent au Reliquaire.", "points": [
		"Achète une affinité pour renforcer un augment précis, puis son rang maximum si tu veux pousser ce build.",
		"Les bénédictions diamant sont uniques à la partie ; les fusions demandent d'avoir appris leur recette au Reliquaire.",
		"Survivre, abattre des ennemis, avancer de zone et vaincre des gardiens rapporte des Cendres. Braises et corruption augmentent ce gain ; les contrats donnent des récompenses à part.",
		"Les fusions de départ sont Frénésie et Seigneur vampire ; les autres recettes s'apprennent au Reliquaire."
	]},
	{"title": "Maîtrise", "intro": "Chaque classe conserve son expérience de maîtrise et ses récompenses.", "points": [
		"Chaque Cendre gagnée pendant une partie donne aussi un point de maîtrise à la classe jouée. Dépenser tes Cendres ne retire aucune maîtrise.",
		"Les paliers sont à 300, 1 000, 2 500, 5 000 et 9 000 XP.",
		"Elle débloque des apparences, un légendaire de classe au palier 4 et un titre au palier 5."
	]},
	{"title": "Bénédictions", "intro": "Les améliorations de niveau construisent ton personnage pendant la partie.", "points": [
		"À chaque niveau, trois cartes sont proposées. Relancer remplace les propositions ; Bannir retire un augment des choix pour le reste de la partie.",
		"Une carte peut être reprise jusqu'à son rang maximum ; compare sa valeur immédiate avec la direction de ton build.",
		"Les raretés donnent des valeurs différentes. Une bénédiction diamant est beaucoup plus forte, mais ne se prend qu'une fois.",
		"Pour une fusion, apprends sa recette puis monte ses deux augments au rang 3 (ou à leur maximum s'il est inférieur). Une carte de fusion supplémentaire peut alors apparaître.",
		"Mélange dégâts, survie, portée ou recharge : un bonus utile maintenant vaut souvent mieux qu'un bonus parfait plus tard."
	]},
	{"title": "Équipement", "intro": "L'équipement persiste entre les runs. Il complète les bénédictions sans les remplacer.", "points": [
		"L'objet actif se choisit avant de partir : potion, bombe ou autre pouvoir à recharge. Sa touche figure dans le chapitre Commandes ; les défis en débloquent d'autres.",
		"Tu portes 6 pièces : arme, casque, armure, 2 anneaux et talisman. Une même pièce ne peut pas occuper deux emplacements.",
		"Les affixes peuvent renforcer dégâts, PV, vitesse, critique, XP, ramassage, compétences ou dégâts/pénétration élémentaires.",
		"Un mythique est unique et très puissant : deux mythiques équipés au plus, avec une corruption qui augmente la difficulté."
	]},
	{"title": "Loot & Forge", "intro": "Les ennemis et gardiens fournissent les matériaux qui font avancer la collection.", "points": [
		"Les objets communs et rares apparaissent pendant les expéditions ; les ressources de carte et de gardien servent aux recettes.",
		"À la Forge, Tremper augmente le niveau de la pièce (jusqu'au niveau 5) ; Retailler relance la valeur de l'affixe choisi, avec son coût.",
		"Récupérer détruit une pièce mais rend des Cendres et peut rendre une ressource rare : vérifie avant de confirmer.",
		"Survole une recette mythique pour voir les ingrédients et leur provenance. Choisis ensuite les pièces à porter sur la fiche de ta classe."
	]},
	{"title": "Contrats & événements", "intro": "Des objectifs courts donnent une direction à chaque expédition.", "points": [
		"Consulte tes trois contrats avant le départ : certains demandent une classe, un gardien précis ou de garder ton objet actif inutilisé.",
		"Les éliminations d'un type d'ennemi se cumulent entre les parties. Les autres contrats se réussissent dans une seule partie.",
		"Un contrat qui ne te convient pas peut être rejeté : un seul rejet est disponible par jour.",
		"En zone, lis l'objectif de l'événement et sa jauge : élite à chasser, sanctuaire à défendre ou autre occasion de gagner du butin. Garde une issue pour te replier."
	]},
	{"title": "Braises & corruption", "intro": "Les Braises sont des défis facultatifs choisis avant la partie, en échange de davantage de Cendres.", "points": [
		"Chair dure : ennemis +40 % PV ; Horde affamée : ennemis +15 % vitesse ; Gardiens enragés : gardiens +50 % PV et attaques plus fréquentes.",
		"Sans répit retire le cœur garanti à la mort du gardien ; Élites ajoute un ennemi sur 30, plus résistant et plus rentable ; Brume épaissit le brouillard.",
		"Chaque Braise active augmente le multiplicateur de Cendres selon son bonus. Commence avec un seul défi que tu maîtrises.",
		"La corruption vient des mythiques portés (niveau 0 à 2) : elle renforce les ennemis mais augmente aussi les Cendres."
	]},
	{"title": "Éléments & coop", "intro": "Adapte tes dégâts aux ennemis et reste à portée des alliés.", "points": [
		"Les quatre éléments sont Gel, Feu, Poison et Chaos. Les résistances réduisent les dégâts ; la pénétration les ignore en partie.",
		"Le Chaos est moins affecté par une résistance positive : cherche les affixes qui correspondent à ton arme et à tes ennemis.",
		"La coop accueille 2 à 6 joueurs. Reste près d'un allié à terre pour le relever ; plusieurs alliés le relèvent plus vite.",
		"La pause ne stoppe pas le monde en coop : communique avant d'ouvrir un menu. Quand tout le groupe tombe, la partie se termine.",
		"Coordonne les rôles : contrôle et survie ouvrent des fenêtres, dégâts et effets élémentaires les exploitent."
	]}
]

var _chapter_buttons: Array[Button] = []
var _body: VBoxContainer
var _scroll: ScrollContainer
var _title: Label
var _index := 0


func setup(chapter := 0) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for child in get_children():
		child.queue_free()
	_index = clampi(chapter, 0, CHAPTERS.size() - 1)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", NpcUI.panel_style())
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 48
	panel.offset_right = -48
	panel.offset_top = 28
	panel.offset_bottom = -28
	add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)
	var head := HBoxContainer.new()
	root.add_child(head)
	_title = UI.serif_label("LE LIVRE DU SURVIVANT", 28, UI.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var close := NpcUI.button("Fermer  [Échap]", Vector2(190, 40))
	close.pressed.connect(func(): closed.emit())
	head.add_child(close)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 14)
	root.add_child(split)
	var nav := VBoxContainer.new()
	nav.custom_minimum_size = Vector2(205, 0)
	nav.add_theme_constant_override("separation", 5)
	split.add_child(nav)
	_chapter_buttons.clear()
	for i in CHAPTERS.size():
		var b := NpcUI.button("%d  %s" % [i + 1, CHAPTERS[i].title], Vector2(205, 38))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func(): open_chapter(i))
		nav.add_child(b)
		_chapter_buttons.append(b)
	var content_panel := PanelContainer.new()
	content_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_panel.add_theme_stylebox_override("panel", NpcUI.card_style(UI.GOLD))
	split.add_child(content_panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	content_panel.add_child(margin)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 9)
	_scroll.add_child(_body)
	_show_chapter()
	close.grab_focus()


func open_chapter(index: int) -> void:
	_index = clampi(index, 0, CHAPTERS.size() - 1)
	if is_instance_valid(_body):
		_show_chapter()


func _show_chapter() -> void:
	_scroll.scroll_vertical = 0
	for child in _body.get_children():
		child.queue_free()
	for i in _chapter_buttons.size():
		_chapter_buttons[i].modulate = Color(1.0, 0.86, 0.58) if i == _index else Color.WHITE
	var chapter: Dictionary = CHAPTERS[_index]
	_body.add_child(UI.serif_label(str(chapter.title).to_upper(), 24, UI.GOLD))
	var intro := UI.label(str(chapter.intro), 16, UI.BONE)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(intro)
	var line := ColorRect.new()
	line.color = Color(UI.BRONZE, 0.8)
	line.custom_minimum_size = Vector2(0, 1)
	_body.add_child(line)
	if chapter.has("commands"):
		_add_commands(chapter.commands)
	else:
		for point in chapter.points:
			var label := UI.label("• " + str(point), 15, UI.BONE)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_body.add_child(label)
	if chapter.has("note"):
		var note := UI.label(str(chapter.note), 14, UI.BONE_DIM)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(note)


func _add_commands(commands: Array) -> void:
	var input_setup = get_node_or_null("/root/InputSetup")
	for pair in commands:
		var action := str(pair[0])
		var key_text := "—"
		if input_setup != null and input_setup.has_method("action_labels"):
			key_text = str(input_setup.action_labels(action))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var name_label := UI.label(str(pair[1]), 15, UI.BONE)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var key_label := UI.label("[ %s ]" % key_text, 15, UI.GOLD)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(key_label)
		_body.add_child(row)


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
