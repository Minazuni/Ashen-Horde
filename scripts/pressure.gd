extends Node
## Pression de fin de partie : ennemis plus coriaces avec le temps, dangers qui
## forcent le mouvement, siège quand le joueur campe, et explosions à la mort.
## Toute la logique tourne chez l'hôte (ou en solo) uniquement.

const Hazards := preload("res://scripts/hazards.gd")

## Début de l'adaptation de robustesse (secondes de partie).
const ADAPT_START := 180.0
## Durée de vie cible des ennemis (secondes) pour l'adaptation.
const TARGET_LIFE := 3.5
## Nombre d'échantillons de durées de vie gardés.
const MAX_SAMPLES := 40
## Rayon autour du point d'ancrage pour rester en siège (mètres).
const SIEGE_RADIUS := 7.0
## Pas de siège avant ce temps de partie (secondes).
const SIEGE_START := 120.0

var spawner: Node
var toughness := 1.0
var danger := 0.0
var siege := 0.0

var _lifetimes := PackedFloat32Array()
var _adapt_timer := 0.0
var _measure_timer := 0.0
var _danger_timer := 1.0
var _trace_timer := 0.0
var _trace := false
## Seau de jetons pour les explosions à la mort (au plus 3 par seconde).
var _death_tokens := 3.0
## Données par héros (clé = instance id).
var _hero_data := {}


func _ready() -> void:
	if Net.is_client():
		return
	_trace = "--pressure-trace" in OS.get_cmdline_user_args()


func _physics_process(delta: float) -> void:
	if Net.is_client():
		return
	var elapsed: float = spawner.run_time()

	# Seau de jetons : se remplit de 3 jetons/s, max 3.
	_death_tokens = minf(3.0, _death_tokens + 3.0 * delta)

	# Adaptation toutes les 3 s.
	_adapt_timer += delta
	if _adapt_timer >= 3.0:
		_adapt_timer = 0.0
		_adapt_toughness(elapsed)

	# Mesure des héros et mise à jour du siège toutes les 0.5 s.
	_measure_timer += delta
	if _measure_timer >= 0.5:
		_measure_timer = 0.0
		_measure_heroes()
		_update_siege(elapsed)

	# Directeur de dangers.
	danger = clampf((elapsed - 240.0) / 600.0, 0.0, 1.0)
	if elapsed >= 240.0:
		_danger_timer -= delta
		if _danger_timer <= 0.0:
			_spawn_danger()
			_danger_timer = lerpf(14.0, 6.0, danger) * randf_range(0.8, 1.2)

	# Traçage éventuel.
	if _trace:
		_trace_timer += delta
		if _trace_timer >= 5.0:
			_trace_timer = 0.0
			print(debug_line())


## Enregistre la mort d'un ennemi pour l'adaptation et les explosions.
func record_death(enemy: Node3D) -> void:
	if enemy.is_in_group("bosses") or enemy.get("behavior") == "exploder":
		return
	var born: float = enemy.get_meta("born", 0.0)
	var life := maxf(spawner.elapsed - born - 0.9, 0.0)
	_lifetimes.append(life)
	if _lifetimes.size() > MAX_SAMPLES:
		_lifetimes.remove_at(0)

	# Explosion à la mort (hôte uniquement).
	var elapsed: float = spawner.run_time()
	if elapsed >= 360.0 and _death_tokens >= 1.0:
		var danger_local := clampf((elapsed - 240.0) / 600.0, 0.0, 1.0)
		var chance := minf(0.06 + 0.04 * danger_local, 0.10)
		if randf() < chance:
			_death_tokens -= 1.0
			Hazards.zone_pct(get_tree(), enemy.global_position, 2.2, 0.9, 0.10, enemy.get("eye_color"))


## Robustesse maximale selon le niveau du héros le plus haut (niveau 39 : x10,6).
func max_toughness() -> float:
	var highest := 0
	for h in get_tree().get_nodes_in_group("heroes"):
		highest = maxi(highest, int(h.get("level")))
	return 1.0 + 0.4 * maxi(0, highest - 15)


func _adapt_toughness(elapsed: float) -> void:
	if elapsed < ADAPT_START or _lifetimes.size() < 15:
		return
	# Médiane nulle : les ennemis meurent en sortant de terre (0.2 s au moins pour le calcul).
	var m := _median()
	var f := pow(TARGET_LIFE / maxf(m, 0.2), 0.25)
	f = clampf(f, 0.93, 1.2)
	toughness *= f
	toughness = clampf(toughness, 1.0, max_toughness())


func _median() -> float:
	if _lifetimes.size() < 15:
		return -1.0
	var arr := _lifetimes.duplicate()
	arr.sort()
	var mid := arr.size() / 2
	if arr.size() % 2 == 0:
		return (arr[mid - 1] + arr[mid]) * 0.5
	return arr[mid]


## Mesure la position des héros toutes les 0.5 s pour estimer leur vitesse.
func _measure_heroes() -> void:
	var heroes := get_tree().get_nodes_in_group("heroes")
	var seen := {}
	for h in heroes:
		if h.get("is_dead"):
			continue
		var id := h.get_instance_id()
		seen[id] = true
		if not _hero_data.has(id):
			_hero_data[id] = {
				"node": h,
				"pos": h.global_position,
				"last_pos": h.global_position,
				"vel": Vector3.ZERO,
				"anchor": h.global_position,
				"camp_time": 0.0,
				"siege": 0.0,
				"prev_siege": 0.0,
				"ring_timer": 4.0,
				"rain_timer": 5.0,
			}
		var pos: Vector3 = h.global_position
		var last_pos: Vector3 = _hero_data[id]["last_pos"]
		var vel := (pos - last_pos) / 0.5
		vel.y = 0.0
		_hero_data[id]["pos"] = pos
		_hero_data[id]["last_pos"] = pos
		_hero_data[id]["vel"] = vel
	# Retire les héros partis.
	for id in _hero_data.keys():
		if not seen.has(id):
			_hero_data.erase(id)


## Met à jour le siège de chaque héros et déclenche les anneaux et pluies.
func _update_siege(elapsed: float) -> void:
	var max_siege := 0.0
	if elapsed < SIEGE_START:
		siege = 0.0
		for d in _hero_data.values():
			d["anchor"] = d["pos"]
			d["camp_time"] = 0.0
		return
	for id in _hero_data.keys():
		var data: Dictionary = _hero_data[id]
		var hero_node: Node3D = data["node"]
		if not is_instance_valid(hero_node) or hero_node.get("is_dead"):
			continue
		var pos: Vector3 = data["pos"]
		var anchor: Vector3 = data["anchor"]
		var dist := Vector2(pos.x - anchor.x, pos.z - anchor.z).length()
		if dist <= SIEGE_RADIUS:
			data["camp_time"] += 0.5
		else:
			data["anchor"] = pos
			data["camp_time"] = 0.0
		var new_siege := clampf((float(data["camp_time"]) - 8.0) / 20.0, 0.0, 1.0)
		var prev: float = data["prev_siege"]
		data["siege"] = new_siege
		if prev <= 0.0 and new_siege > 0.0 and hero_node.is_in_group("player"):
			var hud := spawner.get_parent().get_node_or_null("HUD")
			if hud:
				hud.show_toast("La horde se resserre : bouge !")
		data["prev_siege"] = new_siege
		max_siege = maxf(max_siege, new_siege)

		# Anneau serré toutes les 4 s si siege >= 0.3.
		if new_siege >= 0.3:
			data["ring_timer"] -= 0.5
			if data["ring_timer"] <= 0.0:
				data["ring_timer"] = 4.0
				_spawn_ring(hero_node, new_siege)
		else:
			data["ring_timer"] = 4.0

		# Pluie de cendres toutes les 5 s si siege >= 1.0.
		if new_siege >= 1.0:
			data["rain_timer"] -= 0.5
			if data["rain_timer"] <= 0.0:
				data["rain_timer"] = 5.0
				_spawn_ash_rain(hero_node)
		else:
			data["rain_timer"] = 5.0

	siege = max_siege


func _spawn_ring(hero: Node3D, siege_val: float) -> void:
	var count := int(6 + 6 * siege_val)
	for i in count:
		if get_tree().get_node_count_in_group("enemies") >= spawner.max_enemies + 20:
			break
		var angle := TAU * i / count + randf_range(-0.2, 0.2)
		var pos := hero.global_position + Vector3(cos(angle), 0.0, sin(angle)) * 9.0
		spawner.spawn_at(pos)


## Motif a : pluie de cendres.
func _spawn_ash_rain(hero: Node3D) -> void:
	var pos := hero.global_position
	var vel: Vector3 = _hero_data.get(hero.get_instance_id(), {}).get("vel", Vector3.ZERO)
	var predicted: Vector3 = pos + vel * 1.0
	var positions := [pos, predicted]
	var count := 5 + randi() % 4
	for i in range(2, count):
		var offset := Vector3(randf_range(-7.0, 7.0), 0.0, randf_range(-7.0, 7.0))
		positions.append(predicted + offset)
	for i in positions.size():
		var wait := 1.1 + 0.12 * i
		Hazards.zone_pct(get_tree(), positions[i], 2.6, wait, 0.18, Color(1.0, 0.45, 0.15))


## Motif b : marais.
func _spawn_marsh(hero: Node3D) -> void:
	Hazards.pool(get_tree(), hero.global_position, 3.5, 9.0, 0.08, Color(0.35, 0.9, 0.25))
	for i in 2:
		var angle := randf() * TAU
		var dist := randf_range(5.0, 9.0)
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * dist
		Hazards.pool(get_tree(), hero.global_position + offset, 3.5, 9.0, 0.08, Color(0.35, 0.9, 0.25))


## Motif c : effondrement.
func _spawn_collapse(hero: Node3D) -> void:
	Hazards.zone_pct(get_tree(), hero.global_position, 5.5, 1.8, 0.3, Color(0.75, 0.35, 1.0))


func _spawn_danger() -> void:
	var heroes := get_tree().get_nodes_in_group("heroes").filter(func(h): return not h.get("is_dead"))
	if heroes.is_empty():
		return
	var hero: Node3D = heroes[randi() % heroes.size()]
	var roll := randi() % 3
	match roll:
		0:
			_spawn_ash_rain(hero)
		1:
			_spawn_marsh(hero)
		2:
			_spawn_collapse(hero)


func debug_line() -> String:
	var life := _median() if _lifetimes.size() >= 15 else -1.0
	return "PRESSURE toughness=%.2f max=%.2f life=%.2f danger=%.2f siege=%.2f" % [
		toughness, max_toughness(), life, danger, siege
	]
