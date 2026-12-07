extends Node3D
## Fait apparaître des ennemis en cercle autour du joueur.
## Le rythme et la taille des vagues augmentent avec le temps ; la zone en cours
## multiplie la vie, la vitesse, les dégâts, le rythme et l'XP des ennemis.

signal enemy_killed

@export var enemy_scene: PackedScene
@export var spawn_radius := 22.0
@export var arena_half_size := 88.0
@export var base_interval := 1.0
@export var min_interval := 0.2
## Plafond d'ennemis en vie en même temps, selon la qualité graphique (Basse,
## Moyenne, Haute, Ultra) : chaque squelette animé coûte cher à afficher.
const ENEMY_CAPS := [40, 50, 60, 65]
## Plafond de référence pour lequel l'équilibrage a été fait. Sous ce plafond, chaque
## ennemi vaut plus (vie gagnée avec le temps, XP, dégâts) : la partie reste aussi dure
## et on monte de niveau aussi vite, avec moins de monde à l'écran.
const REFERENCE_CAP := 90
var max_enemies := 90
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

var _timer := 0.2
var _recycle_timer := 1.0
## Grille (cases de CELL m) des ennemis, reconstruite à chaque image physique.
var _grid := {}
const CELL := 2.0
var _player: Node3D


func _ready() -> void:
	add_to_group("spawner")
	max_enemies = ENEMY_CAPS[GameData.graphics_quality()]
	density = float(REFERENCE_CAP) / max_enemies
	_player = get_tree().get_first_node_in_group("player")


## Applique les multiplicateurs d'une zone (voir zone_manager.gd).
func set_zone(hp: float, speed: float, rate: float, xp: float, damage: float) -> void:
	hp_mult = hp
	speed_mult = speed
	rate_mult = rate
	xp_mult = xp
	damage_mult = damage


func _physics_process(delta: float) -> void:
	_rebuild_grid()
	elapsed += delta
	_timer -= delta
	_recycle_timer -= delta
	if _recycle_timer <= 0.0 and is_instance_valid(_player):
		_recycle_timer = 1.0
		_recycle_stragglers()
	if _timer > 0.0 or not is_instance_valid(_player) or enemy_scene == null:
		return
	_timer = maxf(min_interval, base_interval - elapsed * 0.012) / (rate_mult * rate_scale)
	var count := 2 + int(elapsed / 20.0)
	for i in count:
		if get_tree().get_node_count_in_group("enemies") >= max_enemies:
			break
		var angle := randf() * TAU
		spawn_at(_player.global_position + Vector3(cos(angle), 0.0, sin(angle)) * spawn_radius)


## Fait apparaître un ennemi à cet endroit (ramené dans l'arène).
func spawn_at(pos: Vector3) -> Node3D:
	var enemy := enemy_scene.instantiate()
	var bonus := floorf(elapsed / 45.0)
	_roll_variant(enemy)
	enemy.eye_color = eye_color
	# Les ennemis du début restent à 1 PV (tués d'un coup) : seule la vie gagnée avec
	# le temps est augmentée par la compensation.
	enemy.max_health = (enemy.max_health + bonus * density) * hp_mult
	enemy.move_speed *= speed_mult
	enemy.contact_damage *= damage_mult * (1.0 + (density - 1.0) * 0.5)
	# XP multipliée par la compensation, arrondie au hasard (1,4 = 1 ou 2, 2 en moyenne
	# 4 fois sur 10) : le rythme des niveaux reste le même en moyenne.
	# L'XP ne grossit plus avec le temps (seulement avec la zone) : on tue déjà de plus
	# en plus d'ennemis, la montée de niveau s'emballait.
	var xp: float = enemy.xp_value * xp_mult * density
	enemy.xp_value = maxi(1, int(xp) + (1 if randf() < xp - int(xp) else 0))
	pos.x = clampf(pos.x, -arena_half_size, arena_half_size)
	pos.z = clampf(pos.z, -arena_half_size, arena_half_size)
	pos.y = 1.0
	add_child(enemy)
	enemy.global_position = pos
	enemy.died.connect(func(_e: Node3D) -> void: enemy_killed.emit())
	return enemy


## Les ennemis semés loin derrière occupent le plafond sans rien faire :
## on les replace sur le cercle d'apparition, devant le joueur de préférence.
func _recycle_stragglers() -> void:
	var max_d := recycle_distance * recycle_distance
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.is_in_group("bosses"):
			continue
		if enemy.global_position.distance_squared_to(_player.global_position) > max_d:
			var angle := randf() * TAU
			var pos := _player.global_position + Vector3(cos(angle), 0.0, sin(angle)) * spawn_radius
			pos.x = clampf(pos.x, -arena_half_size, arena_half_size)
			pos.z = clampf(pos.z, -arena_half_size, arena_half_size)
			pos.y = 1.0
			enemy.global_position = pos
			enemy.reset_physics_interpolation()


# ---------- espacement ----------
# Les ennemis ne se heurtent plus physiquement entre eux : une horde entassée
# sur le joueur faisait s'écrouler les FPS. À la place, chacun s'écarte de ses
# voisins proches, trouvés grâce à une grille (bien moins coûteux).

func _rebuild_grid() -> void:
	_grid.clear()
	for enemy in get_children():
		if enemy is Node3D and enemy.is_in_group("enemies"):
			var p: Vector3 = enemy.global_position
			var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			if _grid.has(key):
				_grid[key].append(enemy)
			else:
				_grid[key] = [enemy]


## Poussée qui éloigne `enemy` de ses voisins à moins de `radius` mètres.
func separation(enemy: Node3D, radius: float) -> Vector3:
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


## Variété de la horde : sbires (le gros), voleurs rapides, guerriers coriaces.
func _roll_variant(enemy: Node) -> void:
	var r := randf()
	if r < 0.12:
		enemy.variant = "warrior"
		enemy.max_health *= 2.5
		enemy.move_speed *= 0.75
		enemy.contact_damage *= 1.5
		enemy.xp_value *= 3
		enemy.number_height = 2.2
		enemy.hit_height = 1.4
	elif r < 0.34:
		enemy.variant = "rogue"
		enemy.move_speed *= 1.3
	else:
		enemy.variant = "minion"
