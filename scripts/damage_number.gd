extends Label3D
## Chiffre de dégâts qui jaillit au-dessus d'un ennemi touché puis s'efface.
## Créé en code : `DamageNumber.new()`, régler `amount` et `position`, puis l'ajouter.
## `element` colore le chiffre (voir scripts/elements.gd).

const Elements := preload("res://scripts/elements.gd")

var amount := 1.0
var color := Color(1.0, 0.86, 0.55)
var element := ""


func _ready() -> void:
	add_to_group("damage_numbers")
	if element != "":
		color = Elements.COLORS.get(element, color)
	text = "%d" % roundi(amount) if is_equal_approx(amount, roundf(amount)) else "%.1f" % amount
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	fixed_size = true
	pixel_size = 0.0015
	font_size = 34 if amount < 10.0 else 44
	outline_size = 10
	outline_modulate = Color(0, 0, 0, 0.85)
	modulate = color
	render_priority = 10
	var drift := Vector3(randf_range(-0.5, 0.5), 1.3, 0.0)
	var t := create_tween().set_parallel()
	t.tween_property(self, "position", position + drift, 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(self, "modulate:a", 0.0, 0.3).set_delay(0.3)
	t.chain().tween_callback(queue_free)
