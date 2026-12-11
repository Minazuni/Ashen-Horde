extends Node
## Équipement rechargeable : un objet choisi sur l'écran des classes, utilisé avec F.
## La fiole est disponible dès le départ ; les autres se débloquent avec les défis
## (voir GameData.CHALLENGES, champ `item`).
## Pour en ajouter un : une entrée dans ITEMS, un défi qui le donne, puis `_<id>()`.

signal used

const Explosion := preload("res://scripts/explosion.gd")
const ACTION := "equipment"

## cooldown : recharge en secondes. challenge : défi qui le débloque ("" = dès le départ).
const ITEMS := [
	{"id": "flask", "name": "Fiole de sang", "cooldown": 40.0, "challenge": "",
		"color": Color(0.9, 0.2, 0.2),
		"desc": "Rend 35 PV, plus 10 % de tes PV max."},
	{"id": "hourglass", "name": "Sablier figé", "cooldown": 45.0, "challenge": "survive_5",
		"color": Color(0.85, 0.75, 0.45),
		"desc": "Ralentit de 60 % tous les ennemis à moins de 20 m pendant 5 s."},
	{"id": "bomb", "name": "Bombe incendiaire", "cooldown": 25.0, "challenge": "kills_1500",
		"color": Color(1.0, 0.5, 0.15),
		"desc": "Explosion de 7 m autour de toi : 8x les dégâts de ton arme, et un fort recul."},
	{"id": "bell", "name": "Cloche des âmes", "cooldown": 30.0, "challenge": "level_15",
		"color": Color(0.55, 0.95, 1.0),
		"desc": "Attire à toi toutes les gemmes d'expérience de la zone."},
	{"id": "talisman", "name": "Talisman de garde", "cooldown": 35.0, "challenge": "runs_10",
		"color": Color(0.95, 0.85, 0.55),
		"desc": "Te rend invulnérable pendant 3 s et repousse les ennemis proches."},
	{"id": "banner", "name": "Étendard de guerre", "cooldown": 50.0, "challenge": "bosses_3",
		"color": Color(0.85, 0.2, 0.15),
		"desc": "Pendant 8 s : +50 % de dégâts et compétences rechargées 2x plus vite."},
	{"id": "chains", "name": "Chaînes du geôlier", "cooldown": 30.0, "challenge": "combo_120",
		"color": Color(0.6, 0.6, 0.7),
		"desc": "Immobilise 3 s les ennemis à moins de 10 m et leur inflige 3x tes dégâts."},
]

var item: Dictionary = {}
var cooldown := 0.0
var _player: CharacterBody3D
var _weapon: Node3D


static func get_item(id: String) -> Dictionary:
	for it in ITEMS:
		if it.id == id:
			return it
	return ITEMS[0]


func setup(item_id: String, player: CharacterBody3D, weapon: Node3D) -> void:
	_player = player
	_weapon = weapon
	item = get_item(item_id)
	cooldown = 0.0


func max_cooldown() -> float:
	return item.get("cooldown", 1.0)


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"competences", prof_t)


func _physics_step(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	if _player and not _player.is_dead and not _player.frozen and Input.is_action_just_pressed(ACTION):
		use()


## Utilise l'objet s'il est prêt. Renvoie vrai s'il a servi.
func use() -> bool:
	if item.is_empty() or cooldown > 0.0 or _player.is_dead:
		return false
	cooldown = max_cooldown()
	call("_" + item.id)
	Sound.play("equip")
	used.emit()
	return true


# ---------- outils ----------

func _boom(center: Vector3, radius: float, color: Color, height_ratio := 0.2, opacity := 0.4) -> void:
	var fx := Explosion.new()
	fx.radius = radius
	fx.color = color
	fx.height_ratio = height_ratio
	fx.opacity = opacity
	fx.position = center
	get_tree().current_scene.add_child(fx)


func _after(seconds: float, callback: Callable) -> void:
	get_tree().create_timer(seconds, false).timeout.connect(callback)


func _in_radius(radius: float) -> Array:
	var center := _player.global_position
	return get_tree().get_nodes_in_group("enemies").filter(func(e):
		return is_instance_valid(e) and e.global_position.distance_to(center) <= radius)


func _slow(radius: float, factor: float, seconds: float) -> void:
	for enemy in _in_radius(radius):
		if "slow_time" in enemy:
			enemy.slow_factor = factor
			enemy.slow_time = seconds


# ---------- objets ----------

func _flask() -> void:
	_player.heal(35.0 + _player.max_health * 0.1)
	_boom(_player.global_position, 1.6, item.color, 0.8, 0.35)


func _hourglass() -> void:
	_slow(20.0, 0.4, 5.0)
	_boom(_player.global_position, 20.0, item.color, 0.05, 0.25)


func _bomb() -> void:
	var center := _player.global_position
	for enemy in _in_radius(7.0):
		var push: Vector3 = enemy.global_position - center
		push.y = 0.0
		enemy.take_damage(_weapon.hit_damage() * 8.0, push.normalized() * 20.0)
	_boom(center, 7.0, item.color, 0.5, 0.5)
	get_tree().call_group("camera_rig", "shake", 0.5)


func _bell() -> void:
	for gem in get_tree().get_nodes_in_group("gems"):
		gem.attract()
	_boom(_player.global_position, 4.0, item.color, 0.3, 0.35)


func _talisman() -> void:
	_player._invulnerable_time = maxf(_player._invulnerable_time, 3.0)
	var center := _player.global_position
	for enemy in _in_radius(5.0):
		var push: Vector3 = enemy.global_position - center
		push.y = 0.0
		if "_knock" in enemy:
			enemy._knock = push.normalized() * 22.0
	_boom(center, 5.0, item.color, 0.3, 0.4)


func _banner() -> void:
	_weapon.damage_mult *= 1.5
	var skills := _player.get_node_or_null("Skills")
	if skills:
		skills.tick_mult *= 2.0
	_boom(_player.global_position, 3.0, item.color, 0.6, 0.4)
	_after(8.0, func() -> void:
		_weapon.damage_mult /= 1.5
		if is_instance_valid(skills):
			skills.tick_mult /= 2.0)


func _chains() -> void:
	_slow(10.0, 0.0, 3.0)
	for enemy in _in_radius(10.0):
		enemy.take_damage(_weapon.hit_damage() * 3.0, Vector3.ZERO)
	_boom(_player.global_position, 10.0, item.color, 0.1, 0.35)
