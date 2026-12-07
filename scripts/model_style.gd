extends RefCounted
## Applique l'habillage sombre (shaders/dark_model.gdshader) à un modèle importé.
## Les matériaux sont mis en cache : deux modèles au même style partagent le
## même matériau (moins de mémoire, rendu plus rapide).

const SHADER := preload("res://shaders/dark_model.gdshader")

## Styles prédéfinis. Clés possibles : tint, desaturate, darken, roughness,
## metallic, grime, rim (Color), emission (Color).
const STYLES := {
	"hero": {"desaturate": 0.45, "darken": 0.85, "grime": 0.3, "roughness": 0.75, "metallic": 0.15},
	"undead": {"tint": Color(0.85, 0.82, 0.74), "desaturate": 0.75, "darken": 0.72, "grime": 0.5, "roughness": 0.95},
	"prop": {"tint": Color(0.78, 0.78, 0.8), "desaturate": 0.7, "darken": 0.62, "grime": 0.55, "roughness": 0.95},
	"wood": {"tint": Color(0.7, 0.62, 0.55), "desaturate": 0.6, "darken": 0.5, "grime": 0.5, "roughness": 1.0},
}

static var _cache := {}


## Remplace les matériaux de tous les maillages sous `root`.
## `overrides` complète le style (ex. {"tint": Color.RED}).
static func apply(root: Node, style: String, overrides := {}) -> void:
	var params: Dictionary = STYLES.get(style, {}).duplicate()
	params.merge(overrides, true)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		apply_mesh(mi, params)


static func apply_mesh(mi: MeshInstance3D, params: Dictionary) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(s)
		var tex: Texture2D = null
		if src is BaseMaterial3D:
			tex = src.albedo_texture
		mi.set_surface_override_material(s, material_for(tex, params))


static func material_for(tex: Texture2D, params: Dictionary) -> ShaderMaterial:
	var key := "%s|%s" % [tex.get_rid().get_id() if tex else 0, var_to_str(params).hash()]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	if tex:
		m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("tint", params.get("tint", Color.WHITE))
	m.set_shader_parameter("desaturate", params.get("desaturate", 0.55))
	m.set_shader_parameter("darken", params.get("darken", 0.8))
	m.set_shader_parameter("roughness_value", params.get("roughness", 0.85))
	m.set_shader_parameter("metallic_value", params.get("metallic", 0.0))
	m.set_shader_parameter("grime", params.get("grime", 0.35))
	m.set_shader_parameter("rim_color", params.get("rim", Color(0, 0, 0, 0)))
	m.set_shader_parameter("emission_color", params.get("emission", Color(0, 0, 0, 0)))
	_cache[key] = m
	return m


## Matériau lumineux pour les yeux des morts-vivants.
static func eye_material(color: Color) -> StandardMaterial3D:
	var key := "eye|%s" % color
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 7.0
	_cache[key] = m
	return m


## Cache tous les maillages dont le nom figure dans `names`.
static func hide_meshes(root: Node, names: Array) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) in names:
			mi.visible = false
