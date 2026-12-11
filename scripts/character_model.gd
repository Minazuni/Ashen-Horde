extends Node3D
## Modèle 3D animé d'un personnage (héros ou gardien) : charge un .glb KayKit,
## l'habille en sombre et enchaîne les animations en fondu.
## Le modèle regarde vers +Z ; on le tourne pour qu'il regarde vers -Z
## comme le reste du jeu.

const ModelStyle := preload("res://scripts/model_style.gd")

var model: Node3D
var anim: AnimationPlayer
var skeleton: Skeleton3D
var current := ""


## Charge le modèle `path`, mis à l'échelle `scale_factor`, sans les maillages `hidden`.
func setup(path: String, scale_factor: float, style: String, overrides := {}, hidden := []) -> void:
	if model:
		model.queue_free()
	model = (load(path) as PackedScene).instantiate()
	model.scale = Vector3.ONE * scale_factor
	model.rotation.y = PI
	add_child(model)
	ModelStyle.hide_meshes(model, hidden)
	ModelStyle.apply(model, style, overrides)
	anim = model.find_child("AnimationPlayer", true, false)
	skeleton = model.find_child("Skeleton3D", true, false)
	_upper = null
	current = ""
	for name in ["Idle", "Running_A", "Running_B", "Running_C", "Walking_A", "Walking_D_Skeletons",
			"Jump_Idle", "2H_Melee_Attack_Spinning", "Spellcasting", "Blocking"]:
		if anim and anim.has_animation(name):
			anim.get_animation(name).loop_mode = Animation.LOOP_LINEAR


## Joue `name` (sans recommencer s'il tourne déjà), avec un fondu de `blend` s.
func play(name: String, blend := 0.15, speed := 1.0) -> void:
	if anim == null or not anim.has_animation(name):
		return
	anim.speed_scale = speed
	if current == name and anim.is_playing():
		return
	current = name
	anim.play(name, blend)


## Rejoue `name` depuis le début (attaques, coups reçus).
func replay(name: String, blend := 0.08, speed := 1.0) -> void:
	current = ""
	play(name, blend, speed)
	if anim and anim.has_animation(name):
		anim.seek(0.0, true)


## Attache une scène (arme…) à un os, par ex. "handslot.r".
func attach(bone: String, scene_path: String, style: String, overrides := {}) -> Node3D:
	if skeleton == null:
		return null
	var slot := BoneAttachment3D.new()
	slot.bone_name = bone
	skeleton.add_child(slot)
	var item: Node3D = (load(scene_path) as PackedScene).instantiate()
	slot.add_child(item)
	ModelStyle.apply(item, style, overrides)
	return item


## Image figée de la pose actuelle (traînée du dash) : copie sans animation.
func snapshot(material: Material) -> Node3D:
	var copy: Node3D = model.duplicate(0)
	for ap in copy.find_children("*", "AnimationPlayer", true, false):
		ap.queue_free()
	var skel: Skeleton3D = copy.find_child("Skeleton3D", true, false)
	if skel and skeleton:
		for i in skeleton.get_bone_count():
			skel.set_bone_pose(i, skeleton.get_bone_pose(i))
	for mi in copy.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return copy


## Os du haut du corps : une attaque ne touche qu'eux, les jambes continuent de courir.
const UPPER_BONES := ["spine", "chest", "upperarm", "lowerarm", "hand", "wrist", "head"]
## Os des bras seulement : gestes qui ne doivent bouger ni le buste ni la tête.
const ARM_BONES := ["upperarm", "lowerarm", "hand", "wrist"]
## Gestes limités aux bras (tir d'arbalète de la Rôdeuse : la tête reste fixe).
const ARMS_ONLY := ["2H_Ranged_Shoot"]
var _upper: AnimationPlayer
## Vrai pour le héros local : ses gestes sont rejoués chez les alliés.
var broadcast := false


## Joue `name` sur le haut du corps seulement (coup d'épée, tir, lancer), par-dessus
## l'animation en cours. Un second lecteur, traité après le premier, ne contient que
## les pistes du haut du corps : il les écrase le temps du geste.
func upper_action(name: String, speed := 1.0) -> void:
	if anim == null or not anim.has_animation(name):
		return
	if _upper == null:
		_upper = AnimationPlayer.new()
		_upper.name = "UpperPlayer"
		_upper.deterministic = false
		anim.get_parent().add_child(_upper)
		_upper.root_node = anim.root_node
		_upper.add_animation_library("", AnimationLibrary.new())
	var lib := _upper.get_animation_library("")
	if not lib.has_animation(name):
		var a: Animation = anim.get_animation(name).duplicate(true)
		for i in range(a.get_track_count() - 1, -1, -1):
			var bone := String(a.track_get_path(i).get_concatenated_subnames())
			var keep := false
			for b in (ARM_BONES if name in ARMS_ONLY else UPPER_BONES):
				if bone.begins_with(b):
					keep = true
					break
			if not keep:
				a.remove_track(i)
		a.loop_mode = Animation.LOOP_NONE
		lib.add_animation(name, a)
	_upper.stop()
	_upper.speed_scale = speed
	_upper.play(name)
	if broadcast and Net.game:
		Net.game.send_fx("gesture", [name, speed])
