extends Node
## Animation des morts-vivants sur le GPU (« vertex animation textures »).
##
## Avant, chaque squelette avait son AnimationPlayer et son Skeleton3D : le processeur
## recalculait les os de chaque ennemi plusieurs fois par seconde (le premier poste de
## dépense en fin de partie). Ici, au démarrage du jeu, chaque animation utile est
## « cuite » une fois pour toutes : la position et la normale de chaque sommet, image
## par image, rangées dans une texture (une ligne = une image, une colonne = un sommet).
## Les ennemis sont ensuite dessinés par enemy_renderer.gd en instanciation GPU, et le
## shader vat_undead.gdshader lit la pose dans la texture.
##
## La cuisson se fait en arrière-plan sur l'écran titre (2 images par pose, ~5 s pour les
## 4 modèles), puis est gardée sur le disque (user://vat_cache) : les lancements suivants
## sont immédiats. Tant qu'un modèle n'est pas prêt, ses ennemis gardent l'ancien
## squelette animé (enemy.gd). En mode sans affichage (--headless), la cuisson est
## impossible : on se contente du cache s'il existe (bancs d'essai à plusieurs).

signal baked(variant: String)

const VERSION := 1
const FPS := 15.0
const CACHE_DIR := "user://vat_cache"
## Modèle de chaque variante et animations à cuire (déplacement propre + gestes communs).
const MODELS := {
	"minion": {"scene": "res://assets/models/kaykit/skeletons/Skeleton_Minion.glb", "move": "Running_C"},
	"rogue": {"scene": "res://assets/models/kaykit/skeletons/Skeleton_Rogue.glb", "move": "Running_B"},
	"warrior": {"scene": "res://assets/models/kaykit/skeletons/Skeleton_Warrior.glb", "move": "Walking_D_Skeletons"},
	"mage": {"scene": "res://assets/models/kaykit/skeletons/Skeleton_Mage.glb", "move": "Running_A"},
}
const COMMON := ["Spawn_Ground_Skeletons", "Death_C_Skeletons", "Spellcast_Shoot", "Taunt"]

## Variante -> {mesh, pos (ImageTexture), nrm, width, body_count, anims {nom: [début, images, durée, boucle]},
## mesh_xform (pièce animée dans le repère du modèle), albedo}.
var _data := {}
var _baking := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if "--no-vat" in OS.get_cmdline_user_args():
		return
	if DisplayServer.get_name() == "headless":
		for v in MODELS:
			_load_cache(v)
		return
	_bake_all()


func ready_for(variant: String) -> bool:
	return _data.has(variant)


func data(variant: String) -> Dictionary:
	return _data.get(variant, {})


func _cache_path(variant: String) -> String:
	return "%s/%s_v%d.bin" % [CACHE_DIR, variant, VERSION]


func _bake_all() -> void:
	_baking = true
	var todo: Array = []
	for v in MODELS:
		if not _load_cache(v):
			todo.append(v)
	if todo.is_empty():
		_baking = false
		return
	# Toutes les variantes en même temps : chaque pose demande deux images.
	var jobs: Array = []
	var holder := Node3D.new()
	holder.position = Vector3(0, -500, 0)  # hors de vue
	add_child(holder)
	for v in todo:
		var job := _start_job(v, holder)
		if not job.is_empty():
			jobs.append(job)
	for i in 2:
		await get_tree().process_frame
	var longest := 0
	for job in jobs:
		longest = maxi(longest, job.samples.size())
	for s in longest:
		for job in jobs:
			if s < job.samples.size():
				var sample: Array = job.samples[s]
				job.player.play(sample[0])
				job.player.pause()
				job.player.seek(sample[1], true)
				job.player.advance(0.0)
		await get_tree().process_frame
		await get_tree().process_frame
		for job in jobs:
			if s < job.samples.size():
				_capture(job)
	for job in jobs:
		_finish(job)
	holder.queue_free()
	_baking = false


func _start_job(variant: String, holder: Node3D) -> Dictionary:
	var cfg: Dictionary = MODELS[variant]
	var model: Node3D = load(cfg.scene).instantiate()
	holder.add_child(model)
	var merged: MeshInstance3D = preload("res://scripts/enemy.gd").merge_skinned(model, "vat_" + variant)
	var player: AnimationPlayer = model.find_child("AnimationPlayer", true, false)
	if merged == null or player == null:
		model.queue_free()
		return {}
	var samples: Array = []
	var anims := {}
	for name in [cfg.move] + COMMON:
		if not player.has_animation(name):
			continue
		var length: float = player.get_animation(name).length
		var count := maxi(2, ceili(length * FPS))
		anims[name] = [samples.size(), count, length, name == cfg.move]
		for k in count:
			samples.append([name, minf(k / FPS, length)])
	var albedo: Texture2D = null
	var src := merged.mesh.surface_get_material(0)
	if src is BaseMaterial3D:
		albedo = src.albedo_texture
	return {"variant": variant, "model": model, "mi": merged, "player": player, "samples": samples,
		"anims": anims, "pos": PackedByteArray(), "nrm": PackedByteArray(), "mesh": null, "albedo": albedo,
		"xform": model.global_transform.affine_inverse() * merged.global_transform}


func _capture(job: Dictionary) -> void:
	var baked: ArrayMesh = job.mi.bake_mesh_from_current_skeleton_pose()
	if baked == null:
		return
	if job.mesh == null:
		job.mesh = baked
		job.body_count = (baked.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for s in baked.get_surface_count():
		var arrays := baked.surface_get_arrays(s)
		job.pos.append_array((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).to_byte_array())
		job.nrm.append_array((arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).to_byte_array())


func _finish(job: Dictionary) -> void:
	job.model.queue_free()
	if job.mesh == null:
		return
	var rows: int = job.samples.size()
	var width: int = job.pos.size() / 12 / rows
	if width * rows * 12 != job.pos.size():
		push_warning("VAT %s : taille inattendue, cuisson ignorée" % job.variant)
		return
	var entry := {
		"width": width, "rows": rows, "body_count": job.body_count, "anims": job.anims,
		"xform": job.xform, "albedo_path": job.albedo.resource_path if job.albedo else "",
		"pos": job.pos, "nrm": job.nrm, "mesh": _static_mesh(job.mesh),
	}
	_save_cache(job.variant, entry)
	_install(job.variant, entry)


## Maillage au repos sans os ni poids (le shader place lui-même les sommets).
func _static_mesh(src: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		arrays[Mesh.ARRAY_BONES] = null
		arrays[Mesh.ARRAY_WEIGHTS] = null
		arrays[Mesh.ARRAY_COLOR] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


func _install(variant: String, entry: Dictionary) -> void:
	var pos := Image.create_from_data(entry.width, entry.rows, false, Image.FORMAT_RGBF, entry.pos)
	var nrm := Image.create_from_data(entry.width, entry.rows, false, Image.FORMAT_RGBF, entry.nrm)
	var albedo: Texture2D = load(entry.albedo_path) if entry.albedo_path != "" else null
	if albedo == null:
		# Texture embarquée dans le .glb : on la reprend sur le modèle.
		var model: Node = load(MODELS[variant].scene).instantiate()
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var m: Material = mi.mesh.surface_get_material(0) if mi.mesh else null
			if m is BaseMaterial3D and m.albedo_texture:
				albedo = m.albedo_texture
				break
		model.free()
	_data[variant] = {
		"mesh": entry.mesh, "pos": ImageTexture.create_from_image(pos), "nrm": ImageTexture.create_from_image(nrm),
		"body_count": entry.body_count, "anims": entry.anims, "xform": entry.xform, "albedo": albedo,
	}
	baked.emit(variant)


func _save_cache(variant: String, entry: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	var mesh_path := _cache_path(variant).replace(".bin", ".res")
	ResourceSaver.save(entry.mesh, mesh_path)
	var f := FileAccess.open(_cache_path(variant), FileAccess.WRITE)
	if f == null:
		return
	var copy := entry.duplicate()
	copy.erase("mesh")
	f.store_var(copy)


func _load_cache(variant: String) -> bool:
	var path := _cache_path(variant)
	var mesh_path := path.replace(".bin", ".res")
	if not FileAccess.file_exists(path) or not ResourceLoader.exists(mesh_path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	var entry = f.get_var() if f else null
	if not entry is Dictionary:
		return false
	entry["mesh"] = ResourceLoader.load(mesh_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if entry.mesh == null:
		return false
	_install(variant, entry)
	return true


## Lecteur d'animation sans squelette : avance un temps et dit quelles lignes de la
## texture lire. Imite ce qu'enemy.gd utilise d'AnimationPlayer.
class Player:
	extends RefCounted
	var anims: Dictionary
	var current_animation := ""
	var speed_scale := 1.0
	var time := 0.0

	func _init(a: Dictionary) -> void:
		anims = a

	func has_animation(name: String) -> bool:
		return anims.has(name)

	func play(name: String, _blend := -1.0, _speed := 1.0) -> void:
		if anims.has(name):
			current_animation = name
			time = 0.0

	func advance(delta: float) -> void:
		time += delta * speed_scale

	## [ligne A, ligne B, mélange] pour le shader.
	func rows() -> Vector3:
		var a: Array = anims.get(current_animation, [0, 1, 0.0, false])
		var start: int = a[0]
		var count: int = a[1]
		var f := time * FPS
		var i: int
		var j: int
		if a[3]:
			f = fposmod(f, float(count))
			i = int(f)
			j = (i + 1) % count
		else:
			f = clampf(f, 0.0, float(count - 1))
			i = int(f)
			j = mini(i + 1, count - 1)
		return Vector3(start + i, start + j, f - floorf(f))
