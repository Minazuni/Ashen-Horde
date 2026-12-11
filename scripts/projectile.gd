extends Area3D
const Terrain := preload("res://scripts/terrain.gd")
## Projectile en ligne droite : touche un ennemi, ou en traverse plusieurs avec `pierce`.
## À régler avant de l'ajouter à la scène : direction, et soit `visual` (modèle 3D :
## carreau, hache, couteau), soit `core_material` (braise magique).

@export var speed := 32.0
@export var damage := 1.0
@export var lifetime := 2.0
@export var pierce := 0
## Force du recul infligé aux ennemis.
@export var knockback := 6.0

var direction := Vector3.FORWARD
## Modèle 3D du projectile, dont la longueur suit l'axe +Y (pointe en avant).
var visual: Node3D
## Rotation sur lui-même, en tours par seconde (hache qui tournoie).
var spin := 0.0
## Modèle dont la pointe est du côté -Y (flèche) : on le retourne.
var flip := false
var core_material: Material
## Force de guidage vers l'ennemi le plus proche (âmes de la nécromancienne ; 0 = tout droit).
var homing := 0.0
## Tir d'un allié rejoué pour l'image : il disparaît au contact sans blesser.
var cosmetic := false
var _target: Node3D
var _seek_timer := 0.0
var _hit: Array[Node] = []
var _spinner: Node3D


func _ready() -> void:
	add_to_group("projectiles")
	body_entered.connect(_on_body_entered)
	if visual:
		# Arme physique : pas de braise ni de traînée de particules.
		$Core.queue_free()
		$Trail.queue_free()
		var pivot := Node3D.new()
		add_child(pivot)
		pivot.basis = Basis.looking_at(direction, Vector3.UP)
		_spinner = Node3D.new()
		pivot.add_child(_spinner)
		visual.rotation.x = PI / 2.0 if flip else -PI / 2.0
		_spinner.add_child(visual)
	elif core_material:
		$Core.material_override = core_material


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"projectiles", prof_t)


func _physics_step(delta: float) -> void:
	if homing > 0.0:
		_steer(delta)
	_move(delta)
	if spin != 0.0 and _spinner:
		_spinner.rotate_x(-TAU * spin * delta)
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()


## Suit le relief : le projectile garde sa hauteur au-dessus du sol (il franchit les
## collines au lieu de s'y enfoncer). Seuls les tirs très inclinés (pluie, chute)
## montent ou descendent vraiment.
var _alt := NAN


func _move(delta: float) -> void:
	var step := direction * speed * delta
	var pos := global_position
	if is_nan(_alt):
		_alt = pos.y - Terrain.height(pos.x, pos.z)
	if absf(direction.y) > 0.5:
		_alt += step.y
	pos.x += step.x
	pos.z += step.z
	pos.y = Terrain.height(pos.x, pos.z) + _alt
	global_position = pos


func _on_body_entered(body: Node3D) -> void:
	if body in _hit or not body.has_method("take_damage"):
		return
	_hit.append(body)
	if not cosmetic:
		body.take_damage(damage, direction * knockback)
	if pierce <= 0:
		queue_free()
	else:
		pierce -= 1


## Infléchit la trajectoire vers une cible proche (recherchée 4 fois par seconde).
func _steer(delta: float) -> void:
	_seek_timer -= delta
	if _seek_timer <= 0.0 or not is_instance_valid(_target) or _target in _hit:
		_seek_timer = 0.25
		_target = null
		var best := 144.0
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if enemy in _hit:
				continue
			var d: float = enemy.global_position.distance_squared_to(global_position)
			if d < best:
				best = d
				_target = enemy
	if _target == null:
		return
	var want := (_target.global_position + Vector3.UP * 0.7 - global_position).normalized()
	direction = direction.slerp(want, clampf(homing * delta, 0.0, 1.0)).normalized()
