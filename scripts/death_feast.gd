extends Node
## Écran de mort : la partie est en pause, mais les morts-vivants les plus proches
## continuent de bouger. Ils marchent jusqu'au corps du héros, l'entourent et
## s'acharnent dessus pendant que la caméra tourne lentement autour.

const Terrain := preload("res://scripts/terrain.gd")
const MAX_FEASTERS := 12
const SEARCH_RADIUS := 30.0
## Gestes joués une fois arrivés au corps (ceux qui manquent sont ignorés).
const FEAST_ANIMS := ["1H_Melee_Attack_Chop", "1H_Melee_Attack_Stab", "PickUp", "Interact",
	"Unarmed_Melee_Attack_Punch_A", "Unarmed_Melee_Attack_Kick", "2H_Melee_Attack_Chop"]
const GLOAT_ANIMS := ["Cheer", "Taunt"]
const WALK_SPEED := 2.4
## Vitesse de rotation de la caméra (rad/s) et angle de plongée visé.
const ORBIT_SPEED := 0.18
const CAM_PITCH := deg_to_rad(-38.0)
const CAM_LENGTH := 5.5

var _body: Node3D
var _rig: Node3D
var _arm: SpringArm3D
var _feasters: Array[Dictionary] = []


func start(body: Node3D, rig: Node3D) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_body = body
	_rig = rig
	if _rig:
		# La caméra reste active malgré la pause (la souris est libre : pas d'orbite manuelle).
		_rig.process_mode = Node.PROCESS_MODE_ALWAYS
		_arm = _rig.get_node_or_null("Pitch/SpringArm3D")
	_gather()


## Choisit les ennemis les plus proches et leur attribue une place autour du corps.
func _gather() -> void:
	var center := _body.global_position
	var found: Array = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or e.has_method("_boss_die") or e.get("_anim") == null 				or e.get("creature") != "":
			continue
		var d: float = center.distance_squared_to(e.global_position)
		if d < SEARCH_RADIUS * SEARCH_RADIUS:
			found.append([d, e])
	found.sort_custom(func(a, b) -> bool: return a[0] < b[0])
	found = found.slice(0, MAX_FEASTERS)
	var count := found.size()
	for i in count:
		var e: Node3D = found[i][1]
		e.use_skeleton_model()  # rendu GPU : on lui rend un vrai squelette pour ces gestes
		var anim: AnimationPlayer = e._anim
		for n in FEAST_ANIMS + GLOAT_ANIMS + ["Walking_A"]:
			e.slim_animation(anim, n)
		# L'ennemi ne pense plus : c'est cette scène qui le déplace et l'anime.
		e.set_physics_process(false)
		e.set_process(false)
		e.spawn_time = 0.0
		# Premier cercle serré autour du corps, les suivants derrière.
		var ring := 0 if i < 7 else 1
		var angle := TAU * float(i) / float(mini(count, 7)) + randf_range(-0.25, 0.25)
		if ring == 1:
			angle += PI / 7.0
		var radius := (0.75 if ring == 0 else 1.45) + randf_range(-0.1, 0.15)
		_feasters.append({
			"node": e, "anim": anim, "angle": angle, "radius": radius,
			"arrived": false, "timer": randf_range(0.0, 0.6), "delay": randf_range(0.0, 0.8),
		})
		var walk: String = "Walking_A" if anim.has_animation("Walking_A") else e._move_anim
		anim.get_animation(walk).loop_mode = Animation.LOOP_LINEAR
		anim.play(walk, 0.25)
		anim.speed_scale = 1.0


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"dangers", prof_t)


func _physics_step(delta: float) -> void:
	if not is_instance_valid(_body):
		return
	var center := _body.global_position
	for f in _feasters:
		# Validité testée avant l'affectation typée (un nœud libéré y lève une erreur).
		if not is_instance_valid(f.node):
			continue
		var e: Node3D = f.node
		var anim: AnimationPlayer = f.anim
		anim.advance(delta)
		if f.delay > 0.0:
			f.delay -= delta
			continue
		var slot: Vector3 = center + Vector3(cos(f.angle), 0.0, sin(f.angle)) * f.radius
		var to_slot: Vector3 = slot - e.global_position
		to_slot.y = 0.0
		if not f.arrived:
			var dist: float = to_slot.length()
			if dist < 0.08:
				f.arrived = true
				f.timer = 0.0
			else:
				var step := minf(WALK_SPEED * delta, dist)
				e.global_position = Terrain.on_ground(e.global_position + to_slot / dist * step)
				_face(e, to_slot, delta)
			continue
		# Arrivé : face au corps, il s'acharne geste après geste (et nargue parfois).
		_face(e, center - e.global_position, delta)
		f.timer -= delta
		if f.timer <= 0.0:
			_next_gesture(f)


func _next_gesture(f: Dictionary) -> void:
	var anim: AnimationPlayer = f.anim
	var pool: Array = GLOAT_ANIMS if randf() < 0.15 else FEAST_ANIMS
	var options := pool.filter(func(n: String) -> bool: return anim.has_animation(n))
	if options.is_empty():
		f.timer = 1.0
		return
	var pick: String = options.pick_random()
	anim.play(pick, 0.15)
	anim.speed_scale = randf_range(0.85, 1.25)
	f.timer = anim.get_animation(pick).length / anim.speed_scale * randf_range(0.7, 1.0)


func _face(e: Node3D, dir: Vector3, delta: float) -> void:
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return
	e.rotation.y = lerp_angle(e.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-8.0 * delta))


func _process(delta: float) -> void:
	var prof_t := Prof.t()
	_process_step(delta)
	Prof.add(&"dangers", prof_t)


func _process_step(delta: float) -> void:
	if not is_instance_valid(_rig) or not "yaw" in _rig:
		return
	_rig.yaw += ORBIT_SPEED * delta
	var k := 1.0 - exp(-1.5 * delta)
	_rig.pitch = lerpf(_rig.pitch, CAM_PITCH, k)
	if _arm:
		_arm.spring_length = lerpf(_arm.spring_length, CAM_LENGTH, k)
