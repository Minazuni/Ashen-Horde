extends Node3D
const Terrain := preload("res://scripts/terrain.gd")
const Braises := preload("res://scripts/braises.gd")
const Pressure := preload("res://scripts/pressure.gd")
const HordeSystem := preload("res://scripts/horde_system.gd")
## Fait apparaître des ennemis en cercle autour du joueur.
## Le rythme et la taille des vagues augmentent avec le temps ; la zone en cours
## multiplie la vie, la vitesse, les dégâts, le rythme et l'XP des ennemis.

signal enemy_killed(kind: String)
## Hôte en multijoueur : chaque ennemi créé est annoncé aux invités.
signal enemy_spawned(enemy: Node3D)

@export var enemy_scene: PackedScene
@export var spawn_radius := 22.0
@export var arena_half_size := 88.0
@export var base_interval := 1.0
@export var min_interval := 0.2
## Plafond d'ennemis en vie en même temps en pleine partie, selon la qualité graphique
## (Basse, Moyenne, Haute, Ultra). Les morts-vivants sont dessinés par le GPU
## (enemy_renderer.gd) : ce sont surtout leur déplacement et le réseau qui coûtent.
const ENEMY_CAPS := [50, 70, 90, 110]
## Le plafond grandit avec la durée de la partie (pas celle de la zone, remise à zéro
## à chaque portail) : CAP_START de sa valeur au début, CAP_END au bout de CAP_RAMP
## secondes, puis + CAP_LATE_GAIN toutes les CAP_LATE_STEP secondes jusqu'à CAP_LATE_MAX.
## Chaque joueur en plus l'augmente de CAP_PER_PLAYER.
const CAP_START := 0.55
const CAP_END := 1.3
const CAP_RAMP := 600.0
const CAP_LATE_GAIN := 0.5
const CAP_LATE_STEP := 600.0
const CAP_LATE_MAX := 2.0
const CAP_PER_PLAYER := 0.2
## Plafond absolu (joueurs compris) pour protéger les performances.
const HARD_CAP := 180
## Plafond de référence pour lequel l'équilibrage a été fait. Sous ce plafond, chaque
## ennemi vaut plus (vie gagnée avec le temps, XP, dégâts) : la partie reste aussi dure
## et on monte de niveau aussi vite, avec moins de monde à l'écran.
const REFERENCE_CAP := 110
## Apparitions par image physique, au plus (en nombre et en temps) : une vague de
## 60 ennemis créés d'un coup faisait une saccade de 15 ms.
const SPAWN_BUDGET := 3
const SPAWN_BUDGET_MS := 1.5
## Vie gagnée avec le temps : +1 toutes les HP_STEP s, multipliée par
## (1 + temps / HP_ACCEL) : les ennemis deviennent de plus en plus coriaces.
const HP_STEP := 45.0
const HP_ACCEL := 600.0
var _cap := 60
var _quality := 3
## Faux dès qu'un test impose son plafond (max_enemies = …).
var auto_cap := true
var max_enemies: int:
	get:
		return _cap
	set(v):
		_cap = v
		auto_cap = false
		_trim_spawn_queue()
## REFERENCE_CAP / max_enemies (1 = aucune compensation).
var density := 1.0
## Les ennemis plus loin que ça du joueur sont replacés autour de lui.
@export var recycle_distance := 42.0

var elapsed := 0.0
var hp_mult := 1.0
var speed_mult := 1.0
var rate_mult := 1.0
var xp_mult := 1.0
var damage_mult := 1.0
## Ralentit les vagues (pendant le combat contre un gardien, par exemple).
var rate_scale := 1.0
## Couleur des yeux des morts-vivants (suit la zone).
var eye_color := Color(1.0, 0.15, 0.05)
## Liseré des silhouettes de la carte (maps.gd, enemy_rim).
var rim_color := Color(0, 0, 0, 0)
## Teinte des os sur la carte en cours (transparente : aucune).
var map_tint := Color(0, 0, 0, 0)
## Ennemis de la carte en cours : [[type, poids], …] (voir KINDS et maps.gd).
var roster: Array = [["minion", 60], ["rogue", 25], ["warrior", 15]]

## Types d'ennemis. v : modèle (enemy.gd, VARIANTS) ; beh : comportement ;
## hp, speed, dmg, xp : multiplicateurs ; scale : taille ; tint : teinte du corps ;
## nh / hh : hauteur des chiffres de dégâts / de la zone de contact ; kb : part du recul subi.
const KINDS := {
	"minion": {"v": "minion", "res": {"fire": -0.25, "poison": 0.25}},
	"rogue": {"v": "rogue", "speed": 1.3, "res": {"fire": -0.25, "poison": 0.25}},
	"warrior": {"v": "warrior", "hp": 2.5, "speed": 0.75, "dmg": 1.5, "xp": 3, "nh": 2.2, "hh": 1.4,
		"res": {"poison": 0.25}},
	"drowned": {"v": "minion", "c": "drowned", "hp": 1.8, "speed": 0.85, "xp": 1.5,
		"res": {"ice": -0.5, "fire": 0.5}},
	"mage": {"v": "mage", "beh": "ranged", "hp": 1.4, "speed": 0.9, "xp": 2,
		"res": {"ice": 0.25, "poison": 0.25, "chaos": 0.25}},
	"charger": {"v": "rogue", "beh": "charger", "hp": 1.6, "speed": 1.05, "xp": 2,
		"tint": Color(1.0, 0.62, 0.55), "res": {"fire": -0.25, "poison": 0.25}},
	"brute": {"v": "warrior", "hp": 5.0, "speed": 0.6, "dmg": 2.2, "xp": 6, "scale": 1.3, "nh": 2.8, "hh": 1.7,
		"kb": 0.4, "tint": Color(0.75, 0.7, 0.65), "res": {"poison": 0.25}},
	"exploder": {"v": "minion", "beh": "exploder", "hp": 0.8, "speed": 1.5, "xp": 1, "scale": 0.85,
		"tint": Color(1.0, 0.6, 0.35), "res": {"ice": -0.25, "fire": 0.5}},
	"blinker": {"v": "rogue", "beh": "blinker", "hp": 1.5, "xp": 2, "tint": Color(0.72, 0.62, 1.0),
		"res": {"poison": 0.25, "chaos": 0.5}},
	# Créatures propres aux cartes (c : modèle de creatures.gd, v : squelette de secours).
	# Cimetière : goule (rapide), fossoyeur (colosse), chauve-souris (fond sur le joueur).
	"ghoul": {"v": "minion", "c": "ghoul", "hp": 1.3, "speed": 1.15, "xp": 1.5,
		"res": {"fire": -0.25, "poison": 0.5}},
	"gravedigger": {"v": "warrior", "c": "gravedigger", "hp": 4.5, "speed": 0.6, "dmg": 2.0, "xp": 5, "nh": 2.6,
		"hh": 1.6, "kb": 0.4, "res": {"poison": 0.25}},
	"plague_bat": {"v": "rogue", "c": "plague_bat", "beh": "charger", "hp": 0.9, "speed": 1.2, "xp": 1.5,
		"nh": 2.0, "res": {"ice": -0.25, "fire": -0.5, "poison": 0.5}},
	# Crypte : noyé (plus haut), sangsue (fonce), crabe d'os (vif).
	"leech": {"v": "rogue", "c": "leech", "beh": "charger", "hp": 1.5, "speed": 1.0, "xp": 2, "nh": 1.2,
		"hh": 1.0, "res": {"ice": -0.25, "fire": 0.25, "poison": 0.5}},
	"bone_crab": {"v": "minion", "c": "bone_crab", "hp": 1.2, "speed": 1.3, "xp": 1.5, "nh": 1.4, "hh": 1.0,
		"res": {"ice": 0.25, "poison": 0.25}},
	# Bastion : chevalier maudit, molosse infernal (fonce), diablotin (explose).
	"cursed_knight": {"v": "warrior", "c": "cursed_knight", "hp": 2.8, "speed": 0.8, "dmg": 1.6, "xp": 3, "nh": 2.3,
		"hh": 1.4, "res": {"fire": 0.25, "poison": 0.25, "chaos": 0.25}},
	"hellhound": {"v": "rogue", "c": "hellhound", "beh": "charger", "hp": 1.6, "speed": 1.15, "xp": 2,
		"nh": 1.6, "res": {"ice": -0.5, "fire": 0.5}},
	"fire_imp": {"v": "minion", "c": "fire_imp", "beh": "exploder", "hp": 0.8, "speed": 1.5, "xp": 1,
		"nh": 1.4, "res": {"ice": -0.5, "fire": 0.75, "chaos": 0.25}},
	# Abîme : horreur à tentacules (colosse), œil flottant (tire), araignée du vide (se téléporte).
	"tentacle_horror": {"v": "warrior", "c": "tentacle_horror", "hp": 5.0, "speed": 0.55, "dmg": 2.2, "xp": 6,
		"nh": 2.5, "hh": 1.6, "kb": 0.4, "res": {"fire": -0.25, "poison": 0.25, "chaos": 0.5}},
	"floating_eye": {"v": "mage", "c": "floating_eye", "beh": "ranged", "hp": 1.2, "speed": 0.9, "xp": 2,
		"nh": 2.0, "res": {"fire": -0.25, "chaos": 0.5}},
	"void_spider": {"v": "rogue", "c": "void_spider", "beh": "blinker", "hp": 1.5, "xp": 2, "nh": 1.4,
		"hh": 1.0, "res": {"ice": -0.25, "fire": -0.25, "poison": 0.5, "chaos": 0.5}},
	# Ossuaire : scarabées (essaim), momie (endurante), scorpion d'os (fonce).
	"scarab": {"v": "minion", "c": "scarab", "hp": 0.8, "speed": 1.4, "xp": 1, "nh": 1.3, "hh": 1.0,
		"res": {"ice": -0.25, "fire": 0.25, "poison": 0.25}},
	"mummy": {"v": "minion", "c": "mummy", "hp": 2.2, "speed": 0.8, "dmg": 1.3, "xp": 2.5, "nh": 2.1,
		"res": {"fire": -0.5, "poison": 0.5}},
	"bone_scorpion": {"v": "rogue", "c": "bone_scorpion", "beh": "charger", "hp": 1.8, "speed": 1.05, "xp": 2, "nh": 1.5,
		"hh": 1.0, "res": {"ice": -0.25, "fire": 0.25, "poison": 0.5}},
	# Col enneigé : loup de givre (fonce), golem de glace (colosse), spectre du givre (tire).
	"frost_wolf": {"v": "rogue", "c": "frost_wolf", "beh": "charger", "hp": 1.6, "speed": 1.15, "xp": 2,
		"nh": 1.7, "res": {"ice": 0.5, "fire": -0.5}},
	"ice_golem": {"v": "warrior", "c": "ice_golem", "hp": 5.5, "speed": 0.55, "dmg": 2.3, "xp": 6, "nh": 2.8,
		"hh": 1.7, "kb": 0.3, "res": {"ice": 0.75, "fire": -0.5, "poison": 0.5}},
	"frost_wraith": {"v": "mage", "c": "frost_wraith", "beh": "ranged", "hp": 1.4, "speed": 0.9, "xp": 2,
		"nh": 2.2, "res": {"ice": 0.5, "fire": -0.25, "poison": 0.5, "chaos": 0.25}},
}

var _timer := 0.2
var _recycle_timer := 1.0
var _status_timer := 0.0
var _spawn_queue: Array[Dictionary] = []
## Grille (cases de CELL m) des ennemis, reconstruite à chaque image physique.
var _grid := {}
const CELL := 2.0
## Par case : nombre d'ennemis (x) et sommes XZ (y,z), pour le calcul de masse.
var _cell_stats: Dictionary = {}
## Direction partagée de la case vers le héros le plus proche, une fois par tick.
var _cell_dirs: Dictionary = {}
## Portée des poussées entre cases voisines (1,5 case).
const CROWD_NEIGHBOR_RANGE := CELL * 1.5
const CROWD_OWN_WEIGHT := 0.9
const CROWD_NEIGHBOR_WEIGHT := 0.5
## Norme maximale de la poussée, en multiples du rayon d'espacement.
const CROWD_MAX_PUSH := 2.0
var _player: Node3D
var pressure: Node
## Système de horde (déplacement central) ; null si non initialisé.
var horde: Node3D


func _ready() -> void:
	add_to_group("spawner")
	apply_quality(GameData.graphics_quality())
	_player = get_tree().get_first_node_in_group("player")
	pressure = Pressure.new()
	pressure.name = "Pressure"
	pressure.spawner = self
	add_child(pressure)
	horde = HordeSystem.new()
	horde.name = "Horde"
	add_child(horde)


## Nombre d'ennemis à l'écran selon la qualité graphique (changeable en partie).
func apply_quality(q: int) -> void:
	_quality = q
	density = float(REFERENCE_CAP) / ENEMY_CAPS[q]
	_update_cap()


## Plafond du moment : qualité graphique, temps écoulé et nombre de joueurs.
func _update_cap() -> void:
	if not auto_cap:
		return
	var rt := run_time()
	# Montée lente au début (courbe au carré : 5 min = 74 %, 10 min = 130 %).
	var ramp := minf(rt / CAP_RAMP, 1.0)
	var t := CAP_START + (CAP_END - CAP_START) * ramp * ramp
	if rt > CAP_RAMP:
		t = minf(t + CAP_LATE_GAIN * (rt - CAP_RAMP) / CAP_LATE_STEP, CAP_LATE_MAX)
	var players := 1.0 + CAP_PER_PLAYER * (Net.player_count() - 1)
	_cap = roundi(minf(ENEMY_CAPS[_quality] * t * players, HARD_CAP))
	_trim_spawn_queue()


## Durée de la partie en secondes (horloge de main.gd ; `elapsed` est celle de la zone).
func run_time() -> float:
	var main := get_parent()
	if main and main.get("elapsed") != null:
		return maxf(float(main.get("elapsed")), elapsed)
	return elapsed


## Vie gagnée avec le temps (avant les multiplicateurs de zone).
func hp_bonus() -> float:
	return floorf(elapsed / HP_STEP) * (1.0 + elapsed / HP_ACCEL)


## Applique les multiplicateurs d'une zone (voir zone_manager.gd).
func set_zone(hp: float, speed: float, rate: float, xp: float, damage: float) -> void:
	# Multijoueur : plus de monde et plus coriace pour chaque joueur en plus.
	var extra := Net.player_count() - 1
	hp *= 1.0 + 0.5 * extra
	rate *= 1.0 + 0.35 * extra
	# Braises et corruption.
	hp *= Braises.hp_mult(GameData.run_braises, GameData.run_corruption)
	speed *= Braises.speed_mult(GameData.run_braises)
	damage *= Braises.damage_mult(GameData.run_braises, GameData.run_corruption)
	hp_mult = hp
	speed_mult = speed
	rate_mult = rate
	xp_mult = xp
	damage_mult = damage


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"spawner", prof_t)


func _physics_step(delta: float) -> void:
	if Net.is_client():
		return  # l'hôte fait apparaître les ennemis
	# La grille de masse est reconstruite par le horde_system si celui-ci a des ennemis.
	var pt := 0
	if not (horde and horde.has_active_enemies()):
		pt = Prof.t()
		_rebuild_grid()
		Prof.add(&"spawner_grille", pt)
		pt = Prof.t()
		_update_cell_dirs()
		Prof.add(&"spawner_cells", pt)
	elapsed += delta
	_status_timer -= delta
	if _status_timer <= 0.0:
		_status_timer = 0.25
		pt = Prof.t()
		_tick_statuses(0.25)
		Prof.add(&"spawner_etats", pt)
	_timer -= delta
	_recycle_timer -= delta
	if _recycle_timer <= 0.0 and is_instance_valid(_player):
		_recycle_timer = 1.0
		_update_cap()
		pt = Prof.t()
		_recycle_stragglers()
		Prof.add(&"spawner_recyclage", pt)
	if _timer <= 0.0 and is_instance_valid(_player) and enemy_scene != null:
		_timer = maxf(min_interval, base_interval - elapsed * 0.012) / (rate_mult * rate_scale * (1.0 + 2.0 * pressure.siege))
		var count := 2 + int(elapsed / 20.0) + int(pressure.siege * 4.0)
		_trim_spawn_queue()
		var max_add: int = max_enemies - get_tree().get_node_count_in_group("enemies") - _spawn_queue.size()
		if max_add > 0:
			for i in mini(count, max_add):
				var angle := randf() * TAU
				var pos: Vector3 = _spawn_center() + Vector3(cos(angle), 0.0, sin(angle)) * spawn_radius
				_spawn_queue.append({"pos": pos, "kind": ""})

	pt = Prof.t()
	_process_spawn_queue()
	Prof.add(&"spawner_file", pt)


## Fait apparaître un ennemi à cet endroit (ramené dans l'arène).
func spawn_at(pos: Vector3, kind := "") -> Node3D:
	var pt := Prof.t()
	var enemy := enemy_scene.instantiate()
	Prof.add(&"spawner_instanciation", pt)
	pt = Prof.t()
	enemy.set_meta("born", elapsed)
	var bonus := hp_bonus()
	var xp_k := apply_kind(enemy, kind if kind != "" else _roll_kind())
	enemy.eye_color = eye_color
	enemy.rim_color = rim_color
	# Les ennemis du début restent à 1 PV (tués d'un coup) : seule la vie gagnée avec
	# le temps est augmentée par la compensation.
	enemy.max_health = (enemy.max_health + bonus * density) * hp_mult
	enemy.move_speed *= speed_mult
	enemy.contact_damage *= damage_mult * (1.0 + (density - 1.0) * 0.5)
	if pressure != null:
		enemy.max_health *= pressure.toughness
		enemy.contact_damage *= 1.0 + (pressure.toughness - 1.0) * 0.25
	# XP multipliée par la compensation, arrondie au hasard (1,4 = 1 ou 2, 2 en moyenne
	# 4 fois sur 10) : le rythme des niveaux reste le même en moyenne.
	# L'XP ne grossit plus avec le temps (seulement avec la zone) : on tue déjà de plus
	# en plus d'ennemis, la montée de niveau s'emballait.
	var xp: float = enemy.xp_value * xp_k * xp_mult * density
	enemy.xp_value = maxi(1, int(xp) + (1 if randf() < xp - int(xp) else 0))
	# Élite : un ennemi sur 30 (si la Braise est allumée), sauf si un type précis
	# a été imposé (test automatique) ; on n'augmente pas le nombre d'ennemis.
	if kind == "" and randf() < Braises.elite_chance(GameData.run_braises):
		enemy.set_meta("elite", true)
		enemy.max_health *= 3.0
		enemy.contact_damage *= 1.3
		enemy.xp_value *= 3
	pos.x = clampf(pos.x, -arena_half_size, arena_half_size)
	pos.z = clampf(pos.z, -arena_half_size, arena_half_size)
	pos.y = Terrain.height(pos.x, pos.z) + 1.0
	add_child(enemy)
	enemy.global_position = pos
	enemy.died.connect(func(_e: Node3D) -> void:
		enemy_killed.emit(enemy.kind)
		pressure.record_death(enemy))
	enemy_spawned.emit(enemy)
	Prof.add(&"spawner_ajout", pt)
	return enemy


## Les ennemis semés loin derrière occupent le plafond sans rien faire :
## on les replace sur le cercle d'apparition, devant le joueur de préférence.
func _recycle_stragglers() -> void:
	var max_d := recycle_distance * recycle_distance
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.is_in_group("bosses"):
			continue
		var near: Node3D = enemy.nearest_hero(enemy.global_position) if Net.active else _player
		if near == null:
			continue
		if enemy.global_position.distance_squared_to(near.global_position) > max_d:
			var angle := randf() * TAU
			var pos := _spawn_center() + Vector3(cos(angle), 0.0, sin(angle)) * spawn_radius
			pos.x = clampf(pos.x, -arena_half_size, arena_half_size)
			pos.z = clampf(pos.z, -arena_half_size, arena_half_size)
			pos.y = Terrain.height(pos.x, pos.z) + 1.0
			enemy.global_position = pos
			enemy.reset_physics_interpolation()


## Apparitions en attente : jamais plus que la place restante sous le plafond.
func _trim_spawn_queue() -> void:
	if _spawn_queue.is_empty() or not is_inside_tree():
		return
	var allowed: int = max_enemies - get_tree().get_node_count_in_group("enemies")
	if allowed < 0:
		allowed = 0
	while _spawn_queue.size() > allowed:
		_spawn_queue.pop_back()


## Vagues étalées : au plus SPAWN_BUDGET ennemis et SPAWN_BUDGET_MS par image physique.
func _process_spawn_queue() -> void:
	if _spawn_queue.is_empty():
		return
	var start_usec := Time.get_ticks_usec()
	var budget_usec := int(SPAWN_BUDGET_MS * 1000.0)
	var spawned := 0
	while not _spawn_queue.is_empty() and spawned < SPAWN_BUDGET:
		var elapsed_usec := Time.get_ticks_usec() - start_usec
		if elapsed_usec >= budget_usec:
			break
		var req: Dictionary = _spawn_queue.pop_front()
		spawn_at(req.pos, req.kind)
		spawned += 1


func _tick_statuses(delta: float) -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or enemy.health <= 0.0:
			continue
		var tick_damage := 0.0
		# Brûlure : 60 % des dégâts du coup sur 3 s.
		if enemy.status_burn_time > 0.0:
			enemy.status_burn_time -= delta
			tick_damage += enemy.status_burn_dps * delta
			if enemy.status_burn_time <= 0.0:
				enemy.status_burn_time = 0.0
				enemy.status_burn_dps = 0.0
		# Poison : chaque charge fait 4 % des dégâts du coup par seconde.
		if enemy.status_poison_time > 0.0:
			enemy.status_poison_time -= delta
			tick_damage += enemy.status_poison_dps * delta
			if enemy.status_poison_time <= 0.0:
				enemy.status_poison_time = 0.0
				enemy.status_poison_dps = 0.0
				enemy.status_poison_charges = 0
		# Gel : immunité après gel, et ralentissement des charges.
		if enemy.status_freeze_immune > 0.0:
			enemy.status_freeze_immune -= delta
		if enemy.status_frost > 0:
			enemy.status_frost_time -= delta
			if enemy.status_frost_time <= 0.0:
				enemy.status_frost = 0
		if enemy.status_frost > 0:
			var boss: bool = enemy.is_in_group("bosses")
			var max_slow_charges := 2.5 if boss else 5.0
			var slow := 1.0 - 0.10 * minf(float(enemy.status_frost), max_slow_charges)
			enemy.slow_factor = slow
			enemy.slow_time = 0.3
		# Fêlure : +3 % de dégâts subis par charge.
		if enemy.status_crack > 0:
			enemy.status_crack_time -= delta
			if enemy.status_crack_time <= 0.0:
				enemy.status_crack = 0
				enemy.status_crack_time = 0.0
		if tick_damage > 0.0:
			# Un seul chiffre regroupé par seconde, aucun élément pour ne pas réappliquer un état.
			enemy.take_damage(tick_damage, Vector3.ZERO, "")
		# Drapeaux pour le cliché réseau (bits : gelé, brûle, empoisonné, fêlé).
		var flags := 0
		if enemy.status_frozen or enemy.status_frozen_time > 0.0:
			flags |= 1
		if enemy.status_burn_time > 0.0:
			flags |= 2
		if enemy.status_poison_time > 0.0:
			flags |= 4
		if enemy.status_crack > 0:
			flags |= 8
		enemy.status_flags = flags


# ---------- espacement ----------
# Les ennemis ne se heurtent plus physiquement entre eux : une horde entassée
# sur le joueur faisait s'écrouler les FPS. À la place, chacun s'écarte de ses
# voisins proches, trouvés grâce à une grille (bien moins coûteux).

func _rebuild_grid() -> void:
	_grid.clear()
	_cell_stats.clear()
	for enemy in get_children():
		if enemy is Node3D and enemy.is_in_group("enemies"):
			var p: Vector3 = enemy.global_position
			var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			if _grid.has(key):
				_grid[key].append(enemy)
			else:
				_grid[key] = [enemy]
			if _cell_stats.has(key):
				var stats: Vector3 = _cell_stats[key]
				stats.x += 1.0
				stats.y += p.x
				stats.z += p.z
				_cell_stats[key] = stats
			else:
				_cell_stats[key] = Vector3(1.0, p.x, p.z)


## Poussée qui éloigne `enemy` de ses voisins à moins de `radius` mètres.
func separation(enemy: Node3D, radius: float) -> Vector3:
	if horde and horde.has_active_enemies():
		var h := horde as HordeSystem
		if h:
			return h.separation_from_grid(enemy, radius)
	var p := enemy.global_position
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var push := Vector3.ZERO
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var key := c + Vector2i(dx, dz)
			if not _grid.has(key):
				continue
			for other in _grid[key]:
				if other == enemy or not is_instance_valid(other):
					continue
				var d: Vector3 = p - other.global_position
				d.y = 0.0
				var l := d.length()
				if l < radius and l > 0.001:
					push += d / l * (radius - l)
	return push


## Poussée de masse en O(1) : remplace `separation()` pour le déplacement standard.
## La force vient du barycentre des cases (la sienne et les 8 voisines), pondérée
## par le nombre d'ennemis et la proximité. Les coefficients donnent un ordre de
## grandeur comparable à l'ancienne somme sur 2 à 6 voisins, sans le coût quadratique.
func crowd_push(enemy: Node3D, radius: float) -> Vector3:
	if horde and horde.has_active_enemies():
		var h := horde as HordeSystem
		if h:
			return h.crowd_push_from_mass(enemy, radius)
	var p := enemy.global_position
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var push := Vector3.ZERO
	if _cell_stats.has(c):
		var st: Vector3 = _cell_stats[c]
		var count: float = st.x
		if count > 1.0:
			var centroid := Vector3(st.y / count, 0.0, st.z / count)
			var to_enemy := p - centroid
			to_enemy.y = 0.0
			var dist := to_enemy.length()
			if dist > 0.01:
				var strength := radius * CROWD_OWN_WEIGHT * minf(count, 5.0) * clampf(1.0 - dist / CELL, 0.0, 1.0)
				push += to_enemy / dist * strength
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if dx == 0 and dz == 0:
				continue
			var key := c + Vector2i(dx, dz)
			if not _cell_stats.has(key):
				continue
			var nst: Vector3 = _cell_stats[key]
			var ncount: float = nst.x
			var centroid := Vector3(nst.y / ncount, 0.0, nst.z / ncount)
			var to_centroid := p - centroid
			to_centroid.y = 0.0
			var dist := to_centroid.length()
			if dist < CROWD_NEIGHBOR_RANGE and dist > 0.01:
				var strength := radius * CROWD_NEIGHBOR_WEIGHT * minf(ncount, 8.0) * clampf(1.0 - dist / CROWD_NEIGHBOR_RANGE, 0.0, 1.0)
				push += to_centroid / dist * strength
	var limit := radius * CROWD_MAX_PUSH
	if push.length() > limit:
		push = push.normalized() * limit
	return push


## Direction partagée de la case vers le héros vivant le plus proche.
func cell_dir(pos: Vector3) -> Vector3:
	if horde and horde.has_active_enemies():
		var h := horde as HordeSystem
		if h:
			return h.cell_dir_from_grid(pos)
	var c := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
	if _cell_dirs.has(c):
		return _cell_dirs[c]
	return Vector3.ZERO


func _update_cell_dirs() -> void:
	_cell_dirs.clear()
	var heroes: Array[Node3D] = []
	if Net.active:
		for h in get_tree().get_nodes_in_group("heroes"):
			var hero := h as Node3D
			if hero and not hero.get("is_dead"):
				heroes.append(hero)
	elif is_instance_valid(_player):
		heroes.append(_player)
	if heroes.is_empty():
		return
	for key: Vector2i in _cell_stats.keys():
		var stats: Vector3 = _cell_stats[key]
		var count: float = stats.x
		if count <= 0.0:
			continue
		var center := Vector3(stats.y / count, 0.0, stats.z / count)
		var best: Node3D = null
		var best_d := INF
		for hero in heroes:
			var d: float = center.distance_squared_to(hero.global_position)
			if d < best_d:
				best_d = d
				best = hero
		if best:
			var dir: Vector3 = best.global_position - center
			dir.y = 0.0
			if dir.length_squared() > 0.0001:
				dir = dir.normalized()
				_cell_dirs[key] = dir


## Type tiré au sort parmi les ennemis de la carte, selon leurs poids.
func _roll_kind() -> String:
	var total := 0.0
	for r in roster:
		total += r[1]
	var pick := randf() * total
	for r in roster:
		pick -= r[1]
		if pick <= 0.0:
			return r[0]
	return roster[0][0]


## Applique un type d'ennemi (modèle, comportement, statistiques, allure).
## Renvoie le multiplicateur d'XP du type.
func apply_kind(enemy: Node, kind: String) -> float:
	var k: Dictionary = KINDS.get(kind, KINDS.minion)
	var res: Dictionary = k.get("res", {})
	enemy.kind = kind
	enemy.resist = res
	enemy.variant = k.v
	enemy.creature = k.get("c", "")
	enemy.behavior = k.get("beh", "melee")
	enemy.max_health *= k.get("hp", 1.0)
	enemy.move_speed *= k.get("speed", 1.0)
	enemy.contact_damage *= k.get("dmg", 1.0)
	enemy.model_scale = k.get("scale", 1.0)
	# Teinte du type, mêlée à celle de la carte (os givrés, calcinés, couverts de sable…).
	var t: Color = k.get("tint", Color(0, 0, 0, 0))
	# Les créatures gardent leurs propres couleurs (seulement leur teinte de type).
	if map_tint.a > 0.0 and not k.has("c"):
		t = map_tint if t.a <= 0.0 else Color(t.r * map_tint.r, t.g * map_tint.g, t.b * map_tint.b, 1.0)
	enemy.body_tint = t
	enemy.number_height = k.get("nh", enemy.number_height) * enemy.model_scale
	enemy.hit_height = k.get("hh", enemy.hit_height) * enemy.model_scale
	enemy.knockback_scale = k.get("kb", 1.0)
	enemy.spacing *= enemy.model_scale
	return k.get("xp", 1.0)


# ---------- multijoueur ----------

## Centre des vagues : le joueur, ou un héros vivant au hasard en multijoueur.
func _spawn_center() -> Vector3:
	if Net.active:
		var alive := get_tree().get_nodes_in_group("heroes").filter(func(h): return not h.get("is_dead"))
		if not alive.is_empty():
			return alive[randi() % alive.size()].global_position
	return _player.global_position


## Invité : copie d'un ennemi annoncé par l'hôte (voir enemy.gd, `puppet`).
func spawn_puppet(info: Dictionary) -> Node3D:
	var enemy := enemy_scene.instantiate()
	enemy.puppet = true
	enemy.net_id = info.id
	apply_kind(enemy, info.k)
	enemy.eye_color = eye_color
	enemy.rim_color = rim_color
	enemy.max_health = info.hp
	enemy.move_speed = info.s
	enemy.contact_damage = info.d
	enemy.xp_value = info.x
	enemy.hit_height = info.h
	enemy.number_height = info.n
	enemy.net_pos = info.p
	enemy.net_yaw = info.get("r", 0.0)
	if not info.get("spawning", true):
		enemy.spawn_time = 0.0
	add_child(enemy)
	enemy.global_position = info.p
	enemy.died.connect(func(_e: Node3D) -> void: enemy_killed.emit(enemy.kind))
	return enemy
