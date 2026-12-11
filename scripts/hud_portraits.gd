extends Node
## Portraits des héros pour les fiches d'alliés : la tête du modèle 3D de la classe,
## rendue une seule fois dans un SubViewport puis gardée en ImageTexture (cache par
## classe). Le rendu se fait en arrière-plan : `get_portrait` renvoie null tant
## qu'il n'est pas prêt, et `portrait_ready` prévient quand il l'est.

signal portrait_ready(class_id: String)

const CharacterModel := preload("res://scripts/character_model.gd")
const HERO_MODEL := "res://assets/models/kaykit/adventurers/%s.glb"
const SIZE := 128

static var _cache := {}
var _pending := {}


func get_portrait(class_id: String) -> Texture2D:
	if _cache.has(class_id):
		return _cache[class_id]
	if not _pending.has(class_id):
		_pending[class_id] = true
		_render(class_id)
	return null


func _render(class_id: String) -> void:
	var c := GameData.get_class_data(class_id)
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)

	var model := CharacterModel.new()
	vp.add_child(model)
	model.setup(HERO_MODEL % c.get("model", "Knight"), 1.0, "hero", {
		"tint": c.get("model_tint", Color.WHITE), "metallic": c.get("metal", 0.15),
		"rim": c.get("rim", Color(0, 0, 0, 0)),
	}, c.get("hide", []))
	model.play("Idle", 0.0)

	# Cadrage serré sur la tête, légèrement de trois quarts.
	var cam := Camera3D.new()
	cam.fov = 15.0
	vp.add_child(cam)
	cam.position = Vector3(1.3, 2.3, -5.5)
	cam.look_at(Vector3(0.0, 1.95, 0.0))
	var key := DirectionalLight3D.new()
	key.light_energy = 1.6
	key.rotation_degrees = Vector3(-30, 160, 0)
	vp.add_child(key)
	var rim := OmniLight3D.new()
	rim.light_color = c.get("ember", Color(1.0, 0.55, 0.2))
	rim.light_energy = 2.5
	rim.omni_range = 4.0
	rim.position = Vector3(-1.0, 2.6, 1.4)
	vp.add_child(rim)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.5, 0.45)
	env.environment.ambient_light_energy = 0.8
	vp.add_child(env)

	# Quelques images pour que l'animation et les matériaux soient en place.
	for i in 4:
		await RenderingServer.frame_post_draw
	if not is_instance_valid(vp):
		return
	var img := vp.get_texture().get_image()
	if "--hud-test" in OS.get_cmdline_user_args():
		img.save_png("user://portrait_%s.png" % class_id)
	_cache[class_id] = ImageTexture.create_from_image(img)
	_pending.erase(class_id)
	vp.queue_free()
	portrait_ready.emit(class_id)
