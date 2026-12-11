extends Node
const Terrain := preload("res://scripts/terrain.gd")
## Zones et gardiens. Chaque zone dure `zone_duration` secondes, puis son
## gardien s'éveille. Une fois vaincu, il laisse un portail vers la zone
## suivante : ennemis plus coriaces, plus rapides, plus nombreux, mais plus d'XP.
## Les cinq cartes (maps.gd) viennent dans un ordre tiré au sort ; après la
## cinquième, le cycle recommence en plus dur.

signal zone_changed(zone: int)
signal boss_defeated(zone: int)
## Hôte en multijoueur : le gardien vient d'apparaître (annoncé aux invités).
signal boss_spawned(boss: Node3D)

const Boss := preload("res://scripts/boss.gd")
const Portal := preload("res://scripts/portal.gd")
const Pickup := preload("res://scripts/pickup.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Braises := preload("res://scripts/braises.gd")
const GEM_SCENE := preload("res://scenes/xp_gem.tscn")
const DEATH_FX := preload("res://scenes/death_puff.tscn")

## Cartes (ambiance, décor, ennemis, gardien) et difficulté par rang : voir maps.gd.
const Maps := preload("res://scripts/maps.gd")

enum { WAITING, BOSS, PORTAL, TRANSITION }

@export var zone_duration := 120.0

## Numéro de zone, à partir de 1.
var zone := 1
var state := WAITING
var time_left := 0.0
var boss: Node3D
var bosses_killed := 0
## Noms des gardiens vaincus pendant cette partie (pour le gain de Cendres).
var boss_names: Array = []

@onready var _player: CharacterBody3D = $"../Player"
@onready var _spawner: Node3D = $"../EnemySpawner"
@onready var _arena: Node3D = $"../Arena"
@onready var _hud: CanvasLayer = $"../HUD"

var _portal: Node3D
## Événements : quand true, ne met pas à jour l'indication du compte à rebours.
var event_hint_override := false


func _ready() -> void:
	time_left = zone_duration
	_apply_zone()


## Données de la zone en cours, multiplicateurs du cycle compris.
func current() -> Dictionary:
	# Carte tirée au sort pour cette zone + difficulté selon le rang de la zone.
	var def: Dictionary = GameData.run_map(zone).duplicate()
	def.merge(Maps.STAGES[(zone - 1) % Maps.STAGES.size()], true)
	var cycle := (zone - 1) / Maps.MAPS.size()
	if cycle > 0:
		def.hp *= pow(2.0, cycle)
		def.xp *= pow(1.5, cycle)
		def.damage *= pow(1.3, cycle)
		def.name = "%s (cycle %d)" % [def.name, cycle + 1]
	return def


func hp_mult() -> float:
	return current().hp


func _process(delta: float) -> void:
	var prof_t := Prof.t()
	_process_step(delta)
	Prof.add(&"dangers", prof_t)


func _process_step(delta: float) -> void:
	match state:
		WAITING:
			if Net.is_client():
				_hud.update_zone_timer(time_left)  # compte à rebours tenu par l'hôte
				return
			time_left -= delta
			if not event_hint_override:
				_hud.update_zone_timer(time_left)
			if time_left <= 0.0:
				spawn_boss()
		BOSS:
			if is_instance_valid(boss):
				_hud.update_boss(boss.health, boss.max_health)


## Réveille le gardien tout de suite (utilisé aussi par le test automatique).
## `info` : gardien annoncé par l'hôte (invité en multijoueur), sinon vide.
func spawn_boss(info := {}) -> void:
	if state != WAITING:
		return
	if Net.is_client() and info.is_empty():
		return
	state = BOSS
	Sound.play("roar")
	Sound.music("boss")
	var def := current()
	boss = Boss.new()
	var bd: Dictionary = def.boss
	boss.boss_name = bd.name
	boss.tint = def.tint
	boss.model_name = bd.model
	boss.weapon = bd.weapon
	boss.offhand = bd.offhand
	boss.size = bd.size
	boss.pattern = bd.pattern
	boss.attack_every = bd.every
	boss.summon_kind = bd.summon
	boss.keep_distance = bd.get("keep_distance", 0.0)
	boss.res = bd.get("res", {})
	boss.max_health = (120.0 + 12.0 * _player.level) * def.hp * (1.0 + 0.6 * (Net.player_count() - 1))
	boss.move_speed = bd.speed * def.speed
	boss.contact_damage = 25.0 * def.damage
	boss.xp_value = roundi(40.0 * def.xp)
	boss.gem_scene = GEM_SCENE
	boss.death_fx = DEATH_FX
	boss.pickup_chance = 0.0
	if info.is_empty():  # hôte uniquement, pas une copie reçue
		boss.max_health *= Braises.boss_hp_mult(GameData.run_braises)
		boss.attack_every *= Braises.boss_every_mult(GameData.run_braises)
	var a := randf() * TAU
	var pos := _player.global_position + Vector3(cos(a), 0.0, sin(a)) * 14.0
	pos.x = clampf(pos.x, -45.0, 45.0)
	pos.z = clampf(pos.z, -45.0, 45.0)
	pos.y = Terrain.height(pos.x, pos.z) + 0.5
	if not info.is_empty():
		boss.puppet = true
		boss.net_id = info.id
		boss.max_health = info.hp
		boss.contact_damage = info.d
		pos = info.p
		boss.net_pos = pos
	_spawner.add_child(boss)
	boss.global_position = pos
	boss.died.connect(_on_boss_died)
	boss_spawned.emit(boss)
	_burst(pos, def.tint, 5.0)
	get_tree().call_group("camera_rig", "shake", 0.5)
	_spawner.rate_scale = 0.5
	_hud.show_boss(bd.name)
	_hud.show_toast("%s s'éveille
%s" % [bd.name, bd.desc])


func _on_boss_died(dead: Node3D) -> void:
	state = PORTAL
	bosses_killed += 1
	boss_names.append(dead.boss_name)
	Sound.play("boss_down")
	Sound.music("battle")
	_spawner.rate_scale = 1.0
	_hud.hide_boss()
	var pos := Terrain.on_ground(dead.global_position)
	_burst(pos, current().tint, 7.0)
	get_tree().call_group("camera_rig", "shake", 0.8)
	# Récompenses : un cœur garanti et deux objets au hasard.
	var kinds: Array = []
	if Braises.has(GameData.run_braises, "no_respite"):
		kinds = [Pickup.random_kind(), Pickup.random_kind(), Pickup.random_kind()]
	else:
		kinds = ["heart", Pickup.random_kind(), Pickup.random_kind()]
	for i in kinds.size():
		var p := Pickup.new()
		p.kind = kinds[i]
		var a := TAU * i / kinds.size()
		p.position = Terrain.on_ground(pos + Vector3(cos(a), 0.0, sin(a)) * 3.2)
		get_parent().add_child.call_deferred(p)
	# Coffre d'objet porté, ramassé localement.
	var chest := Pickup.new()
	chest.kind = "gear_chest"
	chest.position = Terrain.on_ground(pos + Vector3(0.8, 0.0, 0.8))
	get_parent().add_child.call_deferred(chest)
	_portal = Portal.new()
	_portal.position = pos
	_portal.entered.connect(_enter_portal)
	get_parent().add_child.call_deferred(_portal)
	_hud.set_zone_hint("Entre dans le portail pour rejoindre la zone suivante")
	_hud.show_toast("%s est vaincu\nUn passage s'ouvre…" % dead.boss_name)
	boss_defeated.emit(zone)


func _enter_portal(from_net := false) -> void:
	if Net.is_client() and not from_net:
		# Invité : l'hôte fait passer tout le groupe en même temps.
		Net.request.rpc_id(1, "portal", [])
		return
	if state != PORTAL and not from_net:
		return
	if Net.game and Net.is_host:
		Net.game.send_event("portal", [])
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
	_player.global_position = Vector3(_start_offset(), 0.1, 0)
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	if _player.is_dead:
		_player.revive_at(0.3)  # multijoueur : les joueurs à terre repartent avec le groupe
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
	_spawner.roster = def.roster
	_spawner.map_tint = def.get("enemy_tint", Color(0, 0, 0, 0))
	_spawner.rim_color = def.get("enemy_rim", Color(0, 0, 0, 0))
	_arena.apply_zone(def, zone)
	_hud.set_zone(zone, def.name)


func _burst(pos: Vector3, color: Color, radius: float) -> void:
	var fx := Explosion.new()
	fx.color = color
	fx.radius = radius
	fx.networked = false
	fx.position = pos
	get_parent().add_child.call_deferred(fx)


## Multijoueur : chaque joueur réapparaît à sa place, côte à côte.
func _start_offset() -> float:
	if not Net.active:
		return 0.0
	var ids := Net.players.keys()
	ids.sort()
	return (ids.find(Net.my_id()) - (ids.size() - 1) * 0.5) * 2.5
