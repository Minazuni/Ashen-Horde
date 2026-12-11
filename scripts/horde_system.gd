extends Node3D
## Système central de la horde : déplace les ennemis « melee » sans _physics_process
## ni move_and_slide individuels, et gère la grille d'obstacles du décor.
## Les autres comportements (ranged, charger, exploder, blinker, fleer) sont aussi
## pilotés ici (ils appellent enemy._behave directement), sauf ENABLED = false pour
## revenir à l'ancien chemin (tous les ennemis gardent alors leur _physics_process).

const ENABLED := true

const Terrain := preload("res://scripts/terrain.gd")
const EnemyScript := preload("res://scripts/enemy.gd")

## Grille d'obstacles : cases de 0,5 m sur une arène de 100 m de demi-côté.
const OBST_CELL := 0.5
const HALF := 100.0
const GRID_SIZE := int(HALF / OBST_CELL) * 2  # = 400
const ENEMY_RADIUS := 0.45

## Constantes reprises du mouvement melee (enemy.gd).
const CROWD_EXACT_DIST := 6.0
const CONTACT_RANGE_MULT := 0.6

## Grille de masse : cases de 2 m sur la même arène.
const MASS_CELL := 2.0
const MASS_GRID_N := 100               # 200 / 2
const MASS_OFFSET := 50                # -100 → indice 0
const MASS_SIZE := MASS_GRID_N * MASS_GRID_N
const CROWD_NEIGHBOR_RANGE := MASS_CELL * 1.5
const CROWD_OWN_WEIGHT := 0.9
const CROWD_NEIGHBOR_WEIGHT := 0.5
const CROWD_MAX_PUSH := 2.0

## Niveau de détail : les ennemis simples à plus de LOD_FAR_DIST du héros peuvent
## sauter une image sur LOD_FAR_EVERY (delta × LOD_FAR_EVERY au tick suivant).
const LOD_FAR_DIST := 18.0
const LOD_FAR_EVERY := 2  # 1 désactive

## Version du cache de hauteurs copié (Terrain.cache_version change à chaque carte).
var _terrain_version := -1
var _obstacles := PackedByteArray()
var _obstacles_ready := false
var _obstacles_dirty := true

## Ennemis inscrits (tous des scripts enemy.gd exacts, non puppet, non boss).
var enemies: Array[EnemyScript] = []
var spawner: Node3D  # EnemySpawner parent

## Masse en données compactes (indice linéaire MASS_GRID_N × MASS_GRID_N).
var _mass_count := PackedInt32Array()
var _mass_sum_x := PackedFloat32Array()
var _mass_sum_z := PackedFloat32Array()
var _touched_cells := PackedInt32Array()
var _touched_marker := PackedByteArray()
var _dirs := PackedVector3Array()

## Ennemis non inscrits (boss, invités spéciaux) qui comptent dans la masse.
var _extras: Array[Node3D] = []
var _extra_timer := 0.0

## Grille à la demande pour separation() (uniquement si elle est appelée).
var _separation_grid := {}
var _separation_frame := -1

## Cache de terrain chargé une fois pour interpolation bilinéaire en ligne.
var _terrain_cache := PackedFloat32Array()
var _terrain_half := 0
var _terrain_n := 0
var _terrain_ready := false


func _ready() -> void:
	process_physics_priority = -10  # avant les projectiles (10)
	spawner = get_parent()
	set_process(false)
	_mass_count.resize(MASS_SIZE)
	_mass_count.fill(0)
	_mass_sum_x.resize(MASS_SIZE)
	_mass_sum_x.fill(0.0)
	_mass_sum_z.resize(MASS_SIZE)
	_mass_sum_z.fill(0.0)
	_touched_marker.resize(MASS_SIZE)
	_touched_marker.fill(0)
	_dirs.resize(MASS_SIZE)
	_dirs.fill(Vector3.ZERO)
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if get_tree() and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is StaticBody3D:
		_obstacles_dirty = true


func _update_extras() -> void:
	_extras.clear()
	if not is_instance_valid(spawner):
		return
	for child in spawner.get_children():
		if child is Node3D and child.is_in_group("enemies"):
			if child is EnemyScript and child.horde_index >= 0:
				continue  # déjè inscrit
			_extras.append(child as Node3D)


func _physics_process(delta: float) -> void:
	if not ENABLED or enemies.is_empty():
		return
	# Reconstruit la grille d'obstacles si besoin (décor ajouté).
	if _obstacles_dirty or not _obstacles_ready:
		var po := Prof.t()
		_rebuild_obstacles()
		Prof.add(&"horde_obstacles", po)
		_obstacles_dirty = false
		_obstacles_ready = true
	# Mise à jour périodique des ennemis non inscrits (boss, etc.).
	_extra_timer -= delta
	if _extra_timer <= 0.0:
		_extra_timer = 0.25
		_update_extras()
	# Reconstruction de la grille de masse et des directions.
	var pt := Prof.t()
	_rebuild_mass_grid()
	Prof.add(&"horde_grille", pt)
	pt = Prof.t()
	_update_cell_dirs()
	Prof.add(&"horde_cells", pt)

	# Préparation du cache de terrain (une seule fois, lecture directe ensuite).
	if not _terrain_ready or _terrain_version != Terrain.cache_version:
		_terrain_cache = Terrain.get_cache_data()
		_terrain_half = Terrain.HALF
		_terrain_n = _terrain_half * 2 + 1
		_terrain_ready = true
		_terrain_version = Terrain.cache_version

	var use_local: bool = spawner.transform == Transform3D.IDENTITY
	var frame: int = Engine.get_physics_frames()

	# Boucle sur les ennemis.
	pt = Prof.t()
	var i := 0
	while i < enemies.size():
		var enemy: EnemyScript = enemies[i]
		if not is_instance_valid(enemy):
			_remove_at(i)
			continue

		# --- Etats rares : appels de fonctions acceptables ---
		if enemy.spawn_time > 0.0:
			_process_spawn(enemy, delta)
			i += 1
			continue
		if enemy.status_frozen:
			_process_frozen(enemy, delta)
			i += 1
			continue

		# --- _tick_act inline (commun à tous) ---
		if enemy._act_time > 0.0:
			enemy._act_time -= delta
			if enemy._act_time <= 0.0 and enemy._anim and enemy.health > 0.0:
				enemy._anim.play(enemy._move_anim, 0.2)
				enemy._anim.speed_scale = clampf(enemy.move_speed / enemy._ref_speed, 0.6, 2.2)

		# Reciblage multijoueur inline (rare : 0,4 s par ennemi)
		if Net.active:
			enemy._retarget_timer -= delta
			if enemy._retarget_timer <= 0.0:
				enemy._retarget_timer = 0.4
				enemy._target = enemy.nearest_hero(enemy.global_position)

		# Comportement spécial : délègue à _behave, reste rare.
		if enemy.behavior != "melee" and is_instance_valid(enemy._target):
			if _process_special(enemy, delta):
				i += 1
				continue

		# ---------- POURSUITE SIMPLE INLINE ----------
		var pos: Vector3
		if use_local:
			pos = enemy.position
		else:
			pos = enemy.global_position

		var target: Node3D = enemy._target
		var dist_sq: float = INF
		var target_dist: float = -1.0
		var to_target := Vector3.ZERO
		if is_instance_valid(target):
			to_target = target.global_position - pos
			to_target.y = 0.0
			dist_sq = to_target.length_squared()
			if dist_sq <= CROWD_EXACT_DIST * CROWD_EXACT_DIST:
				target_dist = sqrt(dist_sq)

		# LOD : un ennemi simple sur deux peut sauter ce tick s'il est loin.
		if LOD_FAR_EVERY > 1 and dist_sq > LOD_FAR_DIST * LOD_FAR_DIST \
				and ((frame + enemy.horde_index) % LOD_FAR_EVERY) != 0:
			# On saute tout ce tick : pas de mouvement, pas de cooldown, pas de recul.
			i += 1
			continue
		# Tick traité pour un monstre lointain : il rattrape les ticks sautés.
		var dt: float = delta
		if LOD_FAR_EVERY > 1 and dist_sq > LOD_FAR_DIST * LOD_FAR_DIST:
			dt = delta * LOD_FAR_EVERY

		enemy._cooldown -= dt

		# Masse : indice de case (réutilisé pour direction et poussée)
		var cix := floori(pos.x / MASS_CELL) + MASS_OFFSET
		var ciz := floori(pos.z / MASS_CELL) + MASS_OFFSET
		cix = clampi(cix, 0, MASS_GRID_N - 1)
		ciz = clampi(ciz, 0, MASS_GRID_N - 1)
		var self_idx := cix + ciz * MASS_GRID_N

		# Direction partagée ou exacte
		var dir := Vector3.ZERO
		if is_instance_valid(target):
			if target_dist >= 0.0:  # <= CROWD_EXACT_DIST
				if target_dist > 0.05:
					dir = to_target / target_dist
			else:
				dir = _dirs[self_idx]
				if dir == Vector3.ZERO:
					target_dist = sqrt(dist_sq)
					if target_dist > 0.05:
						dir = to_target / target_dist
				else:
					target_dist = sqrt(dist_sq)  # distance réelle (LOD, contact lointain)

		# ----- Poussée de masse inline (case propre + 4 voisines orthogonales) -----
		var push_x := 0.0
		var push_z := 0.0
		var count: int = _mass_count[self_idx]
		if count > 1:
			var cx: float = _mass_sum_x[self_idx] / float(count)
			var cz: float = _mass_sum_z[self_idx] / float(count)
			var dx: float = pos.x - cx
			var dz: float = pos.z - cz
			var pd: float = sqrt(dx * dx + dz * dz)
			if pd > 0.01:
				var strength: float = enemy.spacing * CROWD_OWN_WEIGHT * minf(float(count), 5.0) * clampf(1.0 - pd / MASS_CELL, 0.0, 1.0)
				var inv: float = 1.0 / pd
				push_x += dx * inv * strength
				push_z += dz * inv * strength
		# 4 voisines orthogonales
		for di in range(4):
			var nx: int
			var nz: int
			match di:
				0: nx = cix + 1; nz = ciz
				1: nx = cix - 1; nz = ciz
				2: nx = cix; nz = ciz + 1
				3: nx = cix; nz = ciz - 1
			if nx < 0 or nx >= MASS_GRID_N or nz < 0 or nz >= MASS_GRID_N:
				continue
			var nidx: int = nx + nz * MASS_GRID_N
			var ncount: int = _mass_count[nidx]
			if ncount == 0:
				continue
			var cx2: float = _mass_sum_x[nidx] / float(ncount)
			var cz2: float = _mass_sum_z[nidx] / float(ncount)
			var dx2: float = pos.x - cx2
			var dz2: float = pos.z - cz2
			var pd2: float = sqrt(dx2 * dx2 + dz2 * dz2)
			if pd2 < CROWD_NEIGHBOR_RANGE and pd2 > 0.01:
				var strength2: float = enemy.spacing * CROWD_NEIGHBOR_WEIGHT * minf(float(ncount), 8.0) * clampf(1.0 - pd2 / CROWD_NEIGHBOR_RANGE, 0.0, 1.0)
				var inv2: float = 1.0 / pd2
				push_x += dx2 * inv2 * strength2
				push_z += dz2 * inv2 * strength2
		# Cap de la poussée
		var push_len_sq: float = push_x * push_x + push_z * push_z
		if push_len_sq > 0.0:
			var limit: float = enemy.spacing * CROWD_MAX_PUSH
			if push_len_sq > limit * limit:
				var scale: float = limit / sqrt(push_len_sq)
				push_x *= scale
				push_z *= scale

		# ----- Recul inline (amorti) -----
		var knock_x: float = enemy._knock.x
		var knock_z: float = enemy._knock.z
		var knock_len_sq: float = knock_x * knock_x + knock_z * knock_z
		var knock_changed := false
		if knock_len_sq > 0.000001:
			var decay: float = 30.0 * dt
			var knock_len: float = sqrt(knock_len_sq)
			if knock_len <= decay:
				knock_x = 0.0
				knock_z = 0.0
			else:
				var k: float = 1.0 - decay / knock_len
				knock_x *= k
				knock_z *= k
			knock_changed = true

		# ----- Vitesse -----
		var vel_x: float
		var vel_z: float
		var speed: float = enemy.move_speed
		if enemy.slow_time > 0.0:
			enemy.slow_time -= dt
			speed *= enemy.slow_factor
		if target_dist >= 0.0 and target_dist <= enemy.contact_range * CONTACT_RANGE_MULT:
			speed = 0.0
		if dir != Vector3.ZERO:
			vel_x = dir.x * speed + knock_x + push_x
			vel_z = dir.z * speed + knock_z + push_z
			# Rotation seulement si l'angle change d'au moins ~2°
			var desired_yaw: float = atan2(-dir.x, -dir.z)
			var yaw_diff: float = absf(wrapf(desired_yaw - enemy.rotation.y, -PI, PI))
			if yaw_diff > 0.0349:
				enemy.rotation.y = desired_yaw
		else:
			vel_x = knock_x + push_x
			vel_z = knock_z + push_z

		# ----- Déplacement avec obstacles inline -----
		var old_x := pos.x
		var old_z := pos.z
		var new_x := old_x + vel_x * dt
		var new_z := old_z + vel_z * dt

		# Test ancienne position bloquée
		var old_blocked := false
		if old_x < -HALF or old_x > HALF or old_z < -HALF or old_z > HALF:
			old_blocked = true
		else:
			var oix := floori((old_x + HALF) / OBST_CELL)
			var oiz := floori((old_z + HALF) / OBST_CELL)
			oix = clampi(oix, 0, GRID_SIZE - 1)
			oiz = clampi(oiz, 0, GRID_SIZE - 1)
			old_blocked = _obstacles[oix + oiz * GRID_SIZE] == 1

		# Test nouvelle position bloquée
		var new_blocked := false
		if new_x < -HALF or new_x > HALF or new_z < -HALF or new_z > HALF:
			new_blocked = true
		else:
			var nix := floori((new_x + HALF) / OBST_CELL)
			var niz := floori((new_z + HALF) / OBST_CELL)
			nix = clampi(nix, 0, GRID_SIZE - 1)
			niz = clampi(niz, 0, GRID_SIZE - 1)
			new_blocked = _obstacles[nix + niz * GRID_SIZE] == 1

		if old_blocked or not new_blocked:
			pos.x = new_x
			pos.z = new_z
		else:
			# Essai axe X seul
			var x_blocked := false
			if new_x < -HALF or new_x > HALF or old_z < -HALF or old_z > HALF:
				x_blocked = true
			else:
				var xix := floori((new_x + HALF) / OBST_CELL)
				var xiz := floori((old_z + HALF) / OBST_CELL)
				xix = clampi(xix, 0, GRID_SIZE - 1)
				xiz = clampi(xiz, 0, GRID_SIZE - 1)
				x_blocked = _obstacles[xix + xiz * GRID_SIZE] == 1
			if not x_blocked:
				pos.x = new_x
			else:
				# Essai axe Z seul
				var z_blocked := false
				if old_x < -HALF or old_x > HALF or new_z < -HALF or new_z > HALF:
					z_blocked = true
				else:
					var zix := floori((old_x + HALF) / OBST_CELL)
					var ziz := floori((new_z + HALF) / OBST_CELL)
					zix = clampi(zix, 0, GRID_SIZE - 1)
					ziz = clampi(ziz, 0, GRID_SIZE - 1)
					z_blocked = _obstacles[zix + ziz * GRID_SIZE] == 1
				if not z_blocked:
					pos.z = new_z

		# ----- Hauteur du sol (bilinéaire inline) -----
		var hx: float = pos.x + _terrain_half
		var hz: float = pos.z + _terrain_half
		var hix := floori(hx)
		var hiz := floori(hz)
		hix = clampi(hix, 0, _terrain_n - 2)
		hiz = clampi(hiz, 0, _terrain_n - 2)
		var tx: float = hx - hix
		var tz: float = hz - hiz
		var h_index: int = hix + hiz * _terrain_n
		var h00: float = _terrain_cache[h_index]
		var h10: float = _terrain_cache[h_index + 1]
		var h01: float = _terrain_cache[h_index + _terrain_n]
		var h11: float = _terrain_cache[h_index + _terrain_n + 1]
		var ground_y: float = h00 + (h10 - h00) * tx + (h01 - h00) * tz + (h00 - h10 - h01 + h11) * tx * tz

		pos.y = ground_y

		# ----- Écritures finales -----
		enemy.velocity = Vector3(vel_x, 0.0, vel_z)
		if knock_changed:
			enemy._knock = Vector3(knock_x, 0.0, knock_z)
		if use_local:
			enemy.position = pos
		else:
			enemy.global_position = pos

		# ----- Contact avec le joueur (tests rares) -----
		if target_dist >= 0.0 and target_dist < enemy.contact_range and enemy._cooldown <= 0.0:
			if is_instance_valid(target):
				var dy: float = target.global_position.y - pos.y
				if dy < enemy.hit_height and dy > -enemy.hit_height and target.is_in_group("player"):
					target.take_damage(enemy.contact_damage)
					enemy._cooldown = enemy.damage_cooldown

		i += 1

	Prof.add(&"horde_boucle", pt)


## Retire l'ennemi à l'index i par échange avec le dernier, O(1), et met à jour l'index de l'élément déplacé.
func _remove_at(i: int) -> void:
	var last := enemies.size() - 1
	if i != last:
		var moved: EnemyScript = enemies[last]
		enemies[i] = moved
		moved.horde_index = i
	enemies.pop_back()


func register(enemy: Node3D) -> void:
	if not ENABLED:
		return
	var e := enemy as EnemyScript
	if e == null:
		return
	e.horde_index = enemies.size()
	enemies.append(e)
	e.set_physics_process(false)


func unregister(enemy: Node3D) -> void:
	var i: int = enemy.horde_index
	if i >= 0 and i < enemies.size():
		var last := enemies.size() - 1
		if i != last:
			var moved: EnemyScript = enemies[last]
			enemies[i] = moved
			moved.horde_index = i
		enemies.pop_back()
		enemy.horde_index = -1


func has_active_enemies() -> bool:
	return enemies.size() > 0


## Déplacement horizontal avec glissement sur les obstacles (utilisé par les branches rares).
func _move_with_obstacles(enemy: EnemyScript, delta: float) -> void:
	var pos: Vector3 = enemy.global_position
	var old_x := pos.x
	var old_z := pos.z
	var new_x := old_x + enemy.velocity.x * delta
	var new_z := old_z + enemy.velocity.z * delta
	if blocked(old_x, old_z) or not blocked(new_x, new_z):
		pos.x = new_x
		pos.z = new_z
	else:
		# Essai X seul puis Z seul.
		if not blocked(new_x, old_z):
			pos.x = new_x
		elif not blocked(old_x, new_z):
			pos.z = new_z
		# sinon reste sur place
	enemy.global_position = pos


# ---------- branches rares ----------

func _process_spawn(enemy: EnemyScript, delta: float) -> void:
	enemy.spawn_time -= delta
	enemy.velocity = Vector3.ZERO
	if enemy.spawn_time <= 0.0 and enemy._anim:
		enemy._anim.play(enemy._move_anim, 0.2)
		enemy._anim.speed_scale = clampf(enemy.move_speed / enemy._ref_speed, 0.6, 2.2)
	var g := Terrain.height_fast(enemy.global_position.x, enemy.global_position.z)
	enemy.global_position.y = g


func _process_frozen(enemy: EnemyScript, delta: float) -> void:
	enemy.velocity = Vector3.ZERO
	enemy.status_frozen_time -= delta
	if enemy.status_frozen_time <= 0.0:
		enemy.status_frozen = false
		enemy.slow_factor = 1.0
		enemy.slow_time = 0.0
	var g := Terrain.height_fast(enemy.global_position.x, enemy.global_position.z)
	enemy.global_position.y = g


func _process_special(enemy: EnemyScript, delta: float) -> bool:
	if enemy._behave(delta):
		enemy._cooldown -= delta
		enemy._knock = enemy._knock.move_toward(Vector3.ZERO, 30.0 * delta)
		enemy.velocity.x += enemy._knock.x
		enemy.velocity.z += enemy._knock.z
		_move_with_obstacles(enemy, delta)
		var ground_y := Terrain.height_fast(enemy.global_position.x, enemy.global_position.z)
		enemy.global_position.y = ground_y
		enemy.velocity.y = 0.0
		return true
	return false


# ---------- grille d'obstacles ----------

## Remplit la grille en rastérisant les formes de collision du décor.
func _rebuild_obstacles() -> void:
	var n := GRID_SIZE
	_obstacles.resize(n * n)
	_obstacles.fill(0)
	# Parcours tous les StaticBody3D avec collision_layer & 1 (hors sol, couche 16).
	var bodies := get_tree().root.find_children("*", "StaticBody3D", true, false)
	for body in bodies:
		if body.collision_layer & 1 == 0:
			continue
		for child in body.get_children():
			if child is CollisionShape3D and not child.disabled:
				_rasterize_shape(child as CollisionShape3D)
	# Même en cas d'échec, on ne reconstruit pas à chaque tick.
	_obstacles_ready = true


## Rastérise une forme selon son type concret.
func _rasterize_shape(shape: CollisionShape3D) -> void:
	var gt := shape.global_transform
	var shape_3d := shape.shape
	if shape_3d is BoxShape3D:
		_rasterize_box(gt, shape_3d as BoxShape3D)
	elif shape_3d is CylinderShape3D or shape_3d is SphereShape3D or shape_3d is CapsuleShape3D:
		_rasterize_disk(gt, shape_3d as Shape3D)
	else:
		# Forme inconnue : on utilise l'AABB de son maillage de debug.
		var debug_mesh := shape_3d.get_debug_mesh()
		if debug_mesh:
			var aabb: AABB = gt * debug_mesh.get_aabb()
			_rasterize_aabb(aabb)


## Rastérise une boîte orientée : teste chaque centre de case dans le rectangle
## XZ gonflé de ENEMY_RADIUS, en ne parcourant que son AABB.
func _rasterize_box(gt: Transform3D, box: BoxShape3D) -> void:
	var half := box.size * 0.5
	# Coins locaux transformés pour connaître l'AABB réel.
	var corners: Array[Vector3] = []
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				corners.append(gt * Vector3(half.x * sx, half.y * sy, half.z * sz))
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	var min_z := INF
	var max_z := -INF
	for c in corners:
		min_x = minf(min_x, c.x)
		max_x = maxf(max_x, c.x)
		min_y = minf(min_y, c.y)
		max_y = maxf(max_y, c.y)
		min_z = minf(min_z, c.z)
		max_z = maxf(max_z, c.z)
	# Filtre de hauteur.
	var center := gt.origin
	var ground_y := Terrain.height_fast(center.x, center.z)
	if max_y < ground_y + 0.3:
		return
	if min_y > ground_y + 2.0:
		return
	# Empreinte gonflée.
	min_x -= ENEMY_RADIUS
	max_x += ENEMY_RADIUS
	min_z -= ENEMY_RADIUS
	max_z += ENEMY_RADIUS
	# Indices de l'AABB.
	var ix0 := floori((min_x + HALF) / OBST_CELL)
	var ix1 := floori((max_x + HALF) / OBST_CELL)
	var iz0 := floori((min_z + HALF) / OBST_CELL)
	var iz1 := floori((max_z + HALF) / OBST_CELL)
	ix0 = clampi(ix0, 0, GRID_SIZE - 1)
	ix1 = clampi(ix1, 0, GRID_SIZE - 1)
	iz0 = clampi(iz0, 0, GRID_SIZE - 1)
	iz1 = clampi(iz1, 0, GRID_SIZE - 1)
	# Transformation inverse pour tester le centre de chaque case.
	var inv := gt.affine_inverse()
	for ix in range(ix0, ix1 + 1):
		for iz in range(iz0, iz1 + 1):
			var wx := ix * OBST_CELL - HALF + OBST_CELL * 0.5
			var wz := iz * OBST_CELL - HALF + OBST_CELL * 0.5
			var local: Vector3 = inv * Vector3(wx, 0.0, wz)
			if absf(local.x) <= half.x + ENEMY_RADIUS and absf(local.z) <= half.z + ENEMY_RADIUS:
				_obstacles[ix + iz * GRID_SIZE] = 1


## Rastérise un disque (cylindre, sphère ou capsule) : rayon + ENEMY_RADIUS.
func _rasterize_disk(gt: Transform3D, shape_3d: Shape3D) -> void:
	var radius := 0.0
	var height := 0.0
	if shape_3d is CylinderShape3D:
		var cyl := shape_3d as CylinderShape3D
		radius = cyl.radius
		height = cyl.height
	elif shape_3d is SphereShape3D:
		var sph := shape_3d as SphereShape3D
		radius = sph.radius
		height = sph.radius * 2.0
	elif shape_3d is CapsuleShape3D:
		var cap := shape_3d as CapsuleShape3D
		radius = cap.radius
		height = cap.height + cap.radius * 2.0  # hauteur totale
	var center := gt.origin
	var bottom_y := center.y - height * 0.5
	var top_y := center.y + height * 0.5
	var ground_y := Terrain.height_fast(center.x, center.z)
	if top_y < ground_y + 0.3:
		return
	if bottom_y > ground_y + 2.0:
		return
	var r_final := radius + ENEMY_RADIUS
	var min_x := center.x - r_final
	var max_x := center.x + r_final
	var min_z := center.z - r_final
	var max_z := center.z + r_final
	var ix0 := floori((min_x + HALF) / OBST_CELL)
	var ix1 := floori((max_x + HALF) / OBST_CELL)
	var iz0 := floori((min_z + HALF) / OBST_CELL)
	var iz1 := floori((max_z + HALF) / OBST_CELL)
	ix0 = clampi(ix0, 0, GRID_SIZE - 1)
	ix1 = clampi(ix1, 0, GRID_SIZE - 1)
	iz0 = clampi(iz0, 0, GRID_SIZE - 1)
	iz1 = clampi(iz1, 0, GRID_SIZE - 1)
	for ix in range(ix0, ix1 + 1):
		for iz in range(iz0, iz1 + 1):
			var wx := ix * OBST_CELL - HALF + OBST_CELL * 0.5
			var wz := iz * OBST_CELL - HALF + OBST_CELL * 0.5
			var dx := wx - center.x
			var dz := wz - center.z
			if dx * dx + dz * dz <= r_final * r_final:
				_obstacles[ix + iz * GRID_SIZE] = 1


## Rastérise un AABB générique (forme inconnue).
func _rasterize_aabb(aabb: AABB) -> void:
	var center: Vector3 = aabb.get_center()
	# Dalle géante (ancien sol de l'arène) : ce n'est pas un obstacle.
	if aabb.size.x > 60.0 and aabb.size.z > 60.0:
		return
	var min_x := aabb.position.x - ENEMY_RADIUS
	var max_x := aabb.position.x + aabb.size.x + ENEMY_RADIUS
	var min_z := aabb.position.z - ENEMY_RADIUS
	var max_z := aabb.position.z + aabb.size.z + ENEMY_RADIUS
	var top_y := aabb.position.y + aabb.size.y
	var bottom_y := aabb.position.y
	var ground_y := Terrain.height_fast(center.x, center.z)
	if top_y < ground_y + 0.3:
		return
	if bottom_y > ground_y + 2.0:
		return
	var ix0 := floori((min_x + HALF) / OBST_CELL)
	var ix1 := floori((max_x + HALF) / OBST_CELL)
	var iz0 := floori((min_z + HALF) / OBST_CELL)
	var iz1 := floori((max_z + HALF) / OBST_CELL)
	ix0 = clampi(ix0, 0, GRID_SIZE - 1)
	ix1 = clampi(ix1, 0, GRID_SIZE - 1)
	iz0 = clampi(iz0, 0, GRID_SIZE - 1)
	iz1 = clampi(iz1, 0, GRID_SIZE - 1)
	for ix in range(ix0, ix1 + 1):
		for iz in range(iz0, iz1 + 1):
			_obstacles[ix + iz * GRID_SIZE] = 1


## Vrai si la case (x,z) est bloquée par un obstacle ou hors de l'arène.
func blocked(x: float, z: float) -> bool:
	if x < -HALF or x > HALF or z < -HALF or z > HALF:
		return true  # hors arène = bloqué
	var ix := floori((x + HALF) / OBST_CELL)
	var iz := floori((z + HALF) / OBST_CELL)
	ix = clampi(ix, 0, GRID_SIZE - 1)
	iz = clampi(iz, 0, GRID_SIZE - 1)
	return _obstacles[ix + iz * GRID_SIZE] == 1


# ---------- grille de masse ----------

## Indice linéaire d'une position monde dans la grille de masse.
func _mass_index(pos: Vector3) -> int:
	var ix := floori(pos.x / MASS_CELL) + MASS_OFFSET
	var iz := floori(pos.z / MASS_CELL) + MASS_OFFSET
	ix = clampi(ix, 0, MASS_GRID_N - 1)
	iz = clampi(iz, 0, MASS_GRID_N - 1)
	return ix + iz * MASS_GRID_N


## Reconstruit la grille de masse à partir des ennemis inscrits et des extras.
func _rebuild_mass_grid() -> void:
	# Remise à zéro des cases touchées au tick précédent.
	for idx in _touched_cells:
		_mass_count[idx] = 0
		_mass_sum_x[idx] = 0.0
		_mass_sum_z[idx] = 0.0
		_dirs[idx] = Vector3.ZERO
		_touched_marker[idx] = 0
	_touched_cells.clear()
	# Remplissage.
	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		var p: Vector3 = enemy.global_position
		var idx := _mass_index(p)
		_mass_count[idx] += 1
		_mass_sum_x[idx] += p.x
		_mass_sum_z[idx] += p.z
		if _touched_marker[idx] == 0:
			_touched_marker[idx] = 1
			_touched_cells.append(idx)
	for extra in _extras:
		if not is_instance_valid(extra):
			continue
		var p: Vector3 = extra.global_position
		var idx := _mass_index(p)
		_mass_count[idx] += 1
		_mass_sum_x[idx] += p.x
		_mass_sum_z[idx] += p.z
		if _touched_marker[idx] == 0:
			_touched_marker[idx] = 1
			_touched_cells.append(idx)


## Calcule la direction partagée de chaque case touchée vers le héros vivant le plus proche.
func _update_cell_dirs() -> void:
	var heroes: Array[Node3D] = []
	if Net.active:
		for h in get_tree().get_nodes_in_group("heroes"):
			var hero := h as Node3D
			if hero and not hero.get("is_dead"):
				heroes.append(hero)
	else:
		var player := get_tree().get_first_node_in_group("player")
		if player:
			heroes.append(player as Node3D)
	if heroes.is_empty():
		return
	for idx in _touched_cells:
		var count: int = _mass_count[idx]
		if count <= 0:
			continue
		var center := Vector3(_mass_sum_x[idx] / float(count), 0.0, _mass_sum_z[idx] / float(count))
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
				_dirs[idx] = dir


## Direction partagée de la case (masse).
func cell_dir_from_grid(pos: Vector3) -> Vector3:
	return _dirs[_mass_index(pos)]


## Poussée de masse O(1) : lit les masses compactes (version API, non inline).
func crowd_push_from_mass(enemy: Node3D, radius: float) -> Vector3:
	var p: Vector3 = enemy.global_position
	var cix := floori(p.x / MASS_CELL) + MASS_OFFSET
	var ciz := floori(p.z / MASS_CELL) + MASS_OFFSET
	cix = clampi(cix, 0, MASS_GRID_N - 1)
	ciz = clampi(ciz, 0, MASS_GRID_N - 1)
	var self_idx := cix + ciz * MASS_GRID_N
	var push := Vector3.ZERO
	# Case propre.
	var count := _mass_count[self_idx]
	if count > 1:
		var centroid := Vector3(_mass_sum_x[self_idx] / float(count), 0.0, _mass_sum_z[self_idx] / float(count))
		var to_enemy := p - centroid
		to_enemy.y = 0.0
		var dist := to_enemy.length()
		if dist > 0.01:
			var strength := radius * CROWD_OWN_WEIGHT * minf(float(count), 5.0) * clampf(1.0 - dist / MASS_CELL, 0.0, 1.0)
			push += to_enemy / dist * strength
	# Cases voisines.
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if dx == 0 and dz == 0:
				continue
			var nx := cix + dx
			var nz := ciz + dz
			if nx < 0 or nx >= MASS_GRID_N or nz < 0 or nz >= MASS_GRID_N:
				continue
			var nidx := nx + nz * MASS_GRID_N
			var ncount := _mass_count[nidx]
			if ncount == 0:
				continue
			var centroid := Vector3(_mass_sum_x[nidx] / float(ncount), 0.0, _mass_sum_z[nidx] / float(ncount))
			var to_centroid := p - centroid
			to_centroid.y = 0.0
			var dist := to_centroid.length()
			if dist < CROWD_NEIGHBOR_RANGE and dist > 0.01:
				var strength := radius * CROWD_NEIGHBOR_WEIGHT * minf(float(ncount), 8.0) * clampf(1.0 - dist / CROWD_NEIGHBOR_RANGE, 0.0, 1.0)
				push += to_centroid / dist * strength
	var limit := radius * CROWD_MAX_PUSH
	if push.length() > limit:
		push = push.normalized() * limit
	return push


## Séparation à la demande : reconstruit la grille une fois par tick si appelée.
func separation_from_grid(enemy: Node3D, radius: float) -> Vector3:
	var frame := Engine.get_physics_frames()
	if frame != _separation_frame:
		_separation_frame = frame
		_separation_grid.clear()
		for e in enemies:
			if not is_instance_valid(e):
				continue
			var p: Vector3 = e.global_position
			var key := Vector2i(floori(p.x / MASS_CELL), floori(p.z / MASS_CELL))
			if _separation_grid.has(key):
				_separation_grid[key].append(e)
			else:
				_separation_grid[key] = [e]
		for e in _extras:
			if not is_instance_valid(e):
				continue
			var p: Vector3 = e.global_position
			var key := Vector2i(floori(p.x / MASS_CELL), floori(p.z / MASS_CELL))
			if _separation_grid.has(key):
				_separation_grid[key].append(e)
			else:
				_separation_grid[key] = [e]
	var p_enemy := enemy.global_position
	var c := Vector2i(floori(p_enemy.x / MASS_CELL), floori(p_enemy.z / MASS_CELL))
	var push := Vector3.ZERO
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var key := c + Vector2i(dx, dz)
			if not _separation_grid.has(key):
				continue
			for other in _separation_grid[key]:
				if other == enemy or not is_instance_valid(other):
					continue
				var d: Vector3 = p_enemy - other.global_position
				d.y = 0.0
				var l: float = d.length()
				if l < radius and l > 0.001:
					push += d / l * (radius - l)
	return push
