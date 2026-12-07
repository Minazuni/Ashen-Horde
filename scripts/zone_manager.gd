extends Node
## Zones et gardiens. Chaque zone dure `zone_duration` secondes, puis son
## gardien s'éveille. Une fois vaincu, il laisse un portail vers la zone
## suivante : ennemis plus coriaces, plus rapides, plus nombreux, mais plus d'XP.
## Après la quatrième zone, le cycle recommence en plus dur.

signal zone_changed(zone: int)
signal boss_defeated(zone: int)

const Boss := preload("res://scripts/boss.gd")
const Portal := preload("res://scripts/portal.gd")
const Pickup := preload("res://scripts/pickup.gd")
const Explosion := preload("res://scripts/explosion.gd")
const GEM_SCENE := preload("res://scenes/xp_gem.tscn")
const DEATH_FX := preload("res://scenes/death_puff.tscn")

## hp/speed/rate/xp/damage : multiplicateurs des ennemis de la zone.
const ZONES := [
	{"name": "Cimetière des cendres", "boss": "Le Fossoyeur", "boss_model": "Skeleton_Warrior", "weapon": "Skeleton_Axe", "offhand": "",
		"hp": 1.0, "speed": 1.0, "rate": 1.0, "xp": 1.0, "damage": 1.0,
		"fog": Color(0.17, 0.18, 0.21), "albedo": Color(0.75, 0.77, 0.82),
		"moon": Color(0.6, 0.67, 0.85), "horizon": Color(0.28, 0.27, 0.29),
		"ambient": Color(0.5, 0.55, 0.68), "tint": Color(0.9, 0.25, 0.15)},
	{"name": "Crypte noyée", "boss": "La Noyée", "boss_model": "Skeleton_Mage", "weapon": "Skeleton_Staff", "offhand": "",
		"hp": 1.8, "speed": 1.1, "rate": 1.2, "xp": 1.6, "damage": 1.2,
		"fog": Color(0.1, 0.17, 0.2), "albedo": Color(0.55, 0.78, 0.85),
		"moon": Color(0.45, 0.75, 0.85), "horizon": Color(0.16, 0.26, 0.3),
		"ambient": Color(0.4, 0.6, 0.7), "tint": Color(0.3, 0.85, 0.9)},
	{"name": "Bastion écarlate", "boss": "Le Bourreau", "boss_model": "Skeleton_Warrior", "weapon": "Skeleton_Blade", "offhand": "Skeleton_Shield_Large_A",
		"hp": 3.0, "speed": 1.2, "rate": 1.4, "xp": 2.4, "damage": 1.45,
		"fog": Color(0.24, 0.09, 0.07), "albedo": Color(0.9, 0.5, 0.4),
		"moon": Color(0.95, 0.5, 0.4), "horizon": Color(0.36, 0.13, 0.1),
		"ambient": Color(0.7, 0.42, 0.38), "tint": Color(1.0, 0.35, 0.1)},
	{"name": "L'Abîme", "boss": "L'Innommé", "boss_model": "Skeleton_Rogue", "weapon": "Skeleton_Blade", "offhand": "Skeleton_Blade",
		"hp": 4.5, "speed": 1.3, "rate": 1.6, "xp": 3.5, "damage": 1.7,
		"fog": Color(0.14, 0.08, 0.22), "albedo": Color(0.65, 0.5, 0.9),
		"moon": Color(0.65, 0.5, 0.95), "horizon": Color(0.22, 0.12, 0.32),
		"ambient": Color(0.5, 0.42, 0.72), "tint": Color(0.75, 0.4, 1.0)},
]

enum { WAITING, BOSS, PORTAL, TRANSITION }

@export var zone_duration := 120.0

## Numéro de zone, à partir de 1.
var zone := 1
var state := WAITING
var time_left := 0.0
var boss: Node3D
var bosses_killed := 0

@onready var _player: CharacterBody3D = $"../Player"
@onready var _spawner: Node3D = $"../EnemySpawner"
@onready var _arena: Node3D = $"../Arena"
@onready var _hud: CanvasLayer = $"../HUD"

var _portal: Node3D


func _ready() -> void:
	time_left = zone_duration
	_apply_zone()


## Données de la zone en cours, multiplicateurs du cycle compris.
func current() -> Dictionary:
	var def: Dictionary = ZONES[(zone - 1) % ZONES.size()].duplicate()
	var cycle := (zone - 1) / ZONES.size()
	if cycle > 0:
		def.hp *= pow(2.0, cycle)
		def.xp *= pow(1.5, cycle)
		def.damage *= pow(1.3, cycle)
		def.name = "%s (cycle %d)" % [def.name, cycle + 1]
	return def


func hp_mult() -> float:
	return current().hp


func _process(delta: float) -> void:
	match state:
		WAITING:
			time_left -= delta
			_hud.update_zone_timer(time_left)
			if time_left <= 0.0:
				spawn_boss()
		BOSS:
			if is_instance_valid(boss):
				_hud.update_boss(boss.health, boss.max_health)


## Réveille le gardien tout de suite (utilisé aussi par le test automatique).
func spawn_boss() -> void:
	if state != WAITING:
		return
	state = BOSS
	Sound.play("roar")
	Sound.music("boss")
	var def := current()
	boss = Boss.new()
	boss.boss_name = def.boss
	boss.tint = def.tint
	boss.model_name = def.boss_model
	boss.weapon = def.weapon
	boss.offhand = def.offhand
	boss.max_health = (120.0 + 12.0 * _player.level) * def.hp
	boss.move_speed = 4.0 * def.speed
	boss.contact_damage = 25.0 * def.damage
	boss.xp_value = roundi(40.0 * def.xp)
	boss.gem_scene = GEM_SCENE
	boss.death_fx = DEATH_FX
	boss.pickup_chance = 0.0
	var a := randf() * TAU
	var pos := _player.global_position + Vector3(cos(a), 0.0, sin(a)) * 14.0
	pos.x = clampf(pos.x, -45.0, 45.0)
	pos.z = clampf(pos.z, -45.0, 45.0)
	pos.y = 0.5
	_spawner.add_child(boss)
	boss.global_position = pos
	boss.died.connect(_on_boss_died)
	_burst(pos, def.tint, 5.0)
	get_tree().call_group("camera_rig", "shake", 0.5)
	_spawner.rate_scale = 0.5
	_hud.show_boss(def.boss)
	_hud.show_toast("%s s'éveille" % def.boss)


func _on_boss_died(dead: Node3D) -> void:
	state = PORTAL
	bosses_killed += 1
	Sound.play("boss_down")
	Sound.music("battle")
	_spawner.rate_scale = 1.0
	_hud.hide_boss()
	var pos := dead.global_position
	pos.y = 0.0
	_burst(pos, current().tint, 7.0)
	get_tree().call_group("camera_rig", "shake", 0.8)
	# Récompenses : un cœur garanti et deux objets au hasard.
	var kinds := ["heart", Pickup.random_kind(), Pickup.random_kind()]
	for i in kinds.size():
		var p := Pickup.new()
		p.kind = kinds[i]
		var a := TAU * i / kinds.size()
		p.position = pos + Vector3(cos(a), 0.0, sin(a)) * 3.2
		get_parent().add_child.call_deferred(p)
	_portal = Portal.new()
	_portal.position = pos
	_portal.entered.connect(_enter_portal)
	get_parent().add_child.call_deferred(_portal)
	_hud.set_zone_hint("Entre dans le portail pour rejoindre la zone suivante")
	_hud.show_toast("%s est vaincu\nUn passage s'ouvre…" % dead.boss_name)
	boss_defeated.emit(zone)


func _enter_portal() -> void:
	if state != PORTAL:
		return
	state = TRANSITION
	Sound.play("portal")
	var tree := get_tree()
	tree.paused = true
	await _hud.fade(1.0)

	# Les âmes restées au sol sont recueillies en passant.
	var xp := 0
	for g in tree.get_nodes_in_group("gems"):
		xp += g.value
		g.queue_free()
	for e in tree.get_nodes_in_group("enemies"):
		e.queue_free()
	for p in tree.get_nodes_in_group("pickups"):
		p.queue_free()
	if is_instance_valid(_portal):
		_portal.queue_free()

	zone += 1
	_apply_zone()
	_spawner.elapsed = 30.0
	_player.global_position = Vector3(0, 0.1, 0)
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	_player.heal(_player.max_health * 0.3)
	time_left = zone_duration
	state = WAITING
	await tree.create_timer(0.3).timeout
	await _hud.fade(0.0)
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_hud.show_toast("Zone %d\n%s" % [zone, current().name])
	zone_changed.emit(zone)
	if xp > 0:
		_player.add_xp(xp)


func _apply_zone() -> void:
	var def := current()
	_spawner.set_zone(def.hp, def.speed, def.rate, def.xp, def.damage)
	_spawner.eye_color = def.tint
	_arena.apply_zone(def, zone)
	_hud.set_zone(zone, def.name)


func _burst(pos: Vector3, color: Color, radius: float) -> void:
	var fx := Explosion.new()
	fx.color = color
	fx.radius = radius
	fx.position = pos
	get_parent().add_child.call_deferred(fx)
