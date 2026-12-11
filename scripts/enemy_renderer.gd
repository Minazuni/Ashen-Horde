extends Node3D
## Dessine tous les morts-vivants animés sur le GPU (voir autoload/vat.gd) : un
## MultiMeshInstance3D par modèle et par teinte, donc quelques appels de dessin pour
## toute la horde, et aucun squelette à calculer côté processeur.
##
## Les ennemis s'inscrivent ici (enemy.gd) ; à chaque image, on recopie leur position
## (interpolée), l'image de leur animation et leur éclat dans un tampon envoyé au GPU.

const SHADER := preload("res://shaders/vat_undead.gdshader")
const CREATURE_SHADER := preload("res://shaders/creature.gdshader")
const Creatures := preload("res://scripts/creatures.gd")
## Préfixe des variantes qui sont des créatures (creatures.gd) et non des squelettes.
const CREATURE_PREFIX := "c:"
const DEFAULT_TINT := Color(0.85, 0.82, 0.74)
## Flottants par instance : transformation (12) + données libres (4).
const STRIDE := 16

class Batch:
	var mmi: MultiMeshInstance3D
	var eye_mat: ShaderMaterial
	var members: Array = []
	var buf := PackedFloat32Array()

var _batches := {}
var eye_color := Color(1.0, 0.15, 0.05)
## Liseré des silhouettes (carte « enemy_rim ») ; alpha = intensité, 0 = aucun.
var rim_color := Color(0, 0, 0, 0)


func _ready() -> void:
	add_to_group("enemy_renderer")
	# La horde reste visible derrière les menus et l'écran de mort.
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100  # après le déplacement des ennemis


func register(enemy: Node3D) -> void:
	if enemy.rim_color != rim_color:
		set_rim_color(enemy.rim_color)
	var tint: Color = enemy.body_tint if enemy.body_tint.a > 0.0 else DEFAULT_TINT
	var key := "%s|%s" % [enemy.variant, tint.to_html()]
	var batch: Batch = _batches.get(key)
	if batch == null:
		batch = _make_batch(enemy.variant, tint)
		_batches[key] = batch
	batch.members.append(enemy)
	enemy.set_meta("vat_batch", key)
	enemy.vat_batch_index = batch.members.size() - 1
	enemy.set_process(false)  # l'animation est avancée ici, une seule fois par image


func unregister(enemy: Node3D) -> void:
	var batch: Batch = _batches.get(enemy.get_meta("vat_batch", ""))
	if batch:
		var idx: int = enemy.vat_batch_index
		if idx >= 0 and idx < batch.members.size():
			var last := batch.members.size() - 1
			if idx != last:
				batch.members[idx] = batch.members[last]
				batch.members[idx].vat_batch_index = idx
			batch.members.pop_back()
			enemy.vat_batch_index = -1


func _make_batch(variant: String, tint: Color) -> Batch:
	if variant.begins_with(CREATURE_PREFIX):
		return _make_creature_batch(variant.substr(CREATURE_PREFIX.length()), tint)
	var d: Dictionary = Vat.data(variant)
	var mesh: ArrayMesh = d.mesh.duplicate()
	var body := ShaderMaterial.new()
	body.shader = SHADER
	body.set_shader_parameter("vat_pos", d.pos)
	body.set_shader_parameter("vat_nrm", d.nrm)
	body.set_shader_parameter("albedo_tex", d.albedo)
	body.set_shader_parameter("tint", tint)
	body.set_shader_parameter("rim_color", rim_color)
	mesh.surface_set_material(0, body)
	var batch := Batch.new()
	if mesh.get_surface_count() > 1:
		batch.eye_mat = ShaderMaterial.new()
		batch.eye_mat.shader = SHADER
		batch.eye_mat.set_shader_parameter("vat_pos", d.pos)
		batch.eye_mat.set_shader_parameter("vat_nrm", d.nrm)
		batch.eye_mat.set_shader_parameter("vertex_offset", d.body_count)
		batch.eye_mat.set_shader_parameter("eyes", true)
		batch.eye_mat.set_shader_parameter("eye_color", eye_color)
		mesh.surface_set_material(1, batch.eye_mat)
	_attach(batch, mesh)
	return batch


## Créature : maillage fixe, animé par creature.gdshader (voir creatures.gd).
func _make_creature_batch(id: String, tint: Color) -> Batch:
	var d: Dictionary = Creatures.data(id)
	var mesh: ArrayMesh = d.mesh.duplicate()
	var mat := ShaderMaterial.new()
	mat.shader = CREATURE_SHADER
	mat.set_shader_parameter("albedo_tex", d.albedo)
	mat.set_shader_parameter("height", d.height)
	mat.set_shader_parameter("gait", d.gait)
	mat.set_shader_parameter("cadence", d.cadence)
	# La teinte de la carte n'est qu'un voile sur la texture de la créature.
	mat.set_shader_parameter("tint", tint.lerp(Color.WHITE, 0.6) if tint != DEFAULT_TINT else Color.WHITE)
	mat.set_shader_parameter("rim_color", rim_color)
	mesh.surface_set_material(0, mat)
	var batch := Batch.new()
	_attach(batch, mesh)
	return batch


func _attach(batch: Batch, mesh: Mesh) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 64
	mm.visible_instance_count = 0
	batch.mmi = MultiMeshInstance3D.new()
	batch.mmi.multimesh = mm
	batch.mmi.custom_aabb = AABB(Vector3(-1000, -100, -1000), Vector3(2000, 400, 2000))
	add_child(batch.mmi)


func set_eye_color(c: Color) -> void:
	eye_color = c
	for b in _batches.values():
		if b.eye_mat:
			b.eye_mat.set_shader_parameter("eye_color", c)


func set_rim_color(c: Color) -> void:
	rim_color = c
	for b in _batches.values():
		var mat: ShaderMaterial = b.mmi.multimesh.mesh.surface_get_material(0)
		mat.set_shader_parameter("rim_color", c)


func _process(_delta: float) -> void:
	var prof_t := Prof.t()
	_process_step(_delta)
	Prof.add(&"rendu_ennemis", prof_t)


func _process_step(delta: float) -> void:
	# Avance les animations GPU et l'éclat de tous les membres VAT ici.
	var pt := Prof.t()
	for b: Batch in _batches.values():
		for e in b.members:
			if is_instance_valid(e) and e._vat and e._anim:
				e._anim.advance(delta)
				e._flash_time -= delta
	Prof.add(&"ennemis_anim", pt)
	for b: Batch in _batches.values():
		var n := b.members.size()
		var mm := b.mmi.multimesh
		if mm.instance_count < n:
			mm.instance_count = maxi(mm.instance_count * 2, n)
		var cap := mm.instance_count
		if b.buf.size() != cap * STRIDE:
			b.buf.resize(cap * STRIDE)
		var count := 0
		var buf := b.buf
		for e in b.members:
			if not is_instance_valid(e) or not e.visible:
				continue
			var t: Transform3D = e.vat_transform()
			var rows: Vector3 = e._anim.rows()
			var o := count * STRIDE
			var bs := t.basis
			buf[o] = bs.x.x; buf[o + 1] = bs.y.x; buf[o + 2] = bs.z.x; buf[o + 3] = t.origin.x
			buf[o + 4] = bs.x.y; buf[o + 5] = bs.y.y; buf[o + 6] = bs.z.y; buf[o + 7] = t.origin.y
			buf[o + 8] = bs.x.z; buf[o + 9] = bs.y.z; buf[o + 10] = bs.z.z; buf[o + 11] = t.origin.z
			buf[o + 12] = rows.x
			buf[o + 13] = rows.y
			buf[o + 14] = rows.z
			buf[o + 15] = 1.0 if e._flash_time > 0.0 else 0.0
			count += 1
		if count > 0:
			mm.buffer = buf
		mm.visible_instance_count = count
