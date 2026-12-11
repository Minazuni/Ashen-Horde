extends Node3D
const Terrain := preload("res://scripts/terrain.gd")
## Dangers créés par les ennemis et les gardiens, pensés pour rester légers :
## - "bolt" : projectile lumineux en ligne droite (aucune lumière, aucune physique :
##   une simple distance au joueur local à chaque image) ; 45 au plus en même temps ;
## - "zone" : cercle annoncé au sol qui se remplit, puis explose ;
## - "pool" : flaque au sol qui dure et blesse périodiquement ;
## - "puff" : nuage de fumée (disparition, apparition).
##
## Multijoueur : l'hôte décide (IA), chaque machine rejoue le danger et ne
## blesse que son propre joueur.

const Explosion := preload("res://scripts/explosion.gd")
const DEATH_FX := preload("res://scenes/death_puff.tscn")
const MAX_BOLTS := 45
## Plafond de zones/flaques au sol pour préserver les performances.
const MAX_ZONES := 40

var kind := "bolt"
var color := Color(1, 0.3, 0.2)
var damage := 10.0
## Projectile.
var direction := Vector3.FORWARD
var speed := 12.0
var radius := 0.35
var lifetime := 4.0
## Zone : rayon au sol et délai avant l'explosion.
var delay := 1.0
## Zone : part des PV max du joueur (0 si non défini).
var pct := 0.0
## Flaque : durée de vie et dégâts en fraction des PV max par seconde.
var duration := 0.0
var dps_pct := 0.0

var _player: Node3D
var _time := 0.0
var _fill: MeshInstance3D
var _alt := 1.0
static var _meshes := {}
static var _mats := {}
## Matériaux uniques pour la flaque (alpha pulsée / estompée).
var _pool_mat_ring: StandardMaterial3D
var _pool_mat_fill: StandardMaterial3D
var _pool_tick_timer := 0.0


# ---------- création (hôte ou solo) ----------

## Projectile ennemi. `shooter` : numéro réseau du tireur (geste rejoué chez les invités).
static func bolt(tree: SceneTree, from: Vector3, dir: Vector3, spd: float, dmg: float, col: Color,
		size := 0.35, shooter := 0) -> void:
	_emit(tree, "bolt", [from, dir.normalized(), spd, dmg, col, size, shooter])


## Cercle annoncé au sol (`wait` secondes), puis explosion de rayon `r`.
static func zone(tree: SceneTree, pos: Vector3, r: float, wait: float, dmg: float, col: Color) -> void:
	_emit(tree, "zone", [Vector3(pos.x, Terrain.height(pos.x, pos.z), pos.z), r, wait, dmg, col])


## Cercle annoncé au sol avec dégâts en pourcentage des PV max du joueur.
static func zone_pct(tree: SceneTree, pos: Vector3, r: float, wait: float, pct: float, col: Color) -> void:
	_emit(tree, "zone", [Vector3(pos.x, Terrain.height(pos.x, pos.z), pos.z), r, wait, 0.0, col, pct])


## Flaque au sol qui dure `duration` secondes et blesse périodiquement.
static func pool(tree: SceneTree, pos: Vector3, r: float, duration: float, dps_pct: float, col: Color) -> void:
	_emit(tree, "pool", [Vector3(pos.x, Terrain.height(pos.x, pos.z), pos.z), r, duration, dps_pct, col])


static func puff(tree: SceneTree, pos: Vector3) -> void:
	_emit(tree, "puff", [pos])


static func _emit(tree: SceneTree, k: String, args: Array) -> void:
	spawn(tree, k, args)
	if Net.game and Net.is_host:
		Net.game.send_event("hz", [k, args])


## Crée le danger sur cette machine (appelé aussi à la réception d'un message de l'hôte).
static func spawn(tree: SceneTree, k: String, args: Array) -> void:
	var scene := tree.current_scene
	if scene == null:
		return
	match k:
		"bolt":
			if tree.get_node_count_in_group("hazard_bolts") >= MAX_BOLTS:
				return
			var h = load("res://scripts/hazards.gd").new()
			h.kind = "bolt"
			h.position = args[0]
			h.direction = args[1]
			h.speed = args[2]
			h.damage = args[3]
			h.color = args[4]
			h.radius = args[5]
			scene.add_child(h)
		"zone":
			if tree.get_node_count_in_group("hazard_zones") >= MAX_ZONES:
				return
			var h = load("res://scripts/hazards.gd").new()
			h.kind = "zone"
			h.position = args[0]
			h.radius = args[1]
			h.delay = maxf(args[2], 0.01)
			h.damage = args[3]
			h.color = args[4]
			if args.size() >= 6:
				h.pct = args[5]
			scene.add_child(h)
			h.add_to_group("hazard_zones")
		"pool":
			if tree.get_node_count_in_group("hazard_zones") >= MAX_ZONES:
				return
			var h = load("res://scripts/hazards.gd").new()
			h.kind = "pool"
			h.position = args[0]
			h.radius = args[1]
			h.duration = args[2]
			h.dps_pct = args[3]
			h.color = args[4]
			scene.add_child(h)
			h.add_to_group("hazard_zones")
		"puff":
			var fx := DEATH_FX.instantiate()
			fx.position = args[0] + Vector3.UP * 0.8
			scene.add_child(fx)


# ---------- comportement ----------

func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player")
	if kind == "bolt":
		add_to_group("hazard_bolts")
		var mi := MeshInstance3D.new()
		mi.mesh = _sphere()
		mi.material_override = _glow(color)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3(radius, radius, radius * 2.2) * 2.0
		add_child(mi)
		# Projectile à plat : il suit le relief à hauteur constante (voir _physics_process).
		direction.y = 0.0
		direction = direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
		_alt = position.y - Terrain.height(position.x, position.z)
		mi.basis = Basis.looking_at(direction, Vector3.UP).scaled(mi.scale)
	else:
		# Le cercle épouse la pente du sol.
		var up := Terrain.normal(position.x, position.z)
		var side := up.cross(Vector3.FORWARD).normalized()
		basis = Basis(side, up, side.cross(up)).orthonormalized()
		# Anneau extérieur fixe et disque intérieur.
		var ring := MeshInstance3D.new()
		ring.mesh = _disc()
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position.y = 0.04
		add_child(ring)
		_fill = MeshInstance3D.new()
		_fill.mesh = _disc()
		_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fill.position.y = 0.05
		add_child(_fill)
		if kind == "pool":
			# Flaque : disque intérieur à pleine taille, alpha pulsée.
			_pool_mat_ring = _flat(Color(color, 0.18)).duplicate()
			_pool_mat_fill = _flat(Color(color, 0.32)).duplicate()
			ring.material_override = _pool_mat_ring
			_fill.material_override = _pool_mat_fill
			ring.scale = Vector3(radius, 1.0, radius)
			_fill.scale = Vector3(radius, 1.0, radius)
		else:
			# Zone : anneau fixe, disque grandissant.
			ring.material_override = _flat(Color(color, 0.18))
			_fill.material_override = _flat(Color(color, 0.32))
			ring.scale = Vector3(radius, 1.0, radius)
			_fill.scale = Vector3(0.01, 1.0, 0.01)


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"dangers", prof_t)


func _physics_step(delta: float) -> void:
	_time += delta
	if kind == "bolt":
		var p := global_position + direction * speed * delta
		p.y = Terrain.height(p.x, p.z) + _alt
		global_position = p
		if _time >= lifetime:
			queue_free()
			return
		if _hits_player(radius + 0.45, 1.2):
			_player.take_damage(damage)
			queue_free()
		return
	if kind == "pool":
		# Armement : pâle et inoffensif pendant 0.8 s.
		var armed := _time >= 0.8
		var remaining := duration - _time
		var fade := 1.0
		if remaining < 0.6:
			fade = maxf(remaining / 0.6, 0.0)
		var alpha_mod := fade
		if not armed:
			alpha_mod *= 0.5
		else:
			# Pulse doucement.
			alpha_mod *= 0.8 + 0.2 * sin(_time * 5.0)
		_pool_mat_ring.albedo_color.a = 0.18 * alpha_mod
		_pool_mat_fill.albedo_color.a = 0.32 * alpha_mod

		if armed:
			_pool_tick_timer -= delta
			if _pool_tick_timer <= 0.0:
				_pool_tick_timer = 0.5
				if _hits_player(radius, 1.8):
					_player.take_damage(_player.max_health * dps_pct * 0.5)
		if _time >= duration:
			queue_free()
		return
	# Zone
	var t := clampf(_time / delay, 0.0, 1.0)
	_fill.scale = Vector3(radius * t, 1.0, radius * t)
	if _time >= delay:
		var fx := Explosion.new()
		fx.networked = false
		fx.color = color
		fx.radius = radius
		fx.height_ratio = 0.35
		fx.opacity = 0.45
		fx.position = global_position
		get_parent().add_child(fx)
		if _hits_player(radius, 1.8):
			var dmg := maxf(damage, pct * _player.max_health)
			_player.take_damage(dmg)
		queue_free()


func _hits_player(reach: float, height: float) -> bool:
	if not is_instance_valid(_player) or _player.is_dead:
		return false
	var d: Vector3 = _player.global_position - global_position
	if kind == "bolt":
		d.y = _player.global_position.y + 0.9 - global_position.y
		if absf(d.y) > height:
			return false
		d.y = 0.0
	else:
		# Cercle au sol : touché sauf si l'on saute assez haut (pente comprise).
		var pp: Vector3 = _player.global_position
		if pp.y - Terrain.height(pp.x, pp.z) > height:
			return false
	d.y = 0.0
	return d.length() < reach


# ---------- ressources partagées ----------

static func _sphere() -> Mesh:
	if not _meshes.has("sphere"):
		var s := SphereMesh.new()
		s.radius = 0.5
		s.height = 1.0
		s.radial_segments = 10
		s.rings = 6
		_meshes["sphere"] = s
	return _meshes["sphere"]


static func _disc() -> Mesh:
	if not _meshes.has("disc"):
		var c := CylinderMesh.new()
		c.top_radius = 1.0
		c.bottom_radius = 1.0
		c.height = 0.02
		c.radial_segments = 32
		c.rings = 1
		_meshes["disc"] = c
	return _meshes["disc"]


static func _glow(c: Color) -> StandardMaterial3D:
	var key := "g%s" % c
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c.lerp(Color.WHITE, 0.35)
		_mats[key] = m
	return _mats[key]


static func _flat(c: Color) -> StandardMaterial3D:
	var key := "f%s" % c
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = c
		m.no_depth_test = false
		_mats[key] = m
	return _mats[key]
