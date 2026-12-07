extends Node
## Déclare les actions clavier au démarrage.
## On utilise les touches *physiques* : la position WASD correspond à ZQSD
## sur un clavier AZERTY, donc les deux dispositions marchent.

func _ready() -> void:
	_add_action("move_forward", [KEY_W, KEY_UP])
	_add_action("move_back", [KEY_S, KEY_DOWN])
	_add_action("move_left", [KEY_A, KEY_LEFT])
	_add_action("move_right", [KEY_D, KEY_RIGHT])
	_add_action("jump", [KEY_SPACE])
	# Position physique Q : la touche A sur un clavier AZERTY (Q y sert déjà à aller à gauche).
	_add_action("dash", [KEY_Q, KEY_SHIFT])
	_add_action("restart", [KEY_R])
	# Compétences de classe (R sert aussi à recommencer, mais seulement après la mort).
	_add_action("skill_1", [KEY_E])
	_add_action("skill_2", [KEY_R])
	_add_action("equipment", [KEY_F])
	# Attaque : clic gauche (maintenu = attaque continue).
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", click)
	# Clic droit : annule la visée d'une compétence (touche E ou R maintenue).
	if not InputMap.has_action("aim_cancel"):
		InputMap.add_action("aim_cancel")
		var right := InputEventMouseButton.new()
		right.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("aim_cancel", right)


func _add_action(action: StringName, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)
