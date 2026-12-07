extends SceneTree
## Génère les effets sonores et les musiques du jeu par synthèse (aucun fichier externe).
## Résultat : res://assets/audio/*.wav (mono, 16 bits, 22 050 Hz).
##
##   godot --headless --path . --script res://tools/gen_audio.gd
##   godot --headless --path . --import      (pour que le jeu les charge)
##
## Changer `rng.seed` ou les partitions plus bas change les sons et musiques.

const SR := 22050
const OUT := "res://assets/audio/"

var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.seed = 1337
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var t0 := Time.get_ticks_msec()
	_sfx()
	_music_menu()
	_music_battle()
	_music_boss()
	print("AUDIO généré en %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit()


# ---------- outils ----------

func buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * SR))
	return b


func noise() -> float:
	return rng.randf() * 2.0 - 1.0


## Coefficient d'un filtre passe-bas à un pôle pour la fréquence `fc`.
func lp(fc: float) -> float:
	return 1.0 - exp(-TAU * clampf(fc, 10.0, SR * 0.45) / SR)


static func midi(n: float) -> float:
	return 440.0 * pow(2.0, (n - 69.0) / 12.0)


## Normalise, adoucit les crêtes, fondu de fin (effets) puis écrit le WAV.
func save(b: PackedFloat32Array, name: String, peak := 0.9, fade_end := true) -> void:
	var m := 0.0001
	for v in b:
		m = maxf(m, absf(v))
	var g := peak / m
	var fade := int(0.006 * SR)
	var data := PackedByteArray()
	data.resize(b.size() * 2)
	for i in b.size():
		var v := tanh(b[i] * g * 1.2) / tanh(1.2)
		if fade_end and i > b.size() - fade:
			v *= float(b.size() - i) / fade
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = SR
	s.stereo = false
	s.data = data
	s.save_to_wav(ProjectSettings.globalize_path(OUT + name + ".wav"))
	print("  ", name, ".wav  ", "%.2f s" % (b.size() / float(SR)))


# ---------- effets sonores ----------

func _sfx() -> void:
	# Coup porté : bruit sourd et bref.
	var b := buf(0.09)
	var y := 0.0
	var ph := 0.0
	for i in b.size():
		var t := float(i) / SR
		y += lp(2400.0 * exp(-t * 30.0) + 300.0) * (noise() - y)
		ph += TAU * (200.0 * exp(-t * 25.0) + 70.0) / SR
		b[i] = (y * 0.8 + sin(ph) * 0.7) * exp(-t * 40.0)
	save(b, "hit")

	# Fendre l'air (épée), lancer (couteau, hache), dash.
	_whoosh("swing", 0.24, 500.0, 3200.0, 1.0)
	_whoosh("throw", 0.18, 400.0, 2200.0, 0.8)
	_whoosh("dash", 0.22, 250.0, 1800.0, 1.2)

	# Braise / âme magique : glissando descendant scintillant.
	b = buf(0.28)
	ph = 0.0
	var ph2 := 0.0
	for i in b.size():
		var t := float(i) / SR
		var f := 380.0 + 700.0 * exp(-t * 14.0)
		ph += TAU * f / SR
		ph2 += TAU * f * 2.01 / SR
		b[i] = (sin(ph) + 0.35 * sin(ph2) + 0.15 * noise()) * exp(-t * 12.0) * minf(t * 400.0, 1.0)
	save(b, "magic")

	# Carreau d'arbalète : corde pincée (Karplus-Strong) et claquement.
	b = buf(0.2)
	var period := int(SR / 150.0)
	var ring := PackedFloat32Array()
	ring.resize(period)
	for k in period:
		ring[k] = noise()
	for i in b.size():
		var k := i % period
		var nxt := ring[(k + 1) % period]
		var v := ring[k]
		ring[k] = (v + nxt) * 0.5 * 0.985
		var t := float(i) / SR
		b[i] = v * 0.8 + (noise() * exp(-t * 300.0)) * 0.6
	save(b, "bolt")

	# Mort d'un squelette : os qui s'entrechoquent et choc sourd.
	b = buf(0.32)
	for c in 6:
		var start := int(rng.randf_range(0.0, 0.2) * SR)
		var f := rng.randf_range(900.0, 2200.0)
		ph = 0.0
		for i in range(start, mini(start + int(0.04 * SR), b.size())):
			var t := float(i - start) / SR
			ph += TAU * f / SR
			b[i] += (sin(ph) * 0.6 + noise() * 0.5) * exp(-t * 90.0) * 0.7
	ph = 0.0
	for i in b.size():
		var t := float(i) / SR
		ph += TAU * (110.0 * exp(-t * 10.0) + 45.0) / SR
		b[i] += sin(ph) * exp(-t * 16.0) * 0.8
	save(b, "death")

	# Âme ramassée : petite cloche aiguë.
	b = buf(0.22)
	_bell(b, 0.0, 1500.0, 1.0, 0.12)
	save(b, "gem")

	# Montée de niveau : arpège en ré mineur.
	b = buf(1.1)
	var notes := [74, 77, 81, 86]
	for k in notes.size():
		_bell(b, k * 0.09, midi(notes[k]), 0.8, 0.5)
	_bell(b, 0.36, midi(62), 0.5, 0.9)
	save(b, "level_up")

	# Clic d'interface.
	b = buf(0.06)
	ph = 0.0
	for i in b.size():
		var t := float(i) / SR
		ph += TAU * 1200.0 / SR
		b[i] = (sin(ph) * 0.6 + noise() * 0.3) * exp(-t * 90.0)
	save(b, "click")

	# Blessure : grondement saturé.
	b = buf(0.32)
	ph = 0.0
	y = 0.0
	for i in b.size():
		var t := float(i) / SR
		ph += (90.0 * exp(-t * 4.0) + 50.0) / SR
		ph -= floorf(ph)
		var saw := 2.0 * ph - 1.0
		y += lp(900.0) * (saw * 2.0 + noise() * 0.6 - y)
		b[i] = tanh(y * 2.5) * exp(-t * 9.0)
	save(b, "hurt")

	# Explosion : souffle de bruit qui s'assourdit et sous-grave.
	b = buf(1.0)
	y = 0.0
	var y2 := 0.0
	ph = 0.0
	for i in b.size():
		var t := float(i) / SR
		var a := lp(3500.0 * exp(-t * 5.0) + 150.0)
		y += a * (noise() - y)
		y2 += a * (y - y2)
		ph += TAU * (40.0 + 50.0 * exp(-t * 8.0)) / SR
		b[i] = (y2 * 1.6 + sin(ph) * 0.9) * exp(-t * 4.5) * minf(t * 300.0, 1.0)
	save(b, "explosion")

	# Compétence : montée magique.
	b = buf(0.55)
	ph = 0.0
	y = 0.0
	for i in b.size():
		var t := float(i) / SR
		var f := 260.0 + 900.0 * t / 0.55
		ph += TAU * f / SR
		y += lp(600.0 + 4000.0 * t) * (noise() - y)
		var env := sin(PI * minf(t / 0.55, 1.0))
		b[i] = (sin(ph) * 0.5 + sin(ph * 1.5) * 0.25 + y * 0.6) * env
	save(b, "skill")

	# Équipement : cloche grave.
	b = buf(0.9)
	_bell(b, 0.0, 330.0, 1.0, 0.8)
	_bell(b, 0.0, 495.0, 0.4, 0.6)
	save(b, "equip")

	# Objet ramassé : deux notes montantes.
	b = buf(0.4)
	_bell(b, 0.0, midi(79), 0.7, 0.25)
	_bell(b, 0.08, midi(86), 0.7, 0.3)
	save(b, "pickup")

	# Relance : cartes battues.
	b = buf(0.4)
	for c in 5:
		var start := int((0.02 + c * 0.065) * SR)
		y = 0.0
		for i in range(start, mini(start + int(0.05 * SR), b.size())):
			var t := float(i - start) / SR
			var x := noise()
			y += lp(2500.0) * (x - y)
			b[i] += (x - y) * exp(-t * 70.0)
	save(b, "reroll")

	# Rugissement du gardien.
	b = buf(1.5)
	ph = 0.0
	y = 0.0
	y2 = 0.0
	for i in b.size():
		var t := float(i) / SR
		var f := 62.0 + 10.0 * sin(t * TAU * 6.0) - 15.0 * t
		ph += f / SR
		ph -= floorf(ph)
		var x := (2.0 * ph - 1.0) * (0.7 + 0.3 * absf(noise()))
		y += lp(700.0) * (x - y)
		y2 += lp(500.0) * (y - y2)
		var env := minf(t * 6.0, 1.0) * exp(-maxf(t - 0.6, 0.0) * 3.0)
		b[i] = tanh(y2 * 3.0) * env
	save(b, "roar")

	# Portail : chatoiement montant.
	b = buf(1.3)
	for k in 5:
		var f := midi(62 + [0, 7, 12, 15, 19][k])
		ph = rng.randf() * TAU
		for i in b.size():
			var t := float(i) / SR
			ph += TAU * f * (1.0 + t * 0.3) / SR
			b[i] += sin(ph) * (0.5 + 0.5 * sin(t * TAU * (5.0 + k))) * sin(PI * t / 1.3) * 0.3
	save(b, "portal")

	# Renaissance : accord majeur qui s'élève.
	b = buf(1.4)
	for n in [62, 66, 69, 74]:
		_choir(b, 0.0, 1.2, midi(n), 0.4, 0.25)
	save(b, "revive")

	# Chute d'un gardien : explosion grave et accord sombre.
	b = buf(2.0)
	y = 0.0
	ph = 0.0
	for i in b.size():
		var t := float(i) / SR
		y += lp(1800.0 * exp(-t * 3.0) + 100.0) * (noise() - y)
		ph += TAU * (32.0 + 40.0 * exp(-t * 4.0)) / SR
		b[i] = (y * 1.4 + sin(ph)) * exp(-t * 2.2)
	for n in [38, 45, 50, 53]:
		_choir(b, 0.1, 1.6, midi(n), 0.3, 0.3)
	save(b, "boss_down")


## Souffle filtré qui balaie les aigus (épée, lancer, dash).
func _whoosh(name: String, dur: float, f_lo: float, f_hi: float, vol: float) -> void:
	var b := buf(dur)
	var y := 0.0
	var y2 := 0.0
	for i in b.size():
		var t := float(i) / SR
		var u := t / dur
		var shape := sin(PI * u)
		var a := lp(f_lo + (f_hi - f_lo) * shape)
		var x := noise()
		y += a * (x - y)
		y2 += a * 0.5 * (y - y2)
		b[i] = (y - y2) * shape * shape * vol
	save(b, name)


# ---------- instruments (ajoutés au tampon, en bouclant sur sa longueur) ----------

## Cloche : partiels inharmoniques qui s'éteignent.
func _bell(b: PackedFloat32Array, start: float, f: float, vol: float, decay: float) -> void:
	var parts := [[1.0, 1.0], [2.0, 0.45], [2.76, 0.3], [5.4, 0.12]]
	var n0 := int(start * SR)
	var length := int(minf(decay * 5.0, 6.0) * SR)
	var size := b.size()
	for p in parts:
		var w: float = TAU * f * p[0] / SR
		var amp: float = p[1] * vol
		var k: float = 1.0 / (decay / (1.0 + p[0] * 0.3))
		for i in length:
			var t := float(i) / SR
			b[(n0 + i) % size] += sin(w * i) * amp * exp(-t * k) * minf(t * 800.0, 1.0)


## Chœur : sinus doux avec vibrato, attaque lente.
func _choir(b: PackedFloat32Array, start: float, dur: float, f: float, vol: float, attack := 0.5) -> void:
	var n0 := int(start * SR)
	var release := 0.8
	var length := int((dur + release) * SR)
	var size := b.size()
	var ph := 0.0
	for i in length:
		var t := float(i) / SR
		var env := minf(t / attack, 1.0)
		if t > dur:
			env *= maxf(1.0 - (t - dur) / release, 0.0)
		ph += TAU * f * (1.0 + 0.004 * sin(t * TAU * 5.0)) / SR
		b[(n0 + i) % size] += (sin(ph) + 0.4 * sin(ph * 2.0) + 0.18 * sin(ph * 3.0)) * env * vol


## Nappe : trois dents de scie désaccordées, filtrées.
func _pad(b: PackedFloat32Array, start: float, dur: float, notes: Array, vol: float, cutoff := 900.0) -> void:
	var n0 := int(start * SR)
	var attack := 0.6
	var release := 1.0
	var length := int((dur + release) * SR)
	var size := b.size()
	var a := lp(cutoff)
	for n in notes:
		var f := midi(n)
		for d in [0.996, 1.0, 1.004]:
			var ph := rng.randf()
			var y := 0.0
			var y2 := 0.0
			var inc: float = f * d / SR
			for i in length:
				var t := float(i) / SR
				var env := minf(t / attack, 1.0)
				if t > dur:
					env *= maxf(1.0 - (t - dur) / release, 0.0)
				ph += inc
				ph -= floorf(ph)
				y += a * (2.0 * ph - 1.0 - y)
				y2 += a * (y - y2)
				b[(n0 + i) % size] += y2 * env * vol


## Basse : dent de scie dont le filtre se referme (attaque marquée).
func _bass(b: PackedFloat32Array, start: float, dur: float, n: float, vol: float) -> void:
	var n0 := int(start * SR)
	var length := int((dur + 0.03) * SR)
	var size := b.size()
	var f := midi(n)
	var ph := 0.0
	var y := 0.0
	var y2 := 0.0
	for i in length:
		var t := float(i) / SR
		ph += f / SR
		ph -= floorf(ph)
		var a := lp(180.0 + 1400.0 * exp(-t * 10.0))
		y += a * (2.0 * ph - 1.0 - y)
		y2 += a * (y - y2)
		var env := minf(t * 300.0, 1.0) * (0.6 + 0.4 * exp(-t * 6.0))
		if t > dur:
			env *= maxf(1.0 - (t - dur) / 0.03, 0.0)
		b[(n0 + i) % size] += (y2 + 0.3 * sin(TAU * f * 0.5 * t)) * env * vol


func _kick(b: PackedFloat32Array, start: float, vol: float) -> void:
	var n0 := int(start * SR)
	var size := b.size()
	var ph := 0.0
	for i in int(0.35 * SR):
		var t := float(i) / SR
		ph += TAU * (45.0 + 95.0 * exp(-t * 28.0)) / SR
		b[(n0 + i) % size] += (sin(ph) * exp(-t * 8.0) + noise() * exp(-t * 400.0) * 0.4) * vol


func _snare(b: PackedFloat32Array, start: float, vol: float) -> void:
	var n0 := int(start * SR)
	var size := b.size()
	var y := 0.0
	var ph := 0.0
	for i in int(0.25 * SR):
		var t := float(i) / SR
		var x := noise()
		y += lp(1500.0) * (x - y)
		ph += TAU * 185.0 / SR
		b[(n0 + i) % size] += ((x - y * 0.6) * exp(-t * 16.0) + sin(ph) * exp(-t * 30.0) * 0.6) * vol


func _hat(b: PackedFloat32Array, start: float, vol: float, length := 0.05) -> void:
	var n0 := int(start * SR)
	var size := b.size()
	var y := 0.0
	for i in int(length * SR):
		var t := float(i) / SR
		var x := noise()
		y += lp(6000.0) * (x - y)
		b[(n0 + i) % size] += (x - y) * exp(-t * (3.5 / length)) * vol


func _tom(b: PackedFloat32Array, start: float, f0: float, vol: float) -> void:
	var n0 := int(start * SR)
	var size := b.size()
	var ph := 0.0
	for i in int(0.5 * SR):
		var t := float(i) / SR
		ph += TAU * f0 * (1.0 + 0.6 * exp(-t * 18.0)) / SR
		b[(n0 + i) % size] += (sin(ph) * exp(-t * 6.0) + noise() * exp(-t * 60.0) * 0.2) * vol


## Écho (réverbération simple) qui boucle sur la fin du morceau.
func _echo(b: PackedFloat32Array, delay: float, feedback: float) -> void:
	var d := int(delay * SR)
	var size := b.size()
	# Un tour complet plus le début, pour que l'écho de la fin retombe sur le début.
	for i in size + d:
		var k := i % size
		b[k] += b[(k - d + size) % size] * feedback * 0.5


# ---------- musiques (boucles) ----------

## Menu : nappe sombre et lente, bourdon, cloches éparses, battement de cœur.
func _music_menu() -> void:
	var beat := 60.0 / 64.0
	var bar := beat * 4.0
	var b := buf(bar * 12.0)
	var chords := [[50, 53, 57], [50, 53, 58], [50, 55, 58], [49, 52, 57]]
	for c in 4:
		_pad(b, c * 3 * bar, 3 * bar, chords[c], 0.05, 700.0)
		_choir(b, c * 3 * bar, 3 * bar, midi(38), 0.12, 1.5)
		_choir(b, c * 3 * bar, 3 * bar, midi([45, 46, 43, 45][c]), 0.06, 1.5)
	var melody := [[0, 74], [2, 72], [3, 69], [6, 70], [8, 69], [11, 65], [12, 74], [14, 77],
		[15, 76], [18, 74], [20, 73], [23, 69], [24, 74], [26, 72], [27, 69], [30, 70],
		[32, 67], [35, 69], [36, 65], [38, 64], [40, 62], [44, 61], [46, 64]]
	for m in melody:
		_bell(b, m[0] * beat, midi(m[1]), 0.22, 1.6)
	for k in 12:
		_tom(b, k * bar, 55.0, 0.25)
		_tom(b, k * bar + beat * 0.45, 52.0, 0.16)
	_echo(b, 0.37, 0.35)
	_echo(b, 0.53, 0.25)
	save(b, "music_menu", 0.75, false)


## Combat : batterie, basse en croches, nappe, motif de cloches.
func _music_battle() -> void:
	var beat := 60.0 / 118.0
	var bar := beat * 4.0
	var b := buf(bar * 16.0)
	var roots := [38, 38, 34, 36, 38, 38, 31, 33]
	var chords := [[50, 53, 57], [50, 53, 57], [50, 53, 58], [48, 52, 55],
		[50, 53, 57], [50, 53, 57], [50, 55, 58], [49, 52, 57]]
	var pattern := [0, 0, 12, 0, 7, 0, 12, 7]
	for k in 16:
		var t0 := k * bar
		var r: int = roots[k % 8]
		for e in 8:
			_bass(b, t0 + e * beat * 0.5, beat * 0.42, r + pattern[e], 0.32)
		_pad(b, t0, bar, chords[k % 8], 0.022, 1100.0)
		# Batterie.
		_kick(b, t0, 0.9)
		_kick(b, t0 + 2.0 * beat, 0.9)
		if k % 2 == 1:
			_kick(b, t0 + 3.5 * beat, 0.7)
		_snare(b, t0 + beat, 0.45)
		_snare(b, t0 + 3.0 * beat, 0.45)
		var steps := 16 if k >= 8 else 8
		for s in steps:
			var accent := 0.18 if s % 2 == 1 else 0.1
			_hat(b, t0 + s * bar / steps, accent)
	var motif := [[0.0, 74, 1.0], [1.0, 72, 0.5], [1.5, 69, 0.5], [2.0, 70, 1.0], [3.0, 69, 1.0],
		[4.0, 65, 1.0], [5.0, 67, 0.5], [5.5, 69, 0.5], [6.0, 62, 2.0]]
	for half in [8, 12]:
		for m in motif:
			var shift := 0 if half == 8 else 3
			_bell(b, half * bar + m[0] * beat * 2.0, midi(m[1] + (shift if m[1] < 70 else 0)), 0.3, 0.9)
	_echo(b, beat * 0.75, 0.22)
	save(b, "music_battle", 0.8, false)


## Gardien : tambours martelés, basse chromatique, chœur menaçant.
func _music_boss() -> void:
	var beat := 60.0 / 138.0
	var bar := beat * 4.0
	var b := buf(bar * 16.0)
	var roots := [38, 38, 39, 38, 34, 34, 33, 33]
	var choirs := [[50, 53, 57], [50, 53, 57], [51, 55, 58], [50, 53, 57],
		[46, 50, 53], [46, 50, 53], [45, 49, 52], [45, 48, 51]]
	for k in 16:
		var t0 := k * bar
		var r: int = roots[k % 8]
		for s in 16:
			var n := r + (12 if s % 4 == 2 else 0) + (1 if s % 8 == 7 else 0)
			_bass(b, t0 + s * beat * 0.25, beat * 0.2, n, 0.26)
		for v in choirs[k % 8]:
			_choir(b, t0, bar * 0.95, midi(v), 0.05, 0.2)
		for q in 4:
			_kick(b, t0 + q * beat, 0.85)
		_snare(b, t0 + beat, 0.5)
		_snare(b, t0 + 3.0 * beat, 0.5)
		for s in [0, 3, 6, 10, 12, 14]:
			_tom(b, t0 + s * beat * 0.25, 95.0 if s < 8 else 75.0, 0.35)
		for s in 8:
			_hat(b, t0 + s * beat * 0.5 + beat * 0.25, 0.13)
	for k in [0, 4, 8, 12]:
		_bell(b, k * bar, midi(74), 0.3, 1.2)
		_bell(b, k * bar + beat * 2.0, midi(80), 0.3, 1.2)
	_echo(b, beat * 0.5, 0.2)
	save(b, "music_boss", 0.8, false)
