extends SceneTree
## Génère l'icône du jeu : la tête d'un guerrier squelette aux yeux de braise, sur
## un fond sombre aux coins arrondis bordé de bronze.
## Résultat : res://icon.png (512 px, fenêtre et barre des tâches) et res://icon.ico
## (16 à 256 px, icône de l'exécutable Windows).
## Lancer (fenêtre nécessaire pour le rendu 3D, pas --headless) :
##   Godot_v4.7.2-stable_win64_console.exe --path . -s tools/gen_icon.gd

const ModelStyle := preload("res://scripts/model_style.gd")
const MODEL := "res://assets/models/kaykit/skeletons/Skeleton_Warrior.glb"
const SIZE := 512
const ICO_SIZES := [16, 24, 32, 48, 64, 128, 256]
const EYES := Color(1.0, 0.45, 0.12)
const BG := Color(0.06, 0.055, 0.07)
const GLOW := Color(0.85, 0.33, 0.1)
const BORDER := Color(0.72, 0.55, 0.3)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var head := await _render_head()
	var icon := _background()
	icon.blend_rect(head, Rect2i(Vector2i.ZERO, head.get_size()), Vector2i.ZERO)
	_border(icon)
	icon.save_png("res://icon.png")
	_save_ico(icon, "res://icon.ico")
	print("ICON saved res://icon.png res://icon.ico")
	quit()


func _render_head() -> Image:
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var s := Node3D.new()
	vp.add_child(s)

	var m: Node3D = (load(MODEL) as PackedScene).instantiate()
	s.add_child(m)
	# Plus clair que dans le jeu : l'icône doit se lire même en 16 px.
	ModelStyle.apply(m, "undead", {"darken": 0.95, "grime": 0.25, "desaturate": 0.6})
	for mi in m.find_children("*_Eyes", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _eye_material())
	var ap: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
	if ap and ap.has_animation("Idle"):
		ap.play("Idle")
		ap.seek(0.3, true)
		ap.pause()
	m.rotation.y = deg_to_rad(-14)

	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.45, 0.48, 0.6)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	we.environment = e
	s.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(0.85, 0.88, 1.0)
	key.light_energy = 1.4
	key.rotation_degrees = Vector3(-25, -35, 0)
	s.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(1.0, 0.55, 0.22)
	rim.light_energy = 2.2
	rim.rotation_degrees = Vector3(-10, 150, 0)
	s.add_child(rim)
	var cam := Camera3D.new()
	cam.fov = 30.0
	s.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.62, 3.3), Vector3(0, 1.5, 0))
	cam.current = true

	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	vp.queue_free()
	return img


## Coins arrondis : 0 dehors, 1 dedans, avec un bord adouci d'un pixel.
func _inside(x: float, y: float, margin: float, radius: float) -> float:
	var lo := margin + radius
	var hi := SIZE - 1 - margin - radius
	var dx := maxf(maxf(lo - x, x - hi), 0.0)
	var dy := maxf(maxf(lo - y, y - hi), 0.0)
	return clampf(radius - sqrt(dx * dx + dy * dy) + 0.5, 0.0, 1.0)


func _background() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var c := Vector2(SIZE * 0.5, SIZE * 0.72)
	for y in SIZE:
		for x in SIZE:
			var a := _inside(x, y, 8.0, 96.0)
			if a <= 0.0:
				continue
			# Lueur de braise sous la tête.
			var g := clampf(1.0 - Vector2(x, y).distance_to(c) / (SIZE * 0.55), 0.0, 1.0)
			var col := BG.lerp(GLOW, g * g * 0.55)
			col.a = a
			img.set_pixel(x, y, col)
	return img


func _border(img: Image) -> void:
	for y in SIZE:
		for x in SIZE:
			var outer := _inside(x, y, 8.0, 96.0)
			var inner := _inside(x, y, 22.0, 82.0)
			var ring := outer - inner
			# Le cadre découpe aussi la tête : rien ne dépasse des coins arrondis.
			var under := img.get_pixel(x, y)
			var col := under.lerp(BORDER, ring) if ring > 0.0 else under
			col.a = outer
			img.set_pixel(x, y, col)


## Fichier .ico : une image PNG par taille (format accepté depuis Windows Vista).
func _save_ico(src: Image, path: String) -> void:
	var pngs: Array[PackedByteArray] = []
	for s in ICO_SIZES:
		var im := src.duplicate() as Image
		im.resize(s, s, Image.INTERPOLATE_LANCZOS)
		pngs.append(im.save_png_to_buffer())
	var buf := StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_u16(0)
	buf.put_u16(1)
	buf.put_u16(ICO_SIZES.size())
	var offset := 6 + 16 * ICO_SIZES.size()
	for i in ICO_SIZES.size():
		var s: int = ICO_SIZES[i]
		buf.put_u8(0 if s >= 256 else s)
		buf.put_u8(0 if s >= 256 else s)
		buf.put_u8(0)
		buf.put_u8(0)
		buf.put_u16(1)
		buf.put_u16(32)
		buf.put_u32(pngs[i].size())
		buf.put_u32(offset)
		offset += pngs[i].size()
	for p in pngs:
		buf.put_data(p)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(buf.data_array)
	f.close()


## Yeux de braise moins éblouissants que dans le jeu : ils restent orange.
func _eye_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = EYES
	m.emission_enabled = true
	m.emission = EYES
	m.emission_energy_multiplier = 1.6
	return m
