extends Node3D
## Effet d'explosion (bombe, apparition de gardien) : sphère qui gonfle, éclair
## de lumière et étincelles, puis se détruit seul.

var radius := 8.0
var color := Color(1.0, 0.5, 0.15)
## Hauteur relative de la sphère : 1 = boule, petit = onde de choc au ras du sol
## (la caméra n'est pas noyée dedans).
var height_ratio := 1.0
var opacity := 0.55
## Vrai : l'effet est aussi montré aux alliés (explosions des compétences, bombes…).
var networked := true

var _mat: StandardMaterial3D


func _ready() -> void:
	if networked and Net.game:
		Net.game.send_fx("boom", [global_position, color, radius, height_ratio, opacity])
	Sound.play("explosion", -12.0 + clampf(radius, 1.0, 10.0) * 1.1, 1.25 - clampf(radius, 1.0, 10.0) * 0.04)
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.albedo_color = Color(color, opacity)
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
	light.light_color = color
	light.light_energy = 10.0
	light.omni_range = radius * 1.8
	light.position = Vector3.UP
	add_child(light)

	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = 18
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
	spark_mat.albedo_color = color.lightened(0.3)
	spark_mesh.material = spark_mat
	sparks.mesh = spark_mesh
	sparks.position = Vector3.UP * 0.5
	add_child(sparks)
	sparks.emitting = true

	var t := create_tween().set_parallel()
	t.tween_property(shell, "scale", Vector3(radius, radius * height_ratio, radius), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(_mat, "albedo_color:a", 0.0, 0.5).set_delay(0.1)
	t.tween_property(light, "light_energy", 0.0, 0.6)
	get_tree().create_timer(1.2, false).timeout.connect(queue_free)
