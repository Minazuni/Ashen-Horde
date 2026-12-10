extends RefCounted
## Créatures propres à chaque carte : modèles 3D générés (assets/models/creatures, voir
## docs/AJOUTER_DU_CONTENU.md), sans squelette. Elles sont dessinées comme les
## morts-vivants, en instanciation GPU (enemy_renderer.gd), et animées dans le shader
## creature.gdshader : démarche (pas, trot, vol, reptation), sortie de terre, attaque
## et chute. Aucune animation n'est calculée par le processeur.
##
## Un modèle : file (.glb), height (taille en jeu, m), gait (allure, voir GAITS),
## cadence (cycles d'allure par seconde à ref_speed), ref_speed (m/s), yaw (rotation en
## radians pour qu'il regarde vers +Z, comme les modèles KayKit).

const DIR := "res://assets/models/creatures/"
## Allures comprises par creature.gdshader.
const GAITS := {"walk": 0, "trot": 1, "hover": 2, "slither": 3}

const MODELS := {
	"ghoul": {"file": "ghoul.glb", "height": 1.55, "gait": "walk", "cadence": 1.6, "ref_speed": 5.0},
}

## Gestes de enemy.gd -> état du shader (0 = déplacement).
const STATES := {"Spawn_Ground_Skeletons": 1, "Death_C_Skeletons": 2, "Spellcast_Shoot": 3, "Taunt": 3}
const MOVE := "Move"

static var _cache := {}


static func has(id: String) -> bool:
	return MODELS.has(id) and ResourceLoader.exists(DIR + MODELS[id].file)


## {mesh (ArrayMesh, pieds en 0, face à +Z, à la bonne taille), albedo, height, gait,
## cadence, ref_speed}, partagé par toutes les créatures du même type ; {} si absent.
static func data(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var out := {}
	if has(id):
		out = _build(id, MODELS[id])
	_cache[id] = out
	return out


static func _build(id: String, cfg: Dictionary) -> Dictionary:
	var scene: PackedScene = load(DIR + cfg.file)
	if scene == null:
		return {}
	var root := scene.instantiate()
	var parts: Array = []
	_collect(root, Transform3D.IDENTITY, parts)
	root.free()
	if parts.is_empty():
		push_warning("Créature %s : aucun maillage" % id)
		return {}
	# Tous les morceaux en une surface, dans le repère du modèle.
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var albedo: Texture2D = null
	for p in parts:
		var mesh: Mesh = p[0]
		var xf: Transform3D = p[1]
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			var base := verts.size()
			var sv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var sn = arrays[Mesh.ARRAY_NORMAL]
			var su = arrays[Mesh.ARRAY_TEX_UV]
			for i in sv.size():
				verts.append(xf * sv[i])
				normals.append((xf.basis * sn[i]).normalized() if sn != null else Vector3.UP)
				uvs.append(su[i] if su != null else Vector2.ZERO)
			var si = arrays[Mesh.ARRAY_INDEX]
			if si == null:
				for i in sv.size():
					indices.append(base + i)
			else:
				for i in (si as PackedInt32Array):
					indices.append(base + i)
			if albedo == null:
				albedo = _texture_of(mesh.surface_get_material(s))
	# Mise à l'échelle, pieds au sol, centré, tourné vers +Z.
	var aabb := AABB(verts[0], Vector3.ZERO)
	for v in verts:
		aabb = aabb.expand(v)
	var k: float = cfg.height / maxf(aabb.size.y, 0.001)
	var rot := Basis(Vector3.UP, cfg.get("yaw", 0.0))
	var center := Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z)
	for i in verts.size():
		verts[i] = rot * ((verts[i] - center) * k)
		normals[i] = rot * normals[i]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {"mesh": out, "albedo": albedo, "height": float(cfg.height),
		"gait": GAITS.get(cfg.get("gait", "walk"), 0), "cadence": float(cfg.get("cadence", 1.6)),
		"ref_speed": float(cfg.get("ref_speed", 5.0))}


static func _collect(n: Node, parent: Transform3D, out: Array) -> void:
	var t := parent
	if n is Node3D:
		t = parent * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		out.append([(n as MeshInstance3D).mesh, t])
	for c in n.get_children():
		_collect(c, t, out)


## Les modèles « Shaded » rangent leur couleur dans l'émission, les « PBR » dans l'albédo.
static func _texture_of(mat: Material) -> Texture2D:
	if mat is BaseMaterial3D:
		var m := mat as BaseMaterial3D
		if m.albedo_texture:
			return m.albedo_texture
		if m.emission_texture:
			return m.emission_texture
	return null


## Lecteur d'animation des créatures : même interface que Vat.Player (enemy.gd s'en
## sert sans savoir lequel il tient). rows() donne (état, temps, 0) au shader.
class Player:
	extends RefCounted
	var current_animation := MOVE
	var speed_scale := 1.0
	var time := 0.0
	var state := 0

	func has_animation(anim_name: String) -> bool:
		return anim_name == MOVE or STATES.has(anim_name)

	func play(anim_name: String, _blend := -1.0, _speed := 1.0) -> void:
		var s: int = STATES.get(anim_name, 0)
		# La marche continue sans à-coup ; un geste repart de zéro.
		if s != 0 or state != 0:
			time = 0.0
		state = s
		current_animation = anim_name

	func advance(delta: float) -> void:
		time += delta * speed_scale

	func rows() -> Vector3:
		return Vector3(state, time, 0.0)
