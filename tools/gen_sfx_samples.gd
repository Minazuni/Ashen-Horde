extends SceneTree
## Échantillons de bruitages : trois packs de rechange pour les 20 effets du jeu, à
## écouter et comparer avec les sons actuels avant d'en choisir.
##
##   godot --headless --path . --script res://tools/gen_sfx_samples.gd
##
## Résultat (hors du jeu, dossier ignoré par Godot) :
##   samples/A_lourd/*.wav, samples/B_retro/*.wav, samples/C_arcane/*.wav
##   samples/ecoute.html : page d'écoute (sons intégrés, s'ouvre dans un navigateur).
##
## Installer un choix dans le jeu (remplace assets/audio/<son>.wav) :
##   ... --script res://tools/gen_sfx_samples.gd -- --install=B            (tout un pack)
##   ... --script res://tools/gen_sfx_samples.gd -- --install=hit:A,gem:C  (son par son)
## puis : godot --headless --path . --import

const SR := 22050
const OUT := "res://samples/"

const PACKS := {
	"A": {"dir": "A_lourd", "name": "A · Lourd", "desc": "Grave et percutant : chocs sourds, os qui craquent, grondements."},
	"B": {"dir": "B_retro", "name": "B · Rétro", "desc": "8-bit façon arcade : ondes carrées, arpèges, bruit granuleux."},
	"C": {"dir": "C_arcane", "name": "C · Arcane", "desc": "Cristallin et mystique : cloches, verre, chœurs et écho."},
}

## Effets du jeu (nom du fichier, libellé, quand on l'entend).
const SOUNDS := [
	["hit", "Coup porté", "un ennemi est touché"],
	["swing", "Épée", "coup d'épée ou d'espadon"],
	["throw", "Lancer", "couteaux, haches"],
	["dash", "Dash", "esquive"],
	["magic", "Magie", "braises, âmes"],
	["bolt", "Carreau", "arbalète"],
	["death", "Mort d'un ennemi", "un squelette tombe"],
	["gem", "Âme ramassée", "XP"],
	["level_up", "Niveau supérieur", "montée de niveau"],
	["click", "Clic", "menus"],
	["hurt", "Blessure", "le joueur est touché"],
	["explosion", "Explosion", "bombe, météore"],
	["skill", "Compétence", "E ou R"],
	["equip", "Équipement", "touche F"],
	["pickup", "Objet ramassé", "cœur, aimant, bottes…"],
	["reroll", "Relance", "relancer les bénédictions"],
	["roar", "Rugissement", "réveil d'un gardien"],
	["portal", "Portail", "entrée dans le portail"],
	["revive", "Relevé", "un allié te relève"],
	["boss_down", "Gardien vaincu", "chute d'un gardien"],
]

var rng := RandomNumberGenerator.new()
## Octets WAV de chaque son généré : _bytes[pack][nom].
var _bytes := {}


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var root := ProjectSettings.globalize_path(OUT)
	DirAccess.make_dir_recursive_absolute(root)
	if "--variants" in OS.get_cmdline_user_args():
		_variants()
		quit()
		return
	# Dossier ignoré par Godot : ni importé ni exporté avec le jeu.
	FileAccess.open(root + ".gdignore", FileAccess.WRITE).store_string("")
	for p in PACKS:
		DirAccess.make_dir_recursive_absolute(root + PACKS[p].dir)
		_bytes[p] = {}
		for s in SOUNDS:
			rng.seed = hash(p + s[0])
			var b: PackedFloat32Array = call("_%s_%s" % [p.to_lower(), s[0]])
			_save(b, p, s[0])
	_write_page()
	var install := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--install="):
			install = arg.substr(10)
	if install != "":
		_install(install)
	print("ECHANTILLONS %d sons en %.1f s -> %s" % [PACKS.size() * SOUNDS.size(),
			(Time.get_ticks_msec() - t0) / 1000.0, root + "ecoute.html"])
	quit()


# ---------- outils de synthèse ----------

func buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * SR))
	return b


func noise() -> float:
	return rng.randf() * 2.0 - 1.0


func lp(fc: float) -> float:
	return 1.0 - exp(-TAU * clampf(fc, 10.0, SR * 0.45) / SR)


static func midi(n: float) -> float:
	return 440.0 * pow(2.0, (n - 69.0) / 12.0)


## Forme d'onde (phase en tours).
static func osc(kind: String, ph: float) -> float:
	var p := ph - floorf(ph)
	match kind:
		"sq":
			return 1.0 if p < 0.5 else -1.0
		"pulse":
			return 1.0 if p < 0.25 else -1.0
		"saw":
			return 2.0 * p - 1.0
		"tri":
			return 4.0 * absf(p - 0.5) - 1.0
	return sin(TAU * p)


## Note qui glisse de f0 à f1 (exponentiellement) ; decay > 0 : extinction rapide.
func tone(b: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, kind := "sin",
		vol := 1.0, decay := 0.0, attack := 0.003, vib := 0.0, vib_rate := 6.0) -> void:
	var n0 := int(start * SR)
	var ph := 0.0
	for i in int(dur * SR):
		var idx := n0 + i
		if idx >= b.size():
			break
		var t := float(i) / SR
		var f := f0 * pow(f1 / f0, t / dur) * (1.0 + vib * sin(TAU * vib_rate * t))
		ph += f / SR
		var env := minf(t / attack, 1.0) * minf((dur - t) / (dur * 0.12 + 0.002), 1.0)
		if decay > 0.0:
			env *= exp(-t * decay)
		b[idx] += osc(kind, ph) * env * vol


## Suite de notes (midi), chacune `step` s.
func notes(b: PackedFloat32Array, start: float, list: Array, step: float, kind := "sq", vol := 0.6,
		decay := 8.0, hold := 1.0) -> void:
	for k in list.size():
		var f := midi(list[k])
		tone(b, start + k * step, step * hold, f, f, kind, vol, decay)


## Souffle de bruit filtré dont la coupure glisse de fc0 à fc1 ; hp : garde les aigus.
func nburst(b: PackedFloat32Array, start: float, dur: float, fc0: float, fc1: float, vol := 1.0,
		decay := 0.0, hp := false, shape := false) -> void:
	var n0 := int(start * SR)
	var y := 0.0
	var y2 := 0.0
	for i in int(dur * SR):
		var idx := n0 + i
		if idx >= b.size():
			break
		var t := float(i) / SR
		var u := t / dur
		var a := lp(fc0 * pow(fc1 / fc0, u))
		var x := noise()
		y += a * (x - y)
		y2 += a * (y - y2)
		var v := (x - y2) if hp else y2
		var env := minf(t * 600.0, 1.0) * minf((dur - t) / (dur * 0.1 + 0.002), 1.0)
		if decay > 0.0:
			env *= exp(-t * decay)
		if shape:
			env *= sin(PI * u)
		b[idx] += v * env * vol * 2.0


## Cloche : partiels inharmoniques ; metal : rapports plus métalliques.
func bell(b: PackedFloat32Array, start: float, f: float, vol := 1.0, decay := 0.4, metal := false) -> void:
	var parts := [[1.0, 1.0], [2.0, 0.45], [2.76, 0.3], [5.4, 0.12]]
	if metal:
		parts = [[1.0, 1.0], [1.47, 0.6], [2.09, 0.5], [2.56, 0.35], [3.9, 0.2]]
	var n0 := int(start * SR)
	for p in parts:
		var w: float = TAU * f * p[0] / SR
		var amp: float = p[1] * vol
		var k: float = (1.0 + p[0] * 0.3) / decay
		for i in int(minf(decay * 6.0, 4.0) * SR):
			var idx := n0 + i
			if idx >= b.size():
				break
			var t := float(i) / SR
			b[idx] += sin(w * i) * amp * exp(-t * k) * minf(t * 800.0, 1.0)


## Chœur : voyelle douce, vibrato, attaque lente.
func choir(b: PackedFloat32Array, start: float, dur: float, f: float, vol := 0.4, attack := 0.3) -> void:
	var n0 := int(start * SR)
	var ph := 0.0
	var release := 0.6
	for i in int((dur + release) * SR):
		var idx := n0 + i
		if idx >= b.size():
			break
		var t := float(i) / SR
		var env := minf(t / attack, 1.0)
		if t > dur:
			env *= maxf(1.0 - (t - dur) / release, 0.0)
		ph += TAU * f * (1.0 + 0.005 * sin(t * TAU * 5.0)) / SR
		b[idx] += (sin(ph) + 0.4 * sin(ph * 2.0) + 0.18 * sin(ph * 3.0)) * env * vol


## Corde pincée (Karplus-Strong).
func pluck(b: PackedFloat32Array, start: float, f: float, dur: float, vol := 1.0, damp := 0.985) -> void:
	var period := maxi(int(SR / f), 2)
	var ring := PackedFloat32Array()
	ring.resize(period)
	for k in period:
		ring[k] = noise()
	var n0 := int(start * SR)
	for i in int(dur * SR):
		var idx := n0 + i
		if idx >= b.size():
			break
		var k := i % period
		var v := ring[k]
		ring[k] = (v + ring[(k + 1) % period]) * 0.5 * damp
		b[idx] += v * vol


## Écho (ligne à retard bouclée).
func echo(b: PackedFloat32Array, delay: float, feedback: float, mix := 0.5) -> void:
	var d := int(delay * SR)
	var wet := PackedFloat32Array()
	wet.resize(b.size())
	for i in b.size():
		var prev := wet[i - d] if i >= d else 0.0
		wet[i] = b[i - d] * mix + prev * feedback if i >= d else 0.0
	for i in b.size():
		b[i] += wet[i]


## Son granuleux 8-bit : échantillonnage bas et amplitude en paliers.
func crush(b: PackedFloat32Array, hold := 3, levels := 12.0) -> void:
	var held := 0.0
	for i in b.size():
		if i % hold == 0:
			held = roundf(b[i] * levels) / levels
		b[i] = held


## Choc grave (grosse caisse) : sinus qui plonge.
func thump(b: PackedFloat32Array, start: float, f0: float, f1: float, dur: float, vol := 1.0) -> void:
	tone(b, start, dur, f0, f1, "sin", vol, 6.0 / dur, 0.001)


# ---------- pack A : lourd ----------

func _a_hit() -> PackedFloat32Array:
	var b := buf(0.16)
	thump(b, 0.0, 150.0, 50.0, 0.14, 1.0)
	nburst(b, 0.0, 0.08, 1800.0, 300.0, 0.8, 35.0)
	nburst(b, 0.0, 0.02, 4000.0, 2000.0, 0.4, 0.0, true)
	return b


func _a_swing() -> PackedFloat32Array:
	var b := buf(0.32)
	nburst(b, 0.0, 0.3, 250.0, 1600.0, 1.0, 0.0, false, true)
	thump(b, 0.2, 90.0, 50.0, 0.1, 0.35)
	return b


func _a_throw() -> PackedFloat32Array:
	var b := buf(0.24)
	nburst(b, 0.0, 0.22, 300.0, 1300.0, 1.0, 0.0, false, true)
	# Tournoiement : le souffle palpite.
	for i in b.size():
		b[i] *= 0.6 + 0.4 * sin(TAU * 28.0 * i / SR)
	return b


func _a_dash() -> PackedFloat32Array:
	var b := buf(0.32)
	nburst(b, 0.0, 0.3, 150.0, 1100.0, 1.0, 0.0, false, true)
	tone(b, 0.0, 0.25, 55.0, 80.0, "sin", 0.6, 8.0, 0.04)
	return b


func _a_magic() -> PackedFloat32Array:
	var b := buf(0.34)
	tone(b, 0.0, 0.3, 240.0, 110.0, "saw", 0.35, 9.0)
	nburst(b, 0.0, 0.3, 900.0, 300.0, 0.9, 7.0)
	for c in 6:
		nburst(b, rng.randf_range(0.0, 0.22), 0.012, 3000.0, 3000.0, 0.5, 0.0, true)
	return b


func _a_bolt() -> PackedFloat32Array:
	var b := buf(0.26)
	pluck(b, 0.0, 95.0, 0.25, 0.9, 0.975)
	thump(b, 0.0, 120.0, 60.0, 0.06, 0.6)
	nburst(b, 0.0, 0.015, 5000.0, 3000.0, 0.5, 0.0, true)
	return b


func _a_death() -> PackedFloat32Array:
	var b := buf(0.45)
	for c in 7:
		var s := rng.randf_range(0.0, 0.25)
		tone(b, s, 0.05, rng.randf_range(450.0, 1100.0), 300.0, "tri", 0.5, 70.0, 0.001)
		nburst(b, s, 0.03, 2500.0, 800.0, 0.4, 60.0)
	thump(b, 0.05, 95.0, 35.0, 0.35, 1.0)
	return b


func _a_gem() -> PackedFloat32Array:
	var b := buf(0.3)
	bell(b, 0.0, 880.0, 0.8, 0.12)
	bell(b, 0.0, 440.0, 0.4, 0.1)
	return b


func _a_level_up() -> PackedFloat32Array:
	var b := buf(1.5)
	var ns := [62, 65, 69, 74]
	for k in ns.size():
		bell(b, k * 0.1, midi(ns[k]), 0.8, 0.5)
	thump(b, 0.4, 90.0, 45.0, 0.5, 0.6)
	for n in [50, 57, 62]:
		choir(b, 0.4, 0.6, midi(n), 0.3, 0.1)
	return b


func _a_click() -> PackedFloat32Array:
	var b := buf(0.07)
	tone(b, 0.0, 0.06, 420.0, 300.0, "tri", 0.8, 70.0, 0.001)
	nburst(b, 0.0, 0.01, 2000.0, 1000.0, 0.4)
	return b


func _a_hurt() -> PackedFloat32Array:
	var b := buf(0.4)
	tone(b, 0.0, 0.38, 85.0, 45.0, "saw", 0.9, 7.0, 0.002, 0.08, 20.0)
	nburst(b, 0.0, 0.2, 900.0, 200.0, 0.8, 12.0)
	thump(b, 0.0, 120.0, 40.0, 0.2, 0.8)
	for i in b.size():
		b[i] = tanh(b[i] * 2.5)
	return b


func _a_explosion() -> PackedFloat32Array:
	var b := buf(1.5)
	nburst(b, 0.0, 1.45, 2200.0, 90.0, 1.4, 3.0)
	thump(b, 0.0, 70.0, 28.0, 1.2, 1.2)
	for c in 10:
		nburst(b, rng.randf_range(0.05, 0.6), 0.04, 1500.0, 500.0, 0.4, 30.0)
	return b


func _a_skill() -> PackedFloat32Array:
	var b := buf(0.65)
	tone(b, 0.0, 0.6, 90.0, 360.0, "saw", 0.35, 0.0, 0.2)
	nburst(b, 0.0, 0.6, 200.0, 2500.0, 0.8, 0.0, false, true)
	thump(b, 0.5, 110.0, 45.0, 0.15, 0.7)
	return b


func _a_equip() -> PackedFloat32Array:
	var b := buf(1.1)
	bell(b, 0.0, 196.0, 1.0, 0.6, true)
	thump(b, 0.0, 100.0, 50.0, 0.15, 0.6)
	return b


func _a_pickup() -> PackedFloat32Array:
	var b := buf(0.5)
	bell(b, 0.0, midi(67), 0.7, 0.25)
	bell(b, 0.09, midi(74), 0.7, 0.3)
	thump(b, 0.0, 140.0, 70.0, 0.08, 0.4)
	return b


func _a_reroll() -> PackedFloat32Array:
	var b := buf(0.45)
	for c in 5:
		nburst(b, 0.02 + c * 0.07, 0.06, 900.0, 400.0, 0.8, 40.0)
		thump(b, 0.02 + c * 0.07, 160.0, 90.0, 0.04, 0.3)
	return b


func _a_roar() -> PackedFloat32Array:
	var b := buf(1.9)
	tone(b, 0.0, 1.8, 52.0, 38.0, "saw", 0.9, 0.0, 0.2, 0.12, 7.0)
	tone(b, 0.0, 1.8, 78.0, 57.0, "saw", 0.5, 0.0, 0.25, 0.1, 5.0)
	nburst(b, 0.0, 1.8, 700.0, 250.0, 0.9, 0.0, false, true)
	for i in b.size():
		b[i] = tanh(b[i] * 3.0)
	var y := 0.0
	for i in b.size():
		y += lp(900.0) * (b[i] - y)
		b[i] = y
	return b


func _a_portal() -> PackedFloat32Array:
	var b := buf(1.5)
	tone(b, 0.0, 1.4, 55.0, 110.0, "saw", 0.4, 0.0, 0.3)
	nburst(b, 0.0, 1.4, 150.0, 1800.0, 0.8, 0.0, false, true)
	for k in 3:
		tone(b, k * 0.15, 1.0, midi(50 + k * 7), midi(62 + k * 7), "sin", 0.25, 0.0, 0.3)
	return b


func _a_revive() -> PackedFloat32Array:
	var b := buf(1.6)
	for n in [50, 53, 57]:
		choir(b, 0.0, 0.5, midi(n), 0.35, 0.15)
	for n in [50, 54, 57, 62]:
		choir(b, 0.55, 0.6, midi(n), 0.35, 0.2)
	thump(b, 0.55, 80.0, 45.0, 0.4, 0.5)
	return b


func _a_boss_down() -> PackedFloat32Array:
	var b := buf(2.6)
	nburst(b, 0.0, 2.2, 1500.0, 60.0, 1.5, 1.8)
	thump(b, 0.0, 60.0, 24.0, 2.0, 1.3)
	for n in [33, 40, 45, 48]:
		choir(b, 0.15, 1.8, midi(n), 0.3, 0.4)
	return b


# ---------- pack B : rétro ----------

func _b_hit() -> PackedFloat32Array:
	var b := buf(0.1)
	tone(b, 0.0, 0.09, 260.0, 70.0, "sq", 0.6, 25.0, 0.001)
	nburst(b, 0.0, 0.05, 6000.0, 6000.0, 0.5, 40.0)
	crush(b, 4, 8.0)
	return b


func _b_swing() -> PackedFloat32Array:
	var b := buf(0.18)
	tone(b, 0.0, 0.16, 1300.0, 300.0, "sq", 0.35, 10.0, 0.001)
	nburst(b, 0.0, 0.16, 3000.0, 800.0, 0.6, 12.0, true)
	crush(b, 3, 10.0)
	return b


func _b_throw() -> PackedFloat32Array:
	var b := buf(0.14)
	tone(b, 0.0, 0.12, 700.0, 1700.0, "pulse", 0.4, 10.0, 0.001)
	crush(b, 3, 10.0)
	return b


func _b_dash() -> PackedFloat32Array:
	var b := buf(0.22)
	tone(b, 0.0, 0.2, 250.0, 1000.0, "sq", 0.35, 6.0, 0.001)
	nburst(b, 0.0, 0.2, 800.0, 5000.0, 0.5, 6.0, true)
	crush(b, 4, 10.0)
	return b


func _b_magic() -> PackedFloat32Array:
	var b := buf(0.22)
	notes(b, 0.0, [84, 88, 91, 96], 0.045, "pulse", 0.45, 10.0)
	crush(b, 2, 14.0)
	return b


func _b_bolt() -> PackedFloat32Array:
	var b := buf(0.14)
	tone(b, 0.0, 0.13, 1400.0, 180.0, "sq", 0.5, 8.0, 0.001)
	crush(b, 3, 10.0)
	return b


func _b_death() -> PackedFloat32Array:
	var b := buf(0.35)
	notes(b, 0.0, [60, 55, 51, 48, 43], 0.05, "sq", 0.5, 6.0)
	nburst(b, 0.0, 0.3, 2500.0, 400.0, 0.5, 8.0)
	crush(b, 4, 8.0)
	return b


func _b_gem() -> PackedFloat32Array:
	var b := buf(0.25)
	tone(b, 0.0, 0.06, midi(83), midi(83), "sq", 0.45, 0.0, 0.001)
	tone(b, 0.06, 0.18, midi(88), midi(88), "sq", 0.45, 14.0, 0.001)
	return b


func _b_level_up() -> PackedFloat32Array:
	var b := buf(1.0)
	notes(b, 0.0, [72, 76, 79, 84, 88, 91], 0.06, "sq", 0.4, 4.0)
	for n in [84, 88, 91]:
		tone(b, 0.4, 0.5, midi(n), midi(n), "pulse", 0.25, 3.0, 0.002, 0.01, 8.0)
	crush(b, 2, 16.0)
	return b


func _b_click() -> PackedFloat32Array:
	var b := buf(0.04)
	tone(b, 0.0, 0.035, 1000.0, 1000.0, "sq", 0.5, 40.0, 0.001)
	return b


func _b_hurt() -> PackedFloat32Array:
	var b := buf(0.3)
	tone(b, 0.0, 0.28, 170.0, 70.0, "sq", 0.5, 5.0, 0.001, 0.15, 30.0)
	nburst(b, 0.0, 0.12, 4000.0, 1000.0, 0.5, 18.0)
	crush(b, 4, 8.0)
	return b


func _b_explosion() -> PackedFloat32Array:
	var b := buf(0.8)
	nburst(b, 0.0, 0.78, 3000.0, 200.0, 1.4, 4.0)
	tone(b, 0.0, 0.5, 90.0, 35.0, "sq", 0.4, 5.0, 0.001)
	crush(b, 8, 8.0)
	return b


func _b_skill() -> PackedFloat32Array:
	var b := buf(0.45)
	notes(b, 0.0, [60, 64, 67, 72, 76, 79, 84], 0.05, "sq", 0.35, 6.0, 1.3)
	nburst(b, 0.0, 0.4, 1000.0, 6000.0, 0.25, 0.0, true, true)
	crush(b, 3, 12.0)
	return b


func _b_equip() -> PackedFloat32Array:
	var b := buf(0.4)
	notes(b, 0.0, [67, 79], 0.1, "tri", 0.6, 5.0, 1.5)
	tone(b, 0.2, 0.18, midi(74), midi(74), "sq", 0.25, 8.0)
	return b


func _b_pickup() -> PackedFloat32Array:
	var b := buf(0.3)
	notes(b, 0.0, [76, 81, 88], 0.06, "sq", 0.4, 8.0, 1.2)
	return b


func _b_reroll() -> PackedFloat32Array:
	var b := buf(0.35)
	for c in 6:
		tone(b, c * 0.05, 0.03, 600.0 + c * 150.0, 600.0 + c * 150.0, "sq", 0.35, 30.0, 0.001)
		nburst(b, c * 0.05, 0.02, 6000.0, 6000.0, 0.3, 50.0)
	crush(b, 3, 10.0)
	return b


func _b_roar() -> PackedFloat32Array:
	var b := buf(1.3)
	tone(b, 0.0, 1.25, 70.0, 45.0, "sq", 0.6, 1.2, 0.05, 0.25, 9.0)
	nburst(b, 0.0, 1.2, 1200.0, 300.0, 0.7, 1.5)
	crush(b, 6, 8.0)
	return b


func _b_portal() -> PackedFloat32Array:
	var b := buf(1.1)
	for r in 3:
		notes(b, r * 0.3, [60 + r * 5, 64 + r * 5, 67 + r * 5, 72 + r * 5], 0.07, "tri", 0.45, 4.0, 1.5)
	crush(b, 2, 16.0)
	return b


func _b_revive() -> PackedFloat32Array:
	var b := buf(1.0)
	notes(b, 0.0, [67, 71, 74, 79], 0.09, "sq", 0.35, 3.0, 1.4)
	for n in [79, 83, 86]:
		tone(b, 0.4, 0.55, midi(n), midi(n), "tri", 0.3, 3.0, 0.002)
	return b


func _b_boss_down() -> PackedFloat32Array:
	var b := buf(1.8)
	nburst(b, 0.0, 1.0, 3000.0, 150.0, 1.3, 3.0)
	notes(b, 0.6, [72, 67, 64, 60, 55, 48], 0.12, "sq", 0.35, 4.0, 1.2)
	crush(b, 6, 10.0)
	return b


# ---------- pack C : arcane ----------

func _c_hit() -> PackedFloat32Array:
	var b := buf(0.25)
	nburst(b, 0.0, 0.03, 6000.0, 3000.0, 0.7, 0.0, true)
	bell(b, 0.0, 2300.0, 0.35, 0.05)
	thump(b, 0.0, 180.0, 90.0, 0.06, 0.5)
	echo(b, 0.06, 0.25, 0.3)
	return b


func _c_swing() -> PackedFloat32Array:
	var b := buf(0.45)
	nburst(b, 0.0, 0.26, 900.0, 5500.0, 0.9, 0.0, true, true)
	tone(b, 0.0, 0.25, 1500.0, 2600.0, "sin", 0.12, 0.0, 0.05)
	echo(b, 0.08, 0.3, 0.35)
	return b


func _c_throw() -> PackedFloat32Array:
	var b := buf(0.35)
	nburst(b, 0.0, 0.18, 1200.0, 4500.0, 0.8, 0.0, true, true)
	bell(b, 0.12, 3200.0, 0.2, 0.05)
	echo(b, 0.07, 0.25, 0.3)
	return b


func _c_dash() -> PackedFloat32Array:
	var b := buf(0.5)
	nburst(b, 0.0, 0.25, 600.0, 4000.0, 0.8, 0.0, true, true)
	tone(b, 0.0, 0.28, 600.0, 1900.0, "sin", 0.3, 4.0, 0.02)
	echo(b, 0.09, 0.35, 0.4)
	return b


func _c_magic() -> PackedFloat32Array:
	var b := buf(0.5)
	for c in 6:
		bell(b, c * 0.03 + rng.randf_range(0.0, 0.02), rng.randf_range(1800.0, 4200.0), 0.35, 0.08)
	tone(b, 0.0, 0.2, 900.0, 600.0, "sin", 0.3, 10.0)
	echo(b, 0.07, 0.35, 0.35)
	return b


func _c_bolt() -> PackedFloat32Array:
	var b := buf(0.4)
	pluck(b, 0.0, 330.0, 0.2, 0.7, 0.97)
	bell(b, 0.02, 2600.0, 0.3, 0.06)
	echo(b, 0.08, 0.3, 0.35)
	return b


func _c_death() -> PackedFloat32Array:
	var b := buf(0.7)
	# Verre qui se brise : pluie d'éclats aigus.
	for c in 14:
		bell(b, rng.randf_range(0.0, 0.18), rng.randf_range(2000.0, 5500.0), 0.25, rng.randf_range(0.03, 0.09))
	nburst(b, 0.0, 0.08, 7000.0, 3000.0, 0.6, 20.0, true)
	thump(b, 0.0, 140.0, 60.0, 0.2, 0.5)
	echo(b, 0.1, 0.3, 0.3)
	return b


func _c_gem() -> PackedFloat32Array:
	var b := buf(0.5)
	bell(b, 0.0, 2093.0, 0.6, 0.12)
	bell(b, 0.05, 3136.0, 0.4, 0.12)
	echo(b, 0.09, 0.3, 0.35)
	return b


func _c_level_up() -> PackedFloat32Array:
	var b := buf(1.9)
	var ns := [74, 76, 79, 81, 86, 88, 91]
	for k in ns.size():
		bell(b, k * 0.06, midi(ns[k]), 0.5, 0.35)
	for n in [62, 69, 74, 78]:
		choir(b, 0.3, 0.7, midi(n), 0.18, 0.3)
	echo(b, 0.14, 0.4, 0.4)
	return b


func _c_click() -> PackedFloat32Array:
	var b := buf(0.12)
	bell(b, 0.0, 3000.0, 0.5, 0.02)
	nburst(b, 0.0, 0.008, 8000.0, 8000.0, 0.3, 0.0, true)
	echo(b, 0.04, 0.2, 0.2)
	return b


func _c_hurt() -> PackedFloat32Array:
	var b := buf(0.6)
	bell(b, 0.0, 233.0, 0.7, 0.3, true)
	bell(b, 0.0, 247.0, 0.6, 0.3, true)
	nburst(b, 0.0, 0.15, 3000.0, 600.0, 0.6, 15.0)
	echo(b, 0.11, 0.3, 0.3)
	return b


func _c_explosion() -> PackedFloat32Array:
	var b := buf(1.8)
	nburst(b, 0.0, 1.2, 4000.0, 150.0, 1.2, 3.5)
	thump(b, 0.0, 80.0, 35.0, 0.9, 0.9)
	for n in [50, 51, 57]:
		choir(b, 0.05, 0.5, midi(n), 0.15, 0.05)
	for c in 8:
		bell(b, rng.randf_range(0.0, 0.3), rng.randf_range(1500.0, 4000.0), 0.15, 0.1)
	echo(b, 0.16, 0.35, 0.35)
	return b


func _c_skill() -> PackedFloat32Array:
	var b := buf(1.0)
	var ns := [69, 72, 76, 79, 84, 88]
	for k in ns.size():
		bell(b, k * 0.05, midi(ns[k]), 0.4, 0.2)
	nburst(b, 0.0, 0.5, 1000.0, 7000.0, 0.4, 0.0, true, true)
	echo(b, 0.12, 0.35, 0.4)
	return b


func _c_equip() -> PackedFloat32Array:
	var b := buf(1.6)
	# Bol chantant : deux sinus proches qui battent lentement.
	tone(b, 0.0, 1.5, 392.0, 392.0, "sin", 0.6, 2.2, 0.01)
	tone(b, 0.0, 1.5, 394.5, 394.5, "sin", 0.6, 2.2, 0.01)
	tone(b, 0.0, 1.5, 1078.0, 1078.0, "sin", 0.2, 3.5, 0.01)
	return b


func _c_pickup() -> PackedFloat32Array:
	var b := buf(0.7)
	for k in 3:
		bell(b, k * 0.07, midi([79, 83, 86][k]), 0.5, 0.18)
	echo(b, 0.1, 0.35, 0.35)
	return b


func _c_reroll() -> PackedFloat32Array:
	var b := buf(0.7)
	# Carillon à vent.
	for c in 9:
		bell(b, rng.randf_range(0.0, 0.3), midi([79, 81, 84, 86, 88, 91][rng.randi() % 6]), 0.3, 0.12)
	echo(b, 0.08, 0.3, 0.3)
	return b


func _c_roar() -> PackedFloat32Array:
	var b := buf(2.2)
	for n in [33, 34, 40]:
		choir(b, 0.0, 1.3, midi(n), 0.35, 0.25)
	nburst(b, 0.0, 1.4, 600.0, 200.0, 0.7, 0.0, false, true)
	tone(b, 0.0, 1.4, 60.0, 45.0, "saw", 0.3, 0.0, 0.3, 0.1, 6.0)
	echo(b, 0.2, 0.35, 0.35)
	return b


func _c_portal() -> PackedFloat32Array:
	var b := buf(1.9)
	for k in 6:
		var f := midi(74 + [0, 3, 7, 10, 14, 19][k])
		tone(b, k * 0.08, 1.2, f, f * 1.5, "sin", 0.15, 0.0, 0.3, 0.01, 7.0)
	nburst(b, 0.0, 1.3, 2000.0, 8000.0, 0.25, 0.0, true, true)
	echo(b, 0.15, 0.4, 0.4)
	return b


func _c_revive() -> PackedFloat32Array:
	var b := buf(1.9)
	for n in [62, 66, 69, 74]:
		choir(b, 0.0, 1.0, midi(n), 0.25, 0.3)
	for k in 5:
		bell(b, 0.3 + k * 0.08, midi([86, 90, 93, 98, 102][k]), 0.25, 0.2)
	echo(b, 0.15, 0.35, 0.35)
	return b


func _c_boss_down() -> PackedFloat32Array:
	var b := buf(3.0)
	nburst(b, 0.0, 1.8, 2500.0, 80.0, 1.3, 2.0)
	thump(b, 0.0, 60.0, 26.0, 1.5, 1.0)
	for n in [38, 45, 50, 53]:
		choir(b, 0.2, 1.5, midi(n), 0.25, 0.4)
	var ns := [93, 88, 86, 81, 79, 74]
	for k in ns.size():
		bell(b, 0.5 + k * 0.09, midi(ns[k]), 0.3, 0.3)
	echo(b, 0.18, 0.4, 0.35)
	return b


# ---------- fichiers ----------

## Normalise, adoucit les crêtes, fondu de fin, puis WAV mono 16 bits.
func _save(b: PackedFloat32Array, pack: String, name: String, dir := "", like := "") -> void:
	var m := 0.0001
	var sq := 0.0
	for v in b:
		m = maxf(m, absf(v))
		sq += v * v
	# Même volume moyen que le son actuel du jeu (le mixage ne change pas), sans
	# dépasser 0,9 en crête.
	var rms := sqrt(sq / maxf(b.size(), 1.0))
	var g := minf(0.9 / m, _current_rms(like if like != "" else name) / maxf(rms, 0.0001))
	var fade := int(0.01 * SR)
	var data := PackedByteArray()
	data.resize(b.size() * 2)
	for i in b.size():
		var v := tanh(b[i] * g * 1.2) / tanh(1.2)
		if i > b.size() - fade:
			v *= float(b.size() - i) / fade
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var wav := _wav_bytes(data)
	_bytes[pack][name] = wav
	var f := FileAccess.open(ProjectSettings.globalize_path(OUT + (dir if dir != "" else PACKS[pack].dir) + "/" + name + ".wav"), FileAccess.WRITE)
	f.store_buffer(wav)


## Volume moyen (RMS) du son actuel du jeu (assets/audio), mesuré une fois.
var _rms_cache := {}


func _current_rms(name: String) -> float:
	if not _rms_cache.has(name):
		var raw := FileAccess.get_file_as_bytes("res://assets/audio/%s.wav" % name)
		var sq := 0.0
		var n := maxi((raw.size() - 44) / 2, 1)
		for i in range(0, n * 2, 2):
			var v := raw.decode_s16(44 + i) / 32768.0 if 44 + i + 1 < raw.size() else 0.0
			sq += v * v
		_rms_cache[name] = clampf(sqrt(sq / n), 0.12, 0.45) if raw.size() > 44 else 0.25
	return _rms_cache[name]


func _wav_bytes(pcm: PackedByteArray) -> PackedByteArray:
	var h := PackedByteArray()
	h.resize(44)
	h.encode_u32(0, 0x46464952)  # "RIFF"
	h.encode_u32(4, 36 + pcm.size())
	h.encode_u32(8, 0x45564157)  # "WAVE"
	h.encode_u32(12, 0x20746d66)  # "fmt "
	h.encode_u32(16, 16)
	h.encode_u16(20, 1)
	h.encode_u16(22, 1)
	h.encode_u32(24, SR)
	h.encode_u32(28, SR * 2)
	h.encode_u16(32, 2)
	h.encode_u16(34, 16)
	h.encode_u32(36, 0x61746164)  # "data"
	h.encode_u32(40, pcm.size())
	return h + pcm


## Page d'écoute autonome : chaque son en ligne, son actuel puis les trois packs.
func _write_page() -> void:
	var html := PackedStringArray()
	html.append("<!DOCTYPE html><html lang=\"fr\"><head><meta charset=\"utf-8\"><title>Ashen Horde · échantillons de sons</title><style>")
	html.append("body{background:#14110f;color:#e8dcc4;font-family:Segoe UI,system-ui,sans-serif;margin:0;padding:28px 40px}")
	html.append("h1{color:#e9bd6a;font-weight:600;margin:0 0 6px}p.sub{color:#a99c86;margin:0 0 22px}")
	html.append(".packs{display:flex;gap:14px;margin-bottom:24px;flex-wrap:wrap}.pk{background:#211c18;border:1px solid #3a3129;border-radius:10px;padding:12px 16px;flex:1;min-width:220px}")
	html.append(".pk b{color:#e9bd6a}.pk span{display:block;color:#a99c86;font-size:13px;margin:4px 0 8px}")
	html.append("button{background:#3a2c1e;color:#f0dcb4;border:1px solid #6b5132;border-radius:6px;padding:5px 12px;cursor:pointer;font-size:13px}button:hover{background:#4d3a26}button.on{background:#e9bd6a;color:#1a140e}")
	html.append("table{border-collapse:collapse;width:100%}th{text-align:left;color:#a99c86;font-weight:500;font-size:13px;padding:6px 8px;border-bottom:1px solid #3a3129}")
	html.append("td{padding:7px 8px;border-bottom:1px solid #251f1a;vertical-align:middle}td.n b{display:block}td.n small{color:#8d8170}")
	html.append("td.c button{min-width:62px}</style></head><body>")
	html.append("<h1>Échantillons de bruitages</h1><p class=\"sub\">Clique pour écouter. « Actuel » est le son du jeu aujourd'hui. Note la lettre que tu préfères pour chaque son (ou un pack entier).</p><div class=\"packs\">")
	for p in PACKS:
		html.append("<div class=\"pk\"><b>%s</b><span>%s</span><button onclick=\"playPack('%s')\">▶ Écouter tout le pack</button></div>" % [PACKS[p].name, PACKS[p].desc, p])
	html.append("</div><table><tr><th>Son</th><th>Actuel</th>")
	for p in PACKS:
		html.append("<th>%s</th>" % PACKS[p].name)
	html.append("</tr>")
	for s in SOUNDS:
		html.append("<tr><td class=\"n\"><b>%s</b><small>%s</small></td>" % [s[1], s[2]])
		var cur := FileAccess.get_file_as_bytes("res://assets/audio/%s.wav" % s[0])
		html.append(_cell("cur_" + s[0], cur, "Actuel"))
		for p in PACKS:
			html.append(_cell(p + "_" + s[0], _bytes[p][s[0]], p))
		html.append("</tr>")
	html.append("</table><script>")
	html.append("const SOUNDS=%s;let cur=null;" % JSON.stringify(SOUNDS.map(func(x): return x[0])))
	html.append("function play(id){if(cur){cur.pause();cur.currentTime=0;}document.querySelectorAll('button.on').forEach(b=>b.classList.remove('on'));const a=document.getElementById(id);const b=document.getElementById('b_'+id);if(b)b.classList.add('on');cur=a;a.currentTime=0;a.play();a.onended=()=>{if(b)b.classList.remove('on')};return a;}")
	html.append("async function playPack(p){for(const s of SOUNDS){const a=play(p+'_'+s);await new Promise(r=>{a.onended=()=>{document.getElementById('b_'+p+'_'+s).classList.remove('on');setTimeout(r,250)}});}}")
	html.append("</script></body></html>")
	var f := FileAccess.open(ProjectSettings.globalize_path(OUT + "ecoute.html"), FileAccess.WRITE)
	f.store_string("".join(html))


func _cell(id: String, wav: PackedByteArray, label: String) -> String:
	if wav.is_empty():
		return "<td class=\"c\">—</td>"
	return "<td class=\"c\"><audio id=\"%s\" preload=\"auto\" src=\"data:audio/wav;base64,%s\"></audio><button id=\"b_%s\" onclick=\"play('%s')\">▶ %s</button></td>" % [
		id, Marshalls.raw_to_base64(wav), id, id, label]


## Copie les sons choisis dans assets/audio (pack entier "B" ou liste "hit:A,gem:C").
func _install(spec: String) -> void:
	var picks := {}
	if PACKS.has(spec):
		for s in SOUNDS:
			picks[s[0]] = spec
	else:
		for part in spec.split(","):
			var kv := part.split(":")
			if kv.size() == 2 and PACKS.has(kv[1]) and _bytes[kv[1]].has(kv[0]):
				picks[kv[0]] = kv[1]
	for name in picks:
		var f := FileAccess.open(ProjectSettings.globalize_path("res://assets/audio/%s.wav" % name), FileAccess.WRITE)
		f.store_buffer(_bytes[picks[name]][name])
		print("  installé : %s (pack %s)" % [name, picks[name]])


# ---------- variantes (arbalète et blessure) ----------
## ... --script res://tools/gen_sfx_samples.gd -- --variants                     (écoute)
## ... --script res://tools/gen_sfx_samples.gd -- --variants --install=bolt:3,hurt:5

const VARIANTS := {
	"bolt": [
		["Arbalète classique", "corde, claquement de bois, souffle"],
		["Arbalète lourde", "corde grave et déclic métallique"],
		["Tir sifflant", "« fwip » rapide"],
		["Gâchette + corde", "déclic puis corde qui vibre"],
		["Impact sec", "« tchok » boisé et court"],
		["Carreau qui siffle", "corde puis sifflement en vol"],
	],
	"hurt": [
		["Coup de poing", "choc mat dans la chair"],
		["Grognement", "voix grave « hhn »"],
		["Coupure", "entaille vive et aiguë"],
		["Battement", "double coup sourd, grondement"],
		["Armure frappée", "choc de métal sur la cuirasse"],
		["Souffle coupé", "voix étouffée + choc"],
	],
}


func _variants() -> void:
	var dir := "variantes"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + dir))
	_bytes["V"] = {}
	for s in VARIANTS:
		for k in VARIANTS[s].size():
			rng.seed = hash("V" + s + str(k))
			var b: PackedFloat32Array = call("_v_%s_%d" % [s, k + 1])
			_save(b, "V", "%s_%d" % [s, k + 1], dir, s)
	_write_variants_page()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--install="):
			for part in arg.substr(10).split(","):
				var kv := part.split(":")
				var key := "%s_%s" % [kv[0], kv[1]] if kv.size() == 2 else ""
				if _bytes["V"].has(key):
					var f := FileAccess.open(ProjectSettings.globalize_path("res://assets/audio/%s.wav" % kv[0]), FileAccess.WRITE)
					f.store_buffer(_bytes["V"][key])
					print("  installé : %s (variante %s)" % [kv[0], kv[1]])
	print("VARIANTES -> %s" % ProjectSettings.globalize_path(OUT + "variantes.html"))


## Voix : harmoniques pondérées par des formants (voyelle sombre « eu/a »).
func vox(b: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, vol := 0.5,
		formants := [[650.0, 1.0, 220.0], [1100.0, 0.55, 300.0], [2500.0, 0.2, 450.0]], breath := 0.3) -> void:
	var n0 := int(start * SR)
	var ph := 0.0
	var y := 0.0
	for i in int(dur * SR):
		var idx := n0 + i
		if idx >= b.size():
			break
		var t := float(i) / SR
		var f := f0 * pow(f1 / f0, t / dur) * (1.0 + 0.02 * sin(TAU * 23.0 * t) + 0.01 * noise())
		ph += f / SR
		var s := 0.0
		var h := 1
		while h * f < 4500.0:
			var hf := h * f
			var a := 0.0
			for fm in formants:
				a += fm[1] * exp(-pow((hf - fm[0]) / fm[2], 2.0))
			s += sin(TAU * h * ph) * a
			h += 1
		y += lp(1800.0) * (noise() - y)
		s += y * breath * 3.0
		var env := minf(t / 0.012, 1.0) * minf((dur - t) / (dur * 0.35), 1.0)
		b[idx] += s * env * vol


func _v_bolt_1() -> PackedFloat32Array:
	var b := buf(0.32)
	pluck(b, 0.0, 175.0, 0.28, 0.8, 0.982)
	tone(b, 0.0, 0.05, 420.0, 180.0, "tri", 0.6, 40.0, 0.001)
	nburst(b, 0.0, 0.01, 6000.0, 4000.0, 0.6, 0.0, true)
	nburst(b, 0.02, 0.16, 2500.0, 700.0, 0.35, 0.0, false, true)
	return b


func _v_bolt_2() -> PackedFloat32Array:
	var b := buf(0.42)
	bell(b, 0.0, 3100.0, 0.35, 0.03, true)
	nburst(b, 0.0, 0.012, 7000.0, 5000.0, 0.7, 0.0, true)
	pluck(b, 0.008, 72.0, 0.4, 1.0, 0.988)
	thump(b, 0.008, 140.0, 55.0, 0.12, 0.8)
	return b


func _v_bolt_3() -> PackedFloat32Array:
	var b := buf(0.2)
	tone(b, 0.0, 0.12, 1100.0, 220.0, "saw", 0.35, 18.0, 0.001)
	nburst(b, 0.0, 0.18, 6000.0, 900.0, 0.8, 0.0, true, true)
	nburst(b, 0.0, 0.006, 8000.0, 6000.0, 0.5, 0.0, true)
	return b


func _v_bolt_4() -> PackedFloat32Array:
	var b := buf(0.38)
	nburst(b, 0.0, 0.008, 9000.0, 6000.0, 0.9, 0.0, true)
	bell(b, 0.0, 1900.0, 0.25, 0.02, true)
	tone(b, 0.03, 0.34, 150.0, 140.0, "tri", 0.9, 9.0, 0.001, 0.06, 38.0)
	pluck(b, 0.03, 300.0, 0.2, 0.4, 0.975)
	return b


func _v_bolt_5() -> PackedFloat32Array:
	var b := buf(0.16)
	thump(b, 0.0, 420.0, 130.0, 0.06, 1.0)
	nburst(b, 0.0, 0.05, 2200.0, 500.0, 0.7, 30.0)
	pluck(b, 0.0, 130.0, 0.15, 0.6, 0.955)
	nburst(b, 0.0, 0.005, 8000.0, 6000.0, 0.6, 0.0, true)
	return b


func _v_bolt_6() -> PackedFloat32Array:
	var b := buf(0.5)
	pluck(b, 0.0, 160.0, 0.2, 0.8, 0.975)
	nburst(b, 0.0, 0.01, 6000.0, 4000.0, 0.5, 0.0, true)
	tone(b, 0.03, 0.42, 2600.0, 1500.0, "sin", 0.22, 4.0, 0.06, 0.01, 11.0)
	nburst(b, 0.03, 0.4, 4000.0, 1800.0, 0.25, 0.0, true, true)
	return b


func _v_hurt_1() -> PackedFloat32Array:
	var b := buf(0.3)
	thump(b, 0.0, 170.0, 50.0, 0.18, 1.0)
	nburst(b, 0.0, 0.09, 1600.0, 300.0, 0.9, 25.0)
	nburst(b, 0.0, 0.01, 4000.0, 2500.0, 0.4)
	for i in b.size():
		b[i] = tanh(b[i] * 1.8)
	return b


func _v_hurt_2() -> PackedFloat32Array:
	var b := buf(0.36)
	thump(b, 0.0, 130.0, 50.0, 0.12, 0.6)
	vox(b, 0.01, 0.32, 128.0, 92.0, 0.5)
	return b


func _v_hurt_3() -> PackedFloat32Array:
	var b := buf(0.3)
	nburst(b, 0.0, 0.1, 9000.0, 2500.0, 0.9, 20.0, true)
	tone(b, 0.0, 0.18, 2400.0, 1300.0, "saw", 0.18, 18.0, 0.001)
	thump(b, 0.0, 200.0, 70.0, 0.1, 0.7)
	nburst(b, 0.05, 0.2, 1200.0, 300.0, 0.3, 10.0)
	return b


func _v_hurt_4() -> PackedFloat32Array:
	var b := buf(0.55)
	thump(b, 0.0, 110.0, 38.0, 0.2, 1.0)
	thump(b, 0.14, 95.0, 35.0, 0.22, 0.75)
	nburst(b, 0.0, 0.5, 300.0, 80.0, 0.8, 5.0)
	tone(b, 0.0, 0.5, 55.0, 40.0, "saw", 0.25, 6.0, 0.01)
	for i in b.size():
		b[i] = tanh(b[i] * 1.6)
	return b


func _v_hurt_5() -> PackedFloat32Array:
	var b := buf(0.5)
	bell(b, 0.0, 410.0, 0.6, 0.12, true)
	bell(b, 0.0, 1270.0, 0.3, 0.06, true)
	thump(b, 0.0, 160.0, 55.0, 0.15, 0.9)
	nburst(b, 0.0, 0.05, 5000.0, 1500.0, 0.6, 30.0)
	return b


func _v_hurt_6() -> PackedFloat32Array:
	var b := buf(0.34)
	thump(b, 0.0, 150.0, 45.0, 0.14, 0.9)
	nburst(b, 0.0, 0.06, 1400.0, 400.0, 0.6, 30.0)
	vox(b, 0.02, 0.24, 160.0, 105.0, 0.4, [[500.0, 1.0, 200.0], [900.0, 0.5, 250.0], [2400.0, 0.15, 400.0]], 0.9)
	return b


func _write_variants_page() -> void:
	var html := PackedStringArray()
	html.append("<!DOCTYPE html><html lang=\"fr\"><head><meta charset=\"utf-8\"><title>Ashen Horde · variantes</title><style>")
	html.append("body{background:#14110f;color:#e8dcc4;font-family:Segoe UI,system-ui,sans-serif;margin:0;padding:28px 40px}h1{color:#e9bd6a;font-weight:600;margin:0 0 6px}h2{color:#e9bd6a;font-weight:500;margin:26px 0 10px}p.sub{color:#a99c86;margin:0 0 10px}")
	html.append("button{background:#3a2c1e;color:#f0dcb4;border:1px solid #6b5132;border-radius:6px;padding:6px 12px;cursor:pointer;font-size:13px;min-width:46px}button:hover{background:#4d3a26}button.on{background:#e9bd6a;color:#1a140e}")
	html.append(".grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(230px,1fr));gap:12px}.v{background:#211c18;border:1px solid #3a3129;border-radius:10px;padding:12px 14px}.v b{color:#e9bd6a}.v span{display:block;color:#a99c86;font-size:13px;margin:4px 0 10px}")
	html.append("</style></head><body><h1>Nouvelles variantes</h1><p class=\"sub\">Clique pour écouter, puis donne-moi le numéro choisi pour chaque son (ex. « arbalète 3, blessure 5 »).</p>")
	var titles := {"bolt": "Arbalète (tir de carreau)", "hurt": "Blessure (le joueur est touché)"}
	for s in VARIANTS:
		html.append("<h2>%s</h2><div class=\"grid\">" % titles[s])
		var cur := FileAccess.get_file_as_bytes("res://assets/audio/%s.wav" % s)
		html.append(_vcard("cur_" + s, cur, "Actuel", "le son du jeu aujourd'hui"))
		for k in VARIANTS[s].size():
			var v: Array = VARIANTS[s][k]
			html.append(_vcard("%s_%d" % [s, k + 1], _bytes["V"]["%s_%d" % [s, k + 1]], "%d · %s" % [k + 1, v[0]], v[1]))
		html.append("</div>")
	html.append("<script>let cur=null;function play(id){if(cur){cur.pause();cur.currentTime=0;}document.querySelectorAll('button.on').forEach(b=>b.classList.remove('on'));const a=document.getElementById(id);const b=document.getElementById('b_'+id);b.classList.add('on');cur=a;a.currentTime=0;a.play();a.onended=()=>b.classList.remove('on');}</script></body></html>")
	var f := FileAccess.open(ProjectSettings.globalize_path(OUT + "variantes.html"), FileAccess.WRITE)
	f.store_string("".join(html))


func _vcard(id: String, wav: PackedByteArray, title: String, desc: String) -> String:
	return "<div class=\"v\"><b>%s</b><span>%s</span><audio id=\"%s\" preload=\"auto\" src=\"data:audio/wav;base64,%s\"></audio><button id=\"b_%s\" onclick=\"play('%s')\">▶</button></div>" % [
		title, desc, id, Marshalls.raw_to_base64(wav), id, id]
