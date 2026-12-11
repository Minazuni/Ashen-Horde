extends Node3D
## La Taverne en 3D (plan C de scripts/tavern_layouts.gd) : le héros s'y promène et
## s'approche des échoppes. Près d'une échoppe, [E] ou Entrée ouvre l'écran
## correspondant de title.gd (signal `station_used`). La caméra suit le héros de
## trois quarts, vers le nord ; la molette rapproche ou éloigne.

const Layouts := preload("res://scripts/tavern_layouts.gd")
const CharacterModel := preload("res://scripts/character_model.gd")
const HERO_MODEL := "res://assets/models/kaykit/adventurers/%s.glb"
const MODEL_SCALE := 0.78

const LAYOUT := "C"
const SPEED := 5.0
const SPRINT_SPEED := 9.0
const RADIUS := 0.35
const PITCH := 52.0

## Échoppe touchée : l'id de l'écran à ouvrir (voir title.gd, _open_station).
signal station_used(view: String)
## L'échoppe la plus proche a changé ("" = aucune) ; `label` à afficher.
signal prompt_changed(label: String)

var hero: Node3D
var camera: Camera3D
var _rects: Array[Rect2] = []
var _stations: Array = []
var _near := -1
var _dist := 12.0
var _moving := false
var _active := false
var _yaw := 0.0
var _pitch := deg_to_rad(PITCH)
var _walls: Array = []


func _ready() -> void:
	var L: Dictionary = Layouts.LAYOUTS[LAYOUT]
	var world := Layouts.build(LAYOUT, false, false)
	add_child(world)
	_stations = L.get("stations", [])
	_collect_obstacles(world)
	_collect_walls(world)
	var env := Environment.new()
	# Nuit brumeuse : ciel sombre, brouillard qui noie les alentours au loin.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.03, 0.035, 0.06)
	sky_mat.sky_horizon_color = Color(0.13, 0.12, 0.15)
	sky_mat.ground_horizon_color = Color(0.1, 0.09, 0.1)
	sky_mat.ground_bottom_color = Color(0.03, 0.03, 0.04)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_light_color = Color(0.11, 0.11, 0.15)
	env.fog_density = 0.018
	env.fog_sky_affect = 0.6
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.48, 0.45)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.ssao_enabled = true
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-60, 35, 0)
	moon.light_color = Color(0.75, 0.8, 1.0)
	moon.light_energy = 0.35
	moon.shadow_enabled = true
	add_child(moon)
	hero = CharacterModel.new()
	hero.name = "Hero"
	add_child(hero)
	hero.position = L.get("spawn", Vector3.ZERO)
	camera = Camera3D.new()
	camera.environment = env
	camera.fov = 50
	camera.far = 200
	add_child(camera)
	set_active(false)


## Montre ou cache la Taverne (caméra courante, traitement, saisie).
func set_active(on: bool) -> void:
	_active = on
	visible = on
	set_process(on)
	set_process_unhandled_input(on)
	if on:
		camera.make_current()
		_place_camera(1.0)
		_near = -1
		_update_prompt()


## Habille le héros selon la classe (même rendu que player.gd).
func set_class(c: Dictionary) -> void:
	hero.setup(HERO_MODEL % c.get("model", "Knight"), MODEL_SCALE, "hero", {
		"tint": c.get("model_tint", Color.WHITE), "metallic": c.get("metal", 0.15),
		"rim": c.get("rim", Color(0, 0, 0, 0)),
	}, c.get("hide", []))
	hero.play("Idle", 0.0)


func _process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var cam_forward := Vector3(hero.position.x - camera.position.x, 0, hero.position.z - camera.position.z)
	if cam_forward.length() < 0.001:
		cam_forward = Vector3(0, 0, -1)
	cam_forward = cam_forward.normalized()
	var cam_right := Vector3(-cam_forward.z, 0, cam_forward.x)
	var move := cam_forward * (-input.y) + cam_right * input.x
	var speed := SPEED if not Input.is_physical_key_pressed(KEY_SHIFT) else SPRINT_SPEED
	if move.length() > 0.05:
		var p := Vector2(hero.position.x, hero.position.z) + Vector2(move.x, move.z) * speed * delta
		p = _resolve(p)
		hero.position = Vector3(p.x, 0, p.y)
		hero.rotation.y = lerp_angle(hero.rotation.y, atan2(-move.x, -move.z), 1.0 - exp(-14.0 * delta))
		# Shift : course ; sinon marche (ou course ralentie si le modèle n'a pas de marche).
		if speed == SPRINT_SPEED:
			hero.play("Running_A", 0.12, 1.15)
		elif hero.anim and hero.anim.has_animation("Walking_A"):
			hero.play("Walking_A", 0.12, 1.0)
		else:
			hero.play("Running_A", 0.12, 0.7)
	else:
		hero.play("Idle", 0.2)
	_place_camera(1.0 - exp(-8.0 * delta))
	_update_prompt()
	_update_walls(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_yaw -= event.relative.x * 0.005
		_pitch -= event.relative.y * 0.005
		_pitch = clampf(_pitch, deg_to_rad(30.0), deg_to_rad(75.0))
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(_dist - 1.0, 7.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(_dist + 1.0, 18.0)
	var use: bool = event.is_action_pressed("ui_accept") or event.is_action_pressed("skill_1") \
			or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E)
	if use and _near >= 0:
		get_viewport().set_input_as_handled()
		station_used.emit(String(_stations[_near][5]))


func _place_camera(weight: float) -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	var goal := hero.position + dir * _dist + Vector3(0, 1.2, 0)
	camera.position = camera.position.lerp(goal, weight)
	camera.look_at(hero.position + Vector3(0, 1.2, 0))


## L'échoppe la plus proche dans son rayon d'usage.
func _update_prompt() -> void:
	var best := -1
	var best_d := INF
	var hp := Vector2(hero.position.x, hero.position.z)
	for i in _stations.size():
		var s: Array = _stations[i]
		var d := hp.distance_to(Vector2(s[1], s[2]))
		if d <= s[3] and d < best_d:
			best = i
			best_d = d
	if best != _near:
		_near = best
		prompt_changed.emit("" if best < 0 else String(_stations[best][4]))


## Inventaire des murs hauts (métadonnées « wall » avec wall_h >= 2.0).
func _collect_walls(world: Node3D) -> void:
	for child in world.get_children():
		if not child is Node3D or not child.get_meta("wall", false):
			continue
		var h: float = child.get_meta("wall_h", 0.0)
		if h >= 2.0:
			_walls.append(child)


## Abaisse en douceur les murs hauts qui se trouvent entre la caméra et le héros.
func _update_walls(delta: float) -> void:
	var hero_pos: Vector3 = hero.position
	var cam_dir := Vector3(camera.position.x - hero_pos.x, 0, camera.position.z - hero_pos.z)
	if cam_dir.length() < 0.001:
		cam_dir = Vector3(0, 0, -1)
	cam_dir = cam_dir.normalized()
	for wall in _walls:
		var to_wall := Vector3(wall.position.x - hero_pos.x, 0, wall.position.z - hero_pos.z)
		var dist := to_wall.length()
		var target := 1.0
		if dist > 0.001 and dist < 14.0 and to_wall.normalized().dot(cam_dir) > 0.35:
			target = 0.25
		wall.scale.y = lerpf(wall.scale.y, target, 1.0 - exp(-8.0 * delta))


## Rectangles au sol (xz) des murs et du mobilier, d'après leurs maillages.
func _collect_obstacles(world: Node3D) -> void:
	for child in world.get_children():
		if not child is Node3D or child.get_meta("walkable", false):
			continue
		var box := AABB()
		var first := true
		for mi in child.find_children("*", "MeshInstance3D", true, false):
			if not mi.visible or mi.mesh == null:
				continue
			var b: AABB = _global(mi) * mi.mesh.get_aabb()
			if b.position.y > 2.2:  # au-dessus des têtes (lustres, hottes)
				continue
			box = b if first else box.merge(b)
			first = false
		if not first:
			_rects.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))


func _global(n: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != null and n != self:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Repousse le cercle du héros hors des obstacles.
func _resolve(p: Vector2) -> Vector2:
	for _pass in 2:
		for r in _rects:
			var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
			var d := p - q
			var l := d.length()
			if l < RADIUS:
				if l > 0.0001:
					p = q + d / l * RADIUS
				else:
					# Centre dans le rectangle : sortir par le bord le plus proche.
					var outs := [p.x - r.position.x, r.end.x - p.x, p.y - r.position.y, r.end.y - p.y]
					var k := outs.find(outs.min())
					match k:
						0: p.x = r.position.x - RADIUS
						1: p.x = r.end.x + RADIUS
						2: p.y = r.position.y - RADIUS
						3: p.y = r.end.y + RADIUS
	return p
