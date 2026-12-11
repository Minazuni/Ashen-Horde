extends Node3D
## Tous les projectiles des héros (les siens et ceux des alliés), gérés en bloc.
##
## Avant : chaque braise, carreau, hache ou couteau était un nœud Area3D avec son
## maillage et ses particules. En fin de partie (des centaines de tirs en vol, et ceux
## des 3 alliés rejoués en plus), les nœuds et la physique faisaient tomber le jeu
## sous les 10 images/s. Ici, un projectile n'est qu'une ligne de tableaux :
## - déplacement, guidage et durée de vie calculés dans une seule boucle ;
## - contacts testés contre une grille des ennemis (cases de CELL m), sans physique ;
## - affichage par instanciation GPU : un MultiMeshInstance3D par apparence
##   (un seul appel de dessin pour toutes les braises d'une même couleur).
##
## Créé par main.gd ; les armes appellent `spawn(...)` (voir auto_weapon.gd).

const Terrain := preload("res://scripts/terrain.gd")
const Elements := preload("res://scripts/elements.gd")
const GroundFire := preload("res://scripts/ground_fire.gd")
const CELL := 2.0
## Rayon du projectile (l'ancienne sphère de collision).
const RADIUS := 0.3
## Taille des tampons d'affichage (agrandis au besoin).
const START_CAPACITY := 256

## Une apparence : ses maillages instanciés et les transformations propres à chaque pièce.
class Look:
	var parts: Array[MultiMeshInstance3D] = []
	var part_xforms: Array[Transform3D] = []
	## Transformation de base du modèle (retournement, échelle).
	var base := Transform3D.IDENTITY
	## Braise : étirée dans le sens du mouvement (fait office de traînée).
	var stretch := 1.0
	var count := 0
	## Une seule pièce sans décalage : on écrit l'orientation directement.
	var simple := true

var _looks := {}
var _look_list: Array[Look] = []

# Projectiles actifs (tableaux parallèles, retrait par échange avec le dernier).
var _pos := PackedVector3Array()
var _dir := PackedVector3Array()
var _speed := PackedFloat32Array()
var _damage := PackedFloat32Array()
var _knock := PackedFloat32Array()
var _life := PackedFloat32Array()
var _elem := PackedByteArray()
var _alt := PackedFloat32Array()
var _homing := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _angle := PackedFloat32Array()
var _pierce := PackedInt32Array()
var _look := PackedInt32Array()
var _cosmetic := PackedByteArray()
## Coup critique du projectile (Guillotine).
var _crit := PackedByteArray()
## Légendaire Cœur de magma : crée une flaque à la fin (au plus une par projectile).
var _magma := PackedByteArray()
## Cœur du Bastion : bonus de dégâts si la cible brûle (mythique).
var _heart_bonus := PackedByteArray()
## Marque si le projectile est un rebond (ne rebondit plus).
var _rebounded := PackedByteArray()
## Fusion Tempête d'acier : rang (-1 = inactive).
static var steel_storm_rank := -1
## Phylactère : appelé avec la position quand un projectile tue (arme du joueur local).
var on_kill := Callable()
## Appelé après chaque dégât non cosmétique : (enemy, pos, index_projectile).
var on_hit := Callable()
## Ennemis déjà touchés (projectiles perforants seulement), et cible du guidage.
var _hits: Array = []
var _targets: Array = []
var _seek := PackedFloat32Array()
## Orientation affichée (apparence comprise), recalculée seulement si elle change
## (guidage, rotation sur soi) ; hauteur du sol sous le projectile, relue 1 image sur 3.
var _basis: Array[Basis] = []
var _ground := PackedFloat32Array()
var _tick := 0
## Ennemis relevés pour l'image en cours (voir _build_grid).
var _e_nodes: Array = []
var _e_pos := PackedVector3Array()
var _e_size := PackedFloat32Array()

var _grid := {}


func _ready() -> void:
	add_to_group("projectile_system")
	process_physics_priority = 10  # après le déplacement des ennemis


func active_count() -> int:
	return _pos.size()


## Apparence d'un tir : `key` l'identifie ; `build` crée le modèle la première fois
## (Node3D contenant des MeshInstance3D), ou null pour une braise de couleur `material`.
func look_index(key: String, model: Node3D, material: Material, base := Transform3D.IDENTITY) -> int:
	if _looks.has(key):
		return _looks[key]
	var look := Look.new()
	look.base = base
	if model:
		add_child(model)  # pour lire les transformations globales des pièces
		model.transform = Transform3D.IDENTITY
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = mi.mesh.duplicate()
			for s in mesh.get_surface_count():
				var mat: Material = mi.get_active_material(s)
				if mat:
					mesh.surface_set_material(s, mat)
			look.parts.append(_multimesh(mesh))
			look.part_xforms.append(model.global_transform.affine_inverse() * mi.global_transform)
		remove_child(model)
		model.queue_free()
	else:
		var sphere := SphereMesh.new()
		sphere.radius = 0.13
		sphere.height = 0.26
		sphere.radial_segments = 10
		sphere.rings = 5
		sphere.material = material
		look.parts.append(_multimesh(sphere))
		look.part_xforms.append(Transform3D.IDENTITY)
		look.stretch = 2.2
	look.simple = look.parts.size() == 1 and look.part_xforms[0].origin.is_zero_approx()
	if look.simple:
		look.base = look.base * look.part_xforms[0]
	_look_list.append(look)
	_looks[key] = _look_list.size() - 1
	return _looks[key]


func _multimesh(mesh: Mesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = START_CAPACITY
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Les projectiles sont partout autour du joueur : pas de découpage par boîte.
	mmi.custom_aabb = AABB(Vector3(-1000, -100, -1000), Vector3(2000, 400, 2000))
	add_child(mmi)
	return mmi


## Orientation affichée d'un projectile : direction, rotation sur soi, apparence.
func _orient(look_i: int, dir: Vector3, angle: float) -> Basis:
	var look: Look = _look_list[look_i]
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	var b := Basis.looking_at(dir, up)
	if look.stretch != 1.0:
		b = b * Basis.from_scale(Vector3(1.0, 1.0, look.stretch))
	if angle != 0.0:
		b = b * Basis(Vector3.RIGHT, -angle)
	return b * look.base.basis


## Lance un projectile. `cosmetic` : tir d'un allié rejoué pour l'image (aucun dégât).
func spawn(origin: Vector3, direction: Vector3, look: int, speed: float, damage: float,
		pierce: int, knockback: float, homing := 0.0, spin := 0.0, cosmetic := false,
		lifetime := 2.0, is_crit := false, element := "", magma := false,
		heart_bonus := false, rebounded := false) -> void:
	_pos.append(origin)
	_dir.append(direction.normalized())
	_speed.append(speed)
	_damage.append(damage)
	_knock.append(knockback)
	_life.append(lifetime)
	var g := Terrain.height(origin.x, origin.z)
	_alt.append(origin.y - g)
	_ground.append(g)
	_homing.append(homing)
	_spin.append(spin)
	_angle.append(0.0)
	_pierce.append(pierce)
	_look.append(look)
	_cosmetic.append(1 if cosmetic else 0)
	_crit.append(1 if is_crit else 0)
	_magma.append(1 if magma else 0)
	_heart_bonus.append(1 if heart_bonus else 0)
	_rebounded.append(1 if rebounded else 0)
	_elem.append(Elements.element_code(element))
	_hits.append(null)
	_targets.append(null)
	_seek.append(0.0)
	_basis.append(_orient(look, direction.normalized(), 0.0))


func _remove(i: int) -> void:
	var last := _pos.size() - 1
	if i != last:
		_pos[i] = _pos[last]
		_dir[i] = _dir[last]
		_speed[i] = _speed[last]
		_damage[i] = _damage[last]
		_knock[i] = _knock[last]
		_life[i] = _life[last]
		_alt[i] = _alt[last]
		_homing[i] = _homing[last]
		_spin[i] = _spin[last]
		_angle[i] = _angle[last]
		_pierce[i] = _pierce[last]
		_look[i] = _look[last]
		_cosmetic[i] = _cosmetic[last]
		_crit[i] = _crit[last]
		_magma[i] = _magma[last]
		_heart_bonus[i] = _heart_bonus[last]
		_rebounded[i] = _rebounded[last]
		_elem[i] = _elem[last]
		_hits[i] = _hits[last]
		_targets[i] = _targets[last]
		_seek[i] = _seek[last]
		_basis[i] = _basis[last]
		_ground[i] = _ground[last]
	_pos.resize(last)
	_dir.resize(last)
	_speed.resize(last)
	_damage.resize(last)
	_knock.resize(last)
	_life.resize(last)
	_alt.resize(last)
	_homing.resize(last)
	_spin.resize(last)
	_angle.resize(last)
	_pierce.resize(last)
	_look.resize(last)
	_cosmetic.resize(last)
	_crit.resize(last)
	_magma.resize(last)
	_heart_bonus.resize(last)
	_rebounded.resize(last)
	_elem.resize(last)
	_hits.resize(last)
	_targets.resize(last)
	_seek.resize(last)
	_basis.resize(last)
	_ground.resize(last)


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"projectiles", prof_t)


func _physics_step(delta: float) -> void:
	if _pos.is_empty():
		for look in _look_list:
			if look.count > 0:
				look.count = 0
				for p in look.parts:
					p.multimesh.visible_instance_count = 0
		return
	_build_grid()
	_tick += 1
	var i := _pos.size() - 1
	while i >= 0:
		if _step(i, delta):
			_remove(i)
		i -= 1
	_draw()


## Ennemis rangés par case, chacun inscrit aussi dans les 8 cases voisines : un
## projectile ne consulte que sa propre case. Positions et tailles sont relevées une
## fois par image plutôt qu'à chaque test.
func _build_grid() -> void:
	_grid.clear()
	_e_nodes.clear()
	_e_pos.resize(0)
	_e_size.resize(0)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.health <= 0.0:
			continue
		var p: Vector3 = e.global_position
		var k = e.get("size")
		var idx := _e_nodes.size()
		_e_nodes.append(e)
		_e_pos.append(p)
		_e_size.append(k if k != null else 1.0)
		var cx := floori(p.x / CELL)
		var cz := floori(p.z / CELL)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var key := _cell_key(cx + dx, cz + dz)
				var cell = _grid.get(key)
				if cell == null:
					_grid[key] = PackedInt32Array([idx])
				else:
					cell.append(idx)
					_grid[key] = cell


static func _cell_key(cx: int, cz: int) -> int:
	return (cx + 32768) * 65536 + (cz + 32768)


## Avance le projectile `i` ; vrai s'il doit disparaître.
func _step(i: int, delta: float) -> bool:
	_life[i] -= delta
	if _life[i] <= 0.0:
		_maybe_spawn_magma(i)
		return true
	if _homing[i] > 0.0:
		_steer(i, delta)
	var dir := _dir[i]
	var step := dir * _speed[i] * delta
	var pos := _pos[i]
	# Suit le relief : garde sa hauteur au-dessus du sol (sauf tirs très inclinés).
	if absf(dir.y) > 0.5:
		_alt[i] += step.y
	pos.x += step.x
	pos.z += step.z
	if (_tick + i) % 3 == 0:
		_ground[i] = Terrain.height(pos.x, pos.z)
	pos.y = _ground[i] + _alt[i]
	_pos[i] = pos
	if _spin[i] != 0.0:
		_angle[i] += TAU * _spin[i] * delta
		_basis[i] = _orient(_look[i], dir, _angle[i])
	elif _homing[i] > 0.0:
		_basis[i] = _orient(_look[i], _dir[i], 0.0)
	# Tir d'allié rejoué : purement visuel, il ne teste aucun contact (sa durée de vie
	# est raccourcie à sa portée). C'est l'essentiel des projectiles à 4 joueurs.
	if _cosmetic[i] == 1:
		return false
	return _collide(i, pos)


## Contact avec un ennemi : dégâts (sauf tir rejoué), puis perforation ou disparition.
func _collide(i: int, pos: Vector3) -> bool:
	var cell = _grid.get(_cell_key(floori(pos.x / CELL), floori(pos.z / CELL)))
	if cell == null:
		return false
	for idx in cell:
		var ep := _e_pos[idx]
		var size := _e_size[idx]
		var r := RADIUS + 0.45 * size
		var ddx := pos.x - ep.x
		var ddz := pos.z - ep.z
		if ddx * ddx + ddz * ddz > r * r:
			continue
		if pos.y < ep.y - RADIUS or pos.y > ep.y + 1.4 * size + RADIUS:
			continue
		var e = _e_nodes[idx]
		if not is_instance_valid(e) or e.health <= 0.0:
			continue
		var hits = _hits[i]
		if hits != null and e in hits:
			continue
		if _cosmetic[i] == 0:
			var dmg := _damage[i]
			if _heart_bonus[i] == 1 and e.status_burn_time > 0.0:
				dmg *= 1.5
			e.take_damage(dmg, _dir[i] * _knock[i], Elements.element_from_code(int(_elem[i])), _crit[i] == 1)
			if on_hit.is_valid():
				on_hit.call(e, pos, i)
			if on_kill.is_valid() and e.health <= 0.0:
				on_kill.call(e, pos)
			# Rebond du Cœur du Bastion : une fois, vers l'ennemi le plus proche.
			if _heart_bonus[i] == 1 and _rebounded[i] == 0 and not _cosmetic[i]:
				var nearest: Node3D = null
				var best_d := 8.0 * 8.0
				for idx2 in _e_nodes.size():
					var other = _e_nodes[idx2]
					if other == e or not is_instance_valid(other) or other.health <= 0.0:
						continue
					var d2 := pos.distance_squared_to(other.global_position)
					if d2 < best_d:
						best_d = d2
						nearest = other
				if nearest:
					var scene_root := get_tree().current_scene
					if scene_root.get("mythic_trace"):
						scene_root.mythic_fired_once("bastion_heart")
					var dir_to := (nearest.global_position + Vector3.UP * 0.7 - pos).normalized()
					spawn(pos + dir_to * 0.4, dir_to, _look[i], _speed[i], _damage[i], 0,
						_knock[i], 0.0, _spin[i], false, 2.0, _crit[i] == 1,
						Elements.element_from_code(int(_elem[i])), false, false, true)
		if _pierce[i] <= 0:
			_maybe_spawn_magma(i)
			return true
		_pierce[i] -= 1
		if hits == null:
			_hits[i] = [e]
		else:
			hits.append(e)
		if steel_storm_rank >= 0:
			_steel_storm_push(pos)
	return false


## Tempête d'acier : après avoir traversé un ennemi, repousse les voisins
## (grille des ennemis de l'image : seulement la case du coup et ses voisines).
func _steel_storm_push(pos: Vector3) -> void:
	var radius := 2.5
	var cx := floori(pos.x / CELL)
	var cz := floori(pos.z / CELL)
	for gx in range(cx - 1, cx + 2):
		for gz in range(cz - 1, cz + 2):
			var cell = _grid.get(_cell_key(gx, gz))
			if cell == null:
				continue
			for idx in cell:
				var ep := _e_pos[idx]
				var d := Vector3(ep.x - pos.x, 0.0, ep.z - pos.z)
				var dist := d.length()
				if dist < 0.05 or dist > radius:
					continue
				var enemy = _e_nodes[idx]
				# Recul seulement (pas de dégâts) ; l'hôte a l'autorité sur les ennemis.
				if is_instance_valid(enemy) and not enemy.get("puppet") and "_knock" in enemy:
					enemy._knock += d / dist * 6.0 * float(enemy.get("knockback_scale"))


## Infléchit la trajectoire vers l'ennemi le plus proche (recherché 4 fois par seconde).
func _steer(i: int, delta: float) -> void:
	_seek[i] -= delta
	var target = _targets[i]
	var hits = _hits[i]
	if _seek[i] <= 0.0 or not is_instance_valid(target) or (hits != null and target in hits):
		_seek[i] = 0.25
		target = null
		var best := 144.0
		var pos := _pos[i]
		for idx in _e_pos.size():
			var d := _e_pos[idx].distance_squared_to(pos)
			if d >= best:
				continue
			var e = _e_nodes[idx]
			if hits != null and e in hits:
				continue
			best = d
			target = e
		_targets[i] = target
	if target == null or not is_instance_valid(target):
		return
	var want: Vector3 = (target.global_position + Vector3.UP * 0.7 - _pos[i]).normalized()
	_dir[i] = _dir[i].slerp(want, clampf(_homing[i] * delta, 0.0, 1.0)).normalized()


## Cœur de magma : crée une flaque de feu à la position finale du projectile.
func _maybe_spawn_magma(i: int) -> void:
	if _magma[i] == 0:
		return
	_magma[i] = 0  # une seule flaque par projectile
	var pos := _pos[i]
	GroundFire.get_for(get_tree().current_scene).add(pos, 1.6, 2.0, _damage[i] * 0.25, "fire")


## Remplit les tampons d'instances de chaque apparence : un tableau de flottants par
## pièce, envoyé d'un bloc au GPU (12 flottants par instance).
func _draw() -> void:
	var n := _pos.size()
	var counts := PackedInt32Array()
	counts.resize(_look_list.size())
	for i in n:
		counts[_look[i]] += 1
	var bufs: Array = []
	for li in _look_list.size():
		var look: Look = _look_list[li]
		look.count = 0
		var cap := look.parts[0].multimesh.instance_count
		if cap < counts[li]:
			cap = maxi(cap * 2, counts[li])
			for p in look.parts:
				p.multimesh.instance_count = cap
		var per_part: Array = []
		for p in look.parts:
			var buf: PackedFloat32Array = p.multimesh.buffer
			if buf.size() != cap * 12:
				buf.resize(cap * 12)
			per_part.append(buf)
		bufs.append(per_part)
	for i in n:
		var li := _look[i]
		var look: Look = _look_list[li]
		var o := look.count * 12
		var per_part: Array = bufs[li]
		var pos := _pos[i]
		var bs: Basis = _basis[i]
		if look.simple:
			var buf: PackedFloat32Array = per_part[0]
			buf[o] = bs.x.x; buf[o + 1] = bs.y.x; buf[o + 2] = bs.z.x; buf[o + 3] = pos.x
			buf[o + 4] = bs.x.y; buf[o + 5] = bs.y.y; buf[o + 6] = bs.z.y; buf[o + 7] = pos.y
			buf[o + 8] = bs.x.z; buf[o + 9] = bs.y.z; buf[o + 10] = bs.z.z; buf[o + 11] = pos.z
		else:
			var xf := Transform3D(bs, pos)
			for p in look.parts.size():
				var t: Transform3D = xf * look.part_xforms[p]
				var buf: PackedFloat32Array = per_part[p]
				var b := t.basis
				buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = t.origin.x
				buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = t.origin.y
				buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = t.origin.z
		look.count += 1
	for li in _look_list.size():
		var look: Look = _look_list[li]
		for p in look.parts.size():
			var mm := look.parts[p].multimesh
			if look.count > 0:
				mm.buffer = bufs[li][p]
			mm.visible_instance_count = look.count
