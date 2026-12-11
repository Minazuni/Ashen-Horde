extends Node3D
## Caméra 3e personne : suit la cible, orbite à la souris.
## Hiérarchie : CameraRig (lacet) > Pitch (tangage) > SpringArm3D > Camera3D.

@export var target_path: NodePath
@export var mouse_sensitivity := 0.003
@export var follow_speed := 16.0
@export var height_offset := 1.5
@export var min_pitch_deg := -70.0
@export var max_pitch_deg := 10.0
@export var base_fov := 68.0
## Degrés de champ de vision gagnés par m/s au-delà de la marche normale.
@export var speed_fov := 0.7

var yaw := 0.0
var pitch := deg_to_rad(-25.0)

@onready var _target: Node3D = get_node(target_path)
@onready var _pitch_node: Node3D = $Pitch
@onready var _camera: Camera3D = $Pitch/SpringArm3D/Camera3D

var _trauma := 0.0


func _ready() -> void:
	add_to_group("camera_rig")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	global_position = _target.global_position + Vector3.UP * height_offset


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Réglage « Sensibilité de la souris » du menu Paramètres (1,0 = normal).
		var sens: float = mouse_sensitivity * float(GameData.data.get("mouse_sens", 1.0))
		yaw -= event.relative.x * sens
		pitch = clampf(pitch - event.relative.y * sens,
				deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"camera", prof_t)


func _physics_step(delta: float) -> void:
	if not is_instance_valid(_target):
		return
	var goal := _target.global_position + Vector3.UP * height_offset
	global_position = global_position.lerp(goal, 1.0 - exp(-follow_speed * delta))
	rotation.y = yaw
	_pitch_node.rotation.x = pitch
	if "camera_yaw" in _target:
		_target.camera_yaw = yaw
	_update_feel(delta)


## Secousse de caméra : `amount` de 0 à 1, les secousses s'additionnent.
func shake(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


func _update_feel(delta: float) -> void:
	_trauma = maxf(_trauma - 1.8 * delta, 0.0)
	var s := _trauma * _trauma
	_camera.h_offset = randf_range(-1.0, 1.0) * 0.4 * s
	_camera.v_offset = randf_range(-1.0, 1.0) * 0.3 * s
	# Sensation de vitesse : le champ de vision s'ouvre quand on file (dash, bottes).
	var goal := base_fov
	if _target is CharacterBody3D:
		var v: Vector3 = _target.velocity
		goal += clampf((Vector2(v.x, v.z).length() - 10.0) * speed_fov, 0.0, 16.0)
	_camera.fov = lerpf(_camera.fov, goal, 1.0 - exp(-8.0 * delta))
