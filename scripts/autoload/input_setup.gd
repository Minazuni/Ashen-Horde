extends Node
## Déclare les actions clavier / souris au démarrage, et gère les touches choisies
## par le joueur (menu Paramètres > Touches), gardées dans la sauvegarde.
## On utilise les touches *physiques* : la position WASD correspond à ZQSD
## sur un clavier AZERTY, donc les deux dispositions marchent.

## Les touches ont changé (menu des touches) : les textes « [E] » se mettent à jour.
signal bindings_changed

## Actions modifiables, dans l'ordre du menu : [action, nom affiché].
const REBINDABLE := [
	["move_forward", "Avancer"],
	["move_back", "Reculer"],
	["move_left", "Gauche"],
	["move_right", "Droite"],
	["jump", "Sauter"],
	["dash", "Dash"],
	["attack", "Attaquer"],
	["skill_1", "Compétence 1"],
	["skill_2", "Compétence 2"],
	["aim_cancel", "Annuler la visée"],
	["equipment", "Équipement"],
	["party_toggle", "Replier le groupe"],
]
## Deux emplacements par action. Touche : {"k": code physique} ; souris : {"m": bouton}.
const DEFAULTS := {
	"move_forward": [{"k": KEY_W}, {"k": KEY_UP}],
	"move_back": [{"k": KEY_S}, {"k": KEY_DOWN}],
	"move_left": [{"k": KEY_A}, {"k": KEY_LEFT}],
	"move_right": [{"k": KEY_D}, {"k": KEY_RIGHT}],
	"jump": [{"k": KEY_SPACE}],
	# Position physique Q : la touche A sur un clavier AZERTY (Q y sert déjà à aller à gauche).
	"dash": [{"k": KEY_Q}, {"k": KEY_SHIFT}],
	"attack": [{"m": MOUSE_BUTTON_LEFT}],
	# Compétences de classe (R sert aussi à recommencer, mais seulement après la mort).
	"skill_1": [{"k": KEY_E}],
	"skill_2": [{"k": KEY_R}],
	# Clic droit : annule la visée d'une compétence (touche maintenue).
	"aim_cancel": [{"m": MOUSE_BUTTON_RIGHT}],
	"equipment": [{"k": KEY_F}],
	# Multijoueur : replier / déplier les fiches des alliés.
	"party_toggle": [{"k": KEY_TAB}],
}
const SLOTS := 2


func _ready() -> void:
	# Fixe, hors menu : recommencer après la mort.
	_set_events("restart", [{"k": KEY_R}])
	for action in DEFAULTS:
		_set_events(action, DEFAULTS[action])
	# La sauvegarde est lue par GameData, chargé juste après ce nœud.
	apply_saved.call_deferred()


## Raccourcis fixes, partout dans le jeu : F11 ou Alt+Entrée passent en plein écran
## ou en fenêtre. Traités ici pour qu'Alt+Entrée ne valide pas aussi un bouton.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_F11 or (key.alt_pressed and key.keycode in [KEY_ENTER, KEY_KP_ENTER]):
		GameData.toggle_fullscreen()
		get_viewport().set_input_as_handled()


## Applique les touches gardées dans la sauvegarde (par-dessus celles par défaut).
func apply_saved() -> void:
	var saved = GameData.data.get("bindings", {})
	if not saved is Dictionary:
		return
	for action in saved:
		if DEFAULTS.has(action) and saved[action] is Array:
			_set_events(action, saved[action])
	bindings_changed.emit()


## Emplacements d'une action : SLOTS descripteurs ({} = vide).
func get_slots(action: String) -> Array:
	var out := []
	for e in InputMap.action_get_events(action):
		var d := describe(e)
		if not d.is_empty():
			out.append(d)
	while out.size() < SLOTS:
		out.append({})
	return out.slice(0, SLOTS)


## Change un emplacement. La touche est retirée des autres actions qui l'utilisaient
## (une touche = une seule action). `desc` vide : efface l'emplacement.
func set_slot(action: String, slot: int, desc: Dictionary) -> void:
	if not desc.is_empty():
		for other in DEFAULTS:
			var list := get_slots(other)
			var changed := false
			for i in list.size():
				if list[i] == desc:
					list[i] = {}
					changed = true
			if changed:
				_set_events(other, list)
	var slots := get_slots(action)
	slots[slot] = desc
	_set_events(action, slots)
	_save()


func reset_defaults() -> void:
	for action in DEFAULTS:
		_set_events(action, DEFAULTS[action])
	GameData.data.erase("bindings")
	GameData.save_data()
	bindings_changed.emit()


## Texte de la première touche d'une action (« E », « Clic gauche »…), ou « — ».
func action_label(action: String) -> String:
	for d in get_slots(action):
		if not d.is_empty():
			return label_of(d)
	return "—"


## Toutes les touches d'une action : « A / Maj ».
func action_labels(action: String) -> String:
	var parts := []
	for d in get_slots(action):
		if not d.is_empty():
			parts.append(label_of(d))
	return " / ".join(parts) if not parts.is_empty() else "—"


static func describe(e: InputEvent) -> Dictionary:
	if e is InputEventKey:
		var code: int = e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
		return {"k": code} if code != KEY_NONE else {}
	if e is InputEventMouseButton:
		return {"m": e.button_index}
	return {}


const MOUSE_NAMES := {MOUSE_BUTTON_LEFT: "Clic gauche", MOUSE_BUTTON_RIGHT: "Clic droit",
	MOUSE_BUTTON_MIDDLE: "Clic molette", MOUSE_BUTTON_XBUTTON1: "Souris 4", MOUSE_BUTTON_XBUTTON2: "Souris 5"}
const KEY_NAMES := {KEY_SPACE: "Espace", KEY_SHIFT: "Maj", KEY_CTRL: "Ctrl", KEY_ALT: "Alt",
	KEY_TAB: "Tab", KEY_CAPSLOCK: "Verr. maj", KEY_UP: "↑", KEY_DOWN: "↓", KEY_LEFT: "←",
	KEY_RIGHT: "→", KEY_ENTER: "Entrée", KEY_BACKSPACE: "Retour arr.", KEY_DELETE: "Suppr"}


## Nom lisible : la lettre réellement imprimée sur la touche (A en AZERTY, Q en QWERTY).
static func label_of(d: Dictionary) -> String:
	if d.has("m"):
		return MOUSE_NAMES.get(int(d.m), "Souris %d" % int(d.m))
	var code := int(d.get("k", KEY_NONE))
	if KEY_NAMES.has(code):
		return KEY_NAMES[code]
	if DisplayServer.get_name() != "headless":
		code = DisplayServer.keyboard_get_label_from_physical(code)
	return OS.get_keycode_string(code)


func _set_events(action: String, descs: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_erase_events(action)
	for d in descs:
		if not d is Dictionary or d.is_empty():
			continue
		if d.has("m"):
			var m := InputEventMouseButton.new()
			m.button_index = int(d.m) as MouseButton
			InputMap.action_add_event(action, m)
		elif d.has("k"):
			var k := InputEventKey.new()
			k.physical_keycode = int(d.k) as Key
			InputMap.action_add_event(action, k)


func _save() -> void:
	var out := {}
	for action in DEFAULTS:
		out[action] = get_slots(action).filter(func(d: Dictionary) -> bool: return not d.is_empty())
	GameData.data["bindings"] = out
	GameData.save_data()
	bindings_changed.emit()
