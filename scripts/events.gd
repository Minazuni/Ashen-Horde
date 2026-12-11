extends Node3D
## Directeur d'événements : pendant l'attente du gardien, un événement (deux à partir
## de la zone 3) se déclenche. L'hôte (ou le joueur seul) décide et l'annonce aux
## invités par l'événement réseau "evt" ; chacun le joue sur sa machine.
## Convention : _start_<id>(), _tick_<id>(delta), _end_<id>(success).
const Terrain := preload("res://scripts/terrain.gd")
const Pickup := preload("res://scripts/pickup.gd")
const GEM_SCENE := preload("res://scenes/xp_gem.tscn")
const Explosion := preload("res://scripts/explosion.gd")
const Gear := preload("res://scripts/gear.gd")

const EVENTS := [
	{"id": "elite", "name": "Élite porte-relique", "weight": 3, "min_zone": 1,
		"desc": "Une élite dorée fuit : abats-la en 30 s pour sa relique"},
	{"id": "sanctuary", "name": "Sanctuaire de cendres", "weight": 3, "min_zone": 1,
		"desc": "Reste 8 s dans le cercle : une bénédiction en Or t'attend"},
	{"id": "eclipse", "name": "Éclipse", "weight": 2, "min_zone": 2,
		"desc": "La horde accourt deux fois plus vite, mais chaque âme vaut double"},
	{"id": "altar", "name": "Autel du pacte", "weight": 2, "min_zone": 1,
		"desc": "Touche l'autel : +30 % de dégâts subis, mais ta prochaine bénédiction sera un diamant"},
	{"id": "golden_souls", "name": "Pluie d'âmes dorées", "weight": 2, "min_zone": 1,
		"desc": "Des âmes dorées tombent : 15 s pour les ramasser"},
]

var main: Node
var player: CharacterBody3D
var spawner: Node3D
var zones: Node
var hud: CanvasLayer

var current_event_id := ""
var event_active := false
var event_elapsed := 0.0
var event_duration := 0.0
var event_data := {}
var _event_success := false

var _next_event_time := 0.0
var _previous_event_id := ""
var _event_count_this_zone := 0
var _zone_max_events := 1
var _zone_elapsed := 0.0

var _rng := RandomNumberGenerator.new()
var _spawner_rate_scale_saved := 1.0
var _player_xp_mult_saved := 1.0
var _player_damage_mult_saved := 1.0
var _boss_defeated_connected := false
var _pending_elite_marker_id := -1
var _elite_enemy: Node3D
var _sanctuary_capture_time := 0.0
var _sanctuary_circle: MeshInstance3D
var _sanctuary_light: OmniLight3D
var _eclipse_overlay: ColorRect
var _altar_mesh: MeshInstance3D
var _altar_light: OmniLight3D
var _altar_accepted := false
var _golden_gems: Array = []
var _event_sound := ""
var _hint_timer := 0.0


func _ready() -> void:
	main = get_parent()
	player = main.get_node("Player")
	spawner = main.get_node("EnemySpawner")
	zones = main.get_node("ZoneManager")
	hud = main.get_node("HUD")
	zones.zone_changed.connect(_on_zone_changed)
	_on_zone_changed(zones.zone)


func _on_zone_changed(_zone: int) -> void:
	if event_active:
		force_end()
	_zone_elapsed = 0.0
	_zone_max_events = 1 if zones.zone < 3 else 2
	_event_count_this_zone = 0
	_next_event_time = _rng.randf_range(30.0, min(90.0, zones.zone_duration - 10.0))
	_previous_event_id = ""


## Vrai pour la machine qui décide (joueur seul ou hôte).
func _is_auth() -> bool:
	return not Net.is_client()


func _process(delta: float) -> void:
	var prof_t := Prof.t()
	_process_step(delta)
	Prof.add(&"dangers", prof_t)


func _process_step(delta: float) -> void:
	if event_active:
		_tick_event(delta)
		return
	if not _is_auth():
		return
	if zones.state != zones.WAITING:
		_next_event_time = 0.0
		return
	_zone_elapsed += delta
	if _zone_elapsed >= _next_event_time and _event_count_this_zone < _zone_max_events:
		_start_random_event()
		_event_count_this_zone += 1


func _start_random_event() -> void:
	var available: Array = []
	for ev in EVENTS:
		if zones.zone >= int(ev.min_zone) and ev.id != _previous_event_id:
			available.append(ev)
	if available.is_empty():
		return
	var total := 0.0
	for ev in available:
		total += float(ev.weight)
	var roll := _rng.randf() * total
	var chosen: Dictionary = available[-1]
	for ev in available:
		roll -= float(ev.weight)
		if roll <= 0.0:
			chosen = ev
			break
	start_event(chosen.id, _choose_event_position(), _rng.randi())


func _choose_event_position() -> Vector3:
	var center := player.global_position
	if Net.active:
		var alive := get_tree().get_nodes_in_group("heroes").filter(func(h): return not h.get("is_dead"))
		if not alive.is_empty():
			center = alive[_rng.randi() % alive.size()].global_position
	var angle := _rng.randf() * TAU
	var dist := _rng.randf_range(12.0, 18.0)
	var pos := center + Vector3(cos(angle), 0.0, sin(angle)) * dist
	pos.x = clampf(pos.x, -45.0, 45.0)
	pos.z = clampf(pos.z, -45.0, 45.0)
	return Terrain.on_ground(pos)


func start_event(id: String, pos: Vector3, seed_value: int, elite_net_id := 0) -> void:
	if event_active:
		return
	event_active = true
	current_event_id = id
	event_elapsed = 0.0
	event_data = {"pos": pos, "seed": seed_value, "elite_net_id": elite_net_id}
	_event_success = false
	zones.event_hint_override = true
	var info := {}
	for ev in EVENTS:
		if ev.id == id:
			info = ev
			break
	if not info.is_empty():
		hud.show_toast("%s\n%s" % [info.name, info.desc])
		_event_sound = "level_up"
		Sound.play(_event_sound)
	_start_event_by_id(id)
	if not event_active:
		return  # annulé au démarrage (plafond d'ennemis atteint…)
	if Net.active and Net.is_host and Net.game:
		Net.game.send_event("evt", [id, pos, seed_value, int(event_data.get("elite_net_id", 0))])
	_update_hint()


func _start_event_by_id(id: String) -> void:
	match id:
		"elite":
			event_duration = 30.0
			_start_elite()
		"sanctuary":
			event_duration = 25.0
			_start_sanctuary()
		"eclipse":
			event_duration = 25.0
			_start_eclipse()
		"altar":
			event_duration = 20.0
			_start_altar()
		"golden_souls":
			event_duration = 15.0
			_start_golden_souls()


func _tick_event(delta: float) -> void:
	event_elapsed += delta
	_tick_event_by_id(current_event_id, delta)
	# Suivi à l'écran rafraîchi dix fois par seconde (jauge et secondes).
	_hint_timer -= delta
	if _hint_timer <= 0.0 and event_active:
		_hint_timer = 0.1
		_update_hint()
	if event_duration > 0.0 and event_elapsed >= event_duration:
		_end_event(_event_success)


func _tick_event_by_id(id: String, delta: float) -> void:
	match id:
		"elite":
			_tick_elite(delta)
		"sanctuary":
			_tick_sanctuary(delta)
		"eclipse":
			_tick_eclipse(delta)
		"altar":
			_tick_altar(delta)
		"golden_souls":
			_tick_golden_souls(delta)


func _end_event_by_id(id: String, success: bool) -> void:
	match id:
		"elite":
			_end_elite(success)
		"sanctuary":
			_end_sanctuary(success)
		"eclipse":
			_end_eclipse(success)
		"altar":
			_end_altar(success)
		"golden_souls":
			_end_golden_souls(success)


func _end_event(success: bool) -> void:
	if not event_active:
		return
	var ended_id := current_event_id
	_end_event_by_id(ended_id, success)
	# Élite : l'issue est décidée par l'hôte et envoyée aux invités.
	if ended_id == "elite" and Net.active and Net.is_host and Net.game:
		Net.game.send_event("evt_end", [ended_id, success, event_data.get("death_pos", event_data["pos"])])
	zones.event_hint_override = false
	if hud.has_method("end_event"):
		hud.end_event(success)
	if zones.state == zones.WAITING:
		hud.update_zone_timer(zones.time_left)
	event_active = false
	current_event_id = ""
	_previous_event_id = ended_id
	# Restaurations communes
	if _spawner_rate_scale_saved != 1.0:
		spawner.rate_scale = _spawner_rate_scale_saved
		_spawner_rate_scale_saved = 1.0
	if _player_xp_mult_saved != 1.0:
		player.xp_mult = _player_xp_mult_saved
		_player_xp_mult_saved = 1.0
	# Le pacte de l'autel reste actif jusqu'au gardien (voir _restore_damage_mult).
	# Prochain événement de la zone, s'il en reste un.
	if _is_auth() and zones.state == zones.WAITING and _event_count_this_zone < _zone_max_events:
		_next_event_time = _zone_elapsed + 25.0 + _rng.randf_range(0.0, 30.0)
		_next_event_time = min(_next_event_time, zones.zone_duration - 5.0)
	# Notify main of success
	if success:
		main.event_successes += 1
	_cleanup_event_misc()


func _cleanup_event_misc() -> void:
	_pending_elite_marker_id = -1
	_elite_enemy = null
	_sanctuary_capture_time = 0.0
	_sanctuary_circle = null
	_sanctuary_light = null
	_eclipse_overlay = null
	_altar_mesh = null
	_altar_light = null
	_altar_accepted = false
	for gem in _golden_gems:
		if is_instance_valid(gem):
			gem.queue_free()
	_golden_gems.clear()


func force_end() -> void:
	if event_active:
		_end_event(false)


# ---------- événement : elite ----------

func _start_elite() -> void:
	if Net.is_client():
		# Côté invité : on attend l'ennemi pour poser le repère.
		_pending_elite_marker_id = int(event_data.get("elite_net_id", 0))
		return
	# Hôte : faire apparaître l'élite, jamais au-delà du plafond d'ennemis.
	if get_tree().get_node_count_in_group("enemies") >= spawner.max_enemies:
		_cancel_start()
		return
	var kind: String = ""
	var roster: Array = spawner.roster
	if not roster.is_empty():
		var total := 0.0
		for r in roster:
			total += float(r[1])
		var pick_roll := _rng.randf() * total
		for r in roster:
			pick_roll -= float(r[1])
			if pick_roll <= 0.0:
				kind = r[0]
				break
	if kind == "":
		kind = "minion"
	var enemy: Node3D = spawner.spawn_at(event_data["pos"], kind)
	if not enemy:
		_cancel_start()
		return
	_elite_enemy = enemy
	enemy.max_health *= 8.0
	enemy.health = enemy.max_health
	enemy.scale = Vector3.ONE * 1.5
	enemy.set_meta("relic_elite", true)
	enemy.set_meta("elite", true)
	enemy.behavior = "fleer"
	event_data["elite_contact"] = enemy.contact_damage
	enemy.contact_damage = 0.0
	event_data["elite_net_id"] = enemy.net_id
	# Repère doré
	_add_elite_marker(enemy)
	enemy.died.connect(_on_elite_died)
	event_data["death_pos"] = enemy.global_position
	_update_hint()


func _add_elite_marker(enemy: Node3D) -> void:
	var marker := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.7
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.2)
	mat.emission_energy_multiplier = 3.0
	marker.mesh = sphere
	marker.material_override = mat
	marker.name = "RelicMarker"
	marker.position = Vector3(0, 2.2 / enemy.scale.y, 0)
	enemy.add_child(marker)
	var light := OmniLight3D.new()
	light.name = "RelicLight"
	light.light_color = Color(1.0, 0.85, 0.2)
	light.light_energy = 1.5
	light.omni_range = 5.0
	light.position = Vector3(0, 1.8 / enemy.scale.y, 0)
	enemy.add_child(light)
	# Animation simple de rotation
	var tween := marker.create_tween()
	tween.set_loops()
	tween.tween_property(marker, "rotation:y", TAU, 2.0).as_relative()


func _on_elite_died(dead: Node3D) -> void:
	if not _is_auth() or current_event_id != "elite":
		return
	_event_success = true
	event_data["death_pos"] = dead.global_position
	_end_event(true)


func _tick_elite(delta: float) -> void:
	if _is_auth():
		if not is_instance_valid(_elite_enemy):
			_event_success = true  # mort sans signal : sécurité
			_end_event(true)
	elif _pending_elite_marker_id > 0 and Net.game:
		var enemy = Net.game.enemies.get(_pending_elite_marker_id)
		if is_instance_valid(enemy):
			_elite_enemy = enemy
			_add_elite_marker(enemy)
			_pending_elite_marker_id = -1


func _end_elite(success: bool) -> void:
	if success:
		# Récompense pour chaque joueur sur sa machine.
		_give_elite_reward()
	# Échappée : l'élite redevient un ennemi ordinaire (pas de nœud à supprimer,
	# donc rien à synchroniser) ; son repère disparaît chez chacun.
	if is_instance_valid(_elite_enemy):
		for n in ["RelicMarker", "RelicLight"]:
			var child := _elite_enemy.get_node_or_null(n)
			if child:
				child.queue_free()
		if _is_auth() and not success:
			_elite_enemy.behavior = "melee"
			_elite_enemy.contact_damage = float(event_data.get("elite_contact", 0.0))
			_elite_enemy.max_health /= 8.0
			_elite_enemy.health = minf(_elite_enemy.health, _elite_enemy.max_health)


func _give_elite_reward() -> void:
	var reward := 40
	GameData.run_contract_gains.append(["Élite porte-relique", reward])
	GameData.data.ashes += reward
	GameData.data.ashes_total += reward
	# Pièce rare en récompense.
	var slot: String = Gear.SLOTS[randi() % Gear.SLOTS.size()]
	var piece: Dictionary = Gear.generate_piece("rare", slot, 1, "", GameData.run_braises.size())
	main._hud.show_toast("Élite vaincue : %s" % GameData.add_gear(piece))
	var pos: Vector3 = event_data.get("death_pos", event_data["pos"])
	for i in 2:
		var p := Pickup.new()
		p.kind = Pickup.random_kind()
		var a := TAU * i / 2.0
		p.position = Terrain.on_ground(pos + Vector3(cos(a), 0.0, sin(a)) * 2.0)
		main.add_child.call_deferred(p)


# ---------- événement : sanctuary ----------

func _start_sanctuary() -> void:
	var pos: Vector3 = event_data["pos"]
	_sanctuary_capture_time = 0.0
	# Cercle au sol
	_sanctuary_circle = MeshInstance3D.new()
	var circle_mesh := CylinderMesh.new()
	circle_mesh.top_radius = 4.0
	circle_mesh.bottom_radius = 4.0
	circle_mesh.height = 0.05
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.55, 0.2, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sanctuary_circle.mesh = circle_mesh
	_sanctuary_circle.material_override = mat
	_sanctuary_circle.position = pos
	main.add_child(_sanctuary_circle)
	_sanctuary_light = OmniLight3D.new()
	_sanctuary_light.light_color = Color(1.0, 0.55, 0.2)
	_sanctuary_light.light_energy = 2.0
	_sanctuary_light.omni_range = 6.0
	_sanctuary_light.position = pos + Vector3(0, 0.2, 0)
	main.add_child(_sanctuary_light)
	if _is_auth():
		_spawner_rate_scale_saved = spawner.rate_scale
		spawner.rate_scale *= 1.4


func _tick_sanctuary(delta: float) -> void:
	var pos: Vector3 = event_data["pos"]
	var d: Vector3 = player.global_position - pos
	if Vector2(d.x, d.z).length() <= 4.0 and absf(d.y) < 2.0:
		_sanctuary_capture_time += delta
		if _sanctuary_capture_time >= 8.0:
			_event_success = true
			_end_event(true)
			return
	_update_hint()


func _end_sanctuary(success: bool) -> void:
	if _sanctuary_circle and is_instance_valid(_sanctuary_circle):
		_sanctuary_circle.queue_free()
	if _sanctuary_light and is_instance_valid(_sanctuary_light):
		_sanctuary_light.queue_free()
	if success:
		main.offer_bonus_upgrade("gold")


# ---------- événement : eclipse ----------

func _start_eclipse() -> void:
	if _is_auth():
		_spawner_rate_scale_saved = spawner.rate_scale
		spawner.rate_scale *= 2.0
	_player_xp_mult_saved = player.xp_mult
	player.xp_mult *= 2.0
	# Voile sombre
	_eclipse_overlay = ColorRect.new()
	_eclipse_overlay.color = Color(0, 0, 0, 0.35)
	_eclipse_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_eclipse_overlay)
	_eclipse_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _tick_eclipse(_delta: float) -> void:
	pass


func _end_eclipse(_success: bool) -> void:
	if _eclipse_overlay and is_instance_valid(_eclipse_overlay):
		_eclipse_overlay.queue_free()
	_eclipse_overlay = null


# ---------- événement : altar ----------

func _start_altar() -> void:
	var pos: Vector3 = event_data["pos"]
	_altar_accepted = false
	# Pilier
	_altar_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.5, 1.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.1, 0.3)
	mat.roughness = 0.6
	_altar_mesh.mesh = box
	_altar_mesh.material_override = mat
	_altar_mesh.position = pos + Vector3(0, 0.75, 0)
	main.add_child(_altar_mesh)
	# Flamme violette
	var flame := MeshInstance3D.new()
	var flame_mesh := SphereMesh.new()
	flame_mesh.radius = 0.4
	flame_mesh.height = 0.9
	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color(0.8, 0.3, 1.0)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(0.8, 0.3, 1.0)
	flame_mat.emission_energy_multiplier = 4.0
	flame.mesh = flame_mesh
	flame.material_override = flame_mat
	flame.position = Vector3(0, 0.95, 0)
	_altar_mesh.add_child(flame)  # disparaît avec l'autel
	_altar_light = OmniLight3D.new()
	_altar_light.light_color = Color(0.8, 0.3, 1.0)
	_altar_light.light_energy = 2.5
	_altar_light.omni_range = 6.0
	_altar_light.position = pos + Vector3(0, 1.8, 0)
	main.add_child(_altar_light)


func _tick_altar(delta: float) -> void:
	if _altar_accepted:
		return
	var pos: Vector3 = event_data["pos"]
	var d: Vector3 = player.global_position - pos
	if Vector2(d.x, d.z).length() <= 2.0:
		_altar_accepted = true
		# Appliquer le pacte
		_player_damage_mult_saved = player.damage_taken_mult
		player.damage_taken_mult *= 1.3
		_boss_defeated_connected = true
		zones.boss_defeated.connect(_restore_damage_mult, CONNECT_ONE_SHOT)
		main._next_diamond = true
		hud.show_toast("Pacte scellé : +30 % de dégâts subis jusqu'au gardien. Ta prochaine bénédiction sera un diamant.")
		_end_event(true)


func _restore_damage_mult(_zone: int) -> void:
	player.damage_taken_mult = _player_damage_mult_saved
	_player_damage_mult_saved = 1.0
	_boss_defeated_connected = false


func _end_altar(_success: bool) -> void:
	if _altar_mesh and is_instance_valid(_altar_mesh):
		_altar_mesh.queue_free()
	if _altar_light and is_instance_valid(_altar_light):
		_altar_light.queue_free()
	# Note : le pacte reste actif si accepté, jusqu'à boss_defeated.
	# On ne restaure pas ici, car _end_event s'en charge sauf si boss_defeated est connecté.


# ---------- événement : golden_souls ----------

func _start_golden_souls() -> void:
	var pos: Vector3 = event_data["pos"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(event_data["seed"])
	for i in 20:
		var angle := rng.randf() * TAU
		var radius := rng.randf_range(0.0, 25.0)
		var gem_pos := pos + Vector3(cos(angle), 0.0, sin(angle)) * radius
		gem_pos = Terrain.on_ground(gem_pos)
		var gem := GEM_SCENE.instantiate()
		gem.value = 5
		gem.tint_color = Color(1.0, 0.85, 0.2)
		gem.tinted = true
		gem.position = gem_pos
		main.add_child(gem)
		_golden_gems.append(gem)


func _tick_golden_souls(_delta: float) -> void:
	pass


func _end_golden_souls(_success: bool) -> void:
	# Les gemmes restantes sont libérées dans _cleanup_event_misc
	pass


# ---------- fin d'événement à distance ----------

func end_event_remote(id: String, success: bool, death_pos: Vector3) -> void:
	if current_event_id != id or not event_active:
		return
	if id == "elite":
		event_data["death_pos"] = death_pos
	# Pour les événements dont l'issue est décidée par l'hôte, on applique ici.
	_end_event(success)


func _update_hint() -> void:
	var remaining := maxf(event_duration - event_elapsed, 0.0)
	var text := "%s  ·  %.0f s" % [_event_name(current_event_id), remaining]
	if current_event_id == "sanctuary":
		var pct := int(_sanctuary_capture_time / 8.0 * 100.0)
		text = "Sanctuaire : %d %%" % pct
	hud.set_zone_hint(text)
	# Suivi détaillé : consigne et jauge (temps restant, ou capture du sanctuaire).
	if hud.has_method("update_event"):
		var info := {}
		for ev in EVENTS:
			if ev.id == current_event_id:
				info = ev
		var progress := remaining / maxf(event_duration, 0.01)
		var right := "%d s" % ceili(remaining)
		var color := Color(0.92, 0.76, 0.45)
		match current_event_id:
			"sanctuary":
				progress = clampf(_sanctuary_capture_time / 8.0, 0.0, 1.0)
				right = "%d %%  ·  %d s" % [int(progress * 100.0), ceili(remaining)]
				color = Color(0.55, 0.85, 1.0)
			"eclipse":
				color = Color(0.75, 0.5, 1.0)
			"altar":
				color = Color(1.0, 0.4, 0.3)
		hud.update_event(info.get("name", current_event_id), info.get("desc", ""), progress, right, color)


func _event_name(id: String) -> String:
	for ev in EVENTS:
		if ev.id == id:
			return ev.name
	return id


## Annule un événement qui n'a pas pu démarrer (rien n'a été annoncé aux invités).
func _cancel_start() -> void:
	event_active = false
	current_event_id = ""
	zones.event_hint_override = false
