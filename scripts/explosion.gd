extends Node3D
## Effet d'explosion (bombe, apparition de gardien) : sphère qui gonfle, éclair
## de lumière et étincelles, puis se détruit seul.

const SOFT_SHADER := preload("res://shaders/soft_aura.gdshader")

var radius := 8.0
var color := Color(1.0, 0.5, 0.15)
## Hauteur relative de la sphère : 1 = boule, petit = onde de choc au ras du sol
## (la caméra n'est pas noyée dedans).
var height_ratio := 1.0
var opacity := 0.55
## Vrai : l'effet est aussi montré aux alliés (explosions des compétences, bombes…).
var networked := true
## Vrai : version douce des sorts de zone (halo transparent, couleur atténuée,
## éclair et étincelles plus discrets). Faux : explosion franche (bombes, gardiens).
var soft := false

var _mat: Material


## Couleur moins saturée et un peu plus sombre (sorts de zone, auras).
static func muted(c: Color) -> Color:
	var lum := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	return c.lerp(Color(lum, lum, lum), 0.35).darkened(0.15)


func _ready() -> void:
	if networked and Net.game:
		Net.game.send_fx("boom", [global_position, color, radius, height_ratio, opacity, soft])
	Sound.play("explosion", -12.0 + clampf(radius, 1.0, 10.0) * 1.1, 1.25 - clampf(radius, 1.0, 10.0) * 0.04)
	var tint := muted(color) if soft else color
	var fade_prop := "albedo_color:a"
	if soft:
		var sm := ShaderMaterial.new()
		sm.shader = SOFT_SHADER
		sm.set_shader_parameter("color", tint)
		sm.set_shader_parameter("strength", opacity * 0.8)
		# Une onde plate vue de dessus n'a presque pas de bord : un voile plus marqué
		# la garde lisible (environ un tiers de l'ancienne opacité).
		sm.set_shader_parameter("fill", lerpf(0.5, 0.15, clampf(height_ratio, 0.0, 1.0)))
		_mat = sm
		fade_prop = "shader_parameter/strength"
	else:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(color, opacity)
		_mat = m
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	var shell := MeshInstance3D.new()
	shell.mesh = sphere
	shell.material_override = _mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.scale = Vector3.ONE * 0.4
	add_child(shell)

	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 3.5 if soft else 10.0
	light.omni_range = radius * 1.8
	light.position = Vector3.UP
	add_child(light)

	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = 8 if soft else 18
	sparks.lifetime = 0.9
	sparks.direction = Vector3.UP
	sparks.spread = 180.0
	sparks.initial_velocity_min = radius * 0.8
	sparks.initial_velocity_max = radius * 1.6
	sparks.gravity = Vector3(0, -12, 0)
	sparks.scale_amount_min = 0.6
	sparks.scale_amount_max = 1.2
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.06
	spark_mesh.height = 0.12
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.albedo_color = tint if soft else color.lightened(0.3)
	spark_mesh.material = spark_mat
	sparks.mesh = spark_mesh
	sparks.position = Vector3.UP * 0.5
	add_child(sparks)
	sparks.emitting = true

	var t := create_tween().set_parallel()
	t.tween_property(shell, "scale", Vector3(radius, radius * height_ratio, radius), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(_mat, fade_prop, 0.0, 0.5).set_delay(0.1)
	t.tween_property(light, "light_energy", 0.0, 0.6)
	get_tree().create_timer(1.2, false).timeout.connect(queue_free)
