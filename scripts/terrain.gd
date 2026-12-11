extends RefCounted
## Relief du sol : une seule fonction de hauteur, partagée par le maillage du sol,
## ses collisions, le décor (ruins.gd) et le jeu (apparitions, dangers, projectiles).
##
## Chaque carte règle son relief (maps.gd, "terrain") :
## - amp : hauteur des collines (m) ; freq : leur taille (plus petit = plus larges) ;
## - ridge : 0 = collines rondes, 1 = crêtes acérées ;
## - dunes : 0 à 1, longues ondulations parallèles (dunes de sable ou de neige).
## Le point de départ reste plat (FLAT_RADIUS) et des montagnes ferment l'horizon.

const FLAT_RADIUS := 10.0
const FLAT_BLEND := 18.0
## Demi-côté de la grille de cache (m). Couvre l'arène et les montagnes proches.
const HALF := 140
## Pas de la grille de cache (m). 1 m suffit pour les collines douces du jeu.
const CACHE_STEP := 1.0

static var amp := 2.0
static var freq := 0.025
static var ridge := 0.0
static var dunes := 0.0
static var _noise: FastNoiseLite
static var _seed := 1
## Cache des hauteurs : grille [HALF*2+1]^2 remplie paresseusement après configure().
static var _cache: PackedFloat32Array = PackedFloat32Array()
static var _cache_ready := false
## Change à chaque remplissage : qui a copié le cache sait qu'il doit le relire.
static var cache_version := 0


static func configure(p: Dictionary, seed_value := 1) -> void:
	amp = p.get("amp", 2.0)
	freq = p.get("freq", 0.025)
	ridge = p.get("ridge", 0.0)
	dunes = p.get("dunes", 0.0)
	_seed = seed_value
	_noise = null
	_cache_ready = false


static func _get_noise() -> FastNoiseLite:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.seed = _seed
		_noise.frequency = freq
		_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		_noise.fractal_octaves = 3
		_noise.fractal_gain = 0.4
	return _noise


## Hauteur du sol (m) exacte, au point (x, z).
static func height(x: float, z: float) -> float:
	var n := _get_noise().get_noise_2d(x, z)
	if ridge > 0.0:
		# Crêtes : le bruit replié forme des arêtes vives.
		n = lerpf(n, (0.55 - absf(n)) * 1.8, ridge)
	if dunes > 0.0:
		var wave := sin(x * 0.09 + z * 0.035 + n * 2.5) * 0.6
		n = lerpf(n, wave + n * 0.4, dunes)
	var r := sqrt(x * x + z * z)
	# Le bruit dépasse rarement ±0,6 : x1,7 pour que `amp` soit la hauteur réelle des collines.
	var h := n * 1.7 * amp * smoothstep(FLAT_RADIUS, FLAT_RADIUS + FLAT_BLEND, r)
	# Montagnes autour de l'arène (on les devine dans le brouillard).
	var edge := maxf(absf(x), absf(z))
	var m := smoothstep(78.0, 130.0, edge)
	return h + m * m * 34.0


## Remplit le cache une fois par carte (~80 000 appels de bruit). Section dédiée
## dans le profileur car ce pic unique vaut la peine d'être mesuré.
static func _fill_cache() -> void:
	var pt := Prof.t()
	var n := HALF * 2 + 1
	_cache.resize(n * n)
	for iz in range(n):
		for ix in range(n):
			var x: float = -HALF + ix
			var z: float = -HALF + iz
			_cache[ix + iz * n] = height(x, z)
	_cache_ready = true
	cache_version += 1
	Prof.add(&"terrain_cache", pt)


## Données du cache pour lecture directe (interpolation inline sans appel de fonction).
static func get_cache_data() -> PackedFloat32Array:
	if not _cache_ready:
		_fill_cache()
	return _cache


## Hauteur interpolée depuis le cache (bilinéaire). Hors de la grille : retombe
## sur `height` exact, le temps de quelques appels seulement.
static func height_fast(x: float, z: float) -> float:
	if not _cache_ready:
		_fill_cache()
	if x < -HALF or x > HALF or z < -HALF or z > HALF:
		return height(x, z)
	var fx: float = x + HALF
	var fz: float = z + HALF
	var n := HALF * 2 + 1
	var ix := floori(fx)
	var iz := floori(fz)
	ix = clampi(ix, 0, n - 2)
	iz = clampi(iz, 0, n - 2)
	var tx: float = fx - ix
	var tz: float = fz - iz
	var index := ix + iz * n
	var h00: float = _cache[index]
	var h10: float = _cache[index + 1]
	var h01: float = _cache[index + n]
	var h11: float = _cache[index + n + 1]
	return h00 + (h10 - h00) * tx + (h01 - h00) * tz + (h00 - h10 - h01 + h11) * tx * tz


## Position posée sur le sol (y = hauteur interpolée + `lift`).
static func on_ground(p: Vector3, lift := 0.0) -> Vector3:
	return Vector3(p.x, height_fast(p.x, p.z) + lift, p.z)


## Normale du sol (pour coucher un cercle au sol sur une pente).
static func normal(x: float, z: float) -> Vector3:
	var e := 0.5
	var hx := height(x + e, z) - height(x - e, z)
	var hz := height(x, z + e) - height(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized()


## Hauteur la plus basse sous une pièce de rayon `r` : elle s'enfonce un peu dans la
## pente au lieu de flotter.
static func lowest(x: float, z: float, r: float) -> float:
	var h := height(x, z)
	if r <= 0.0:
		return h
	for a in 6:
		var t := TAU * a / 6.0
		h = minf(h, height(x + cos(t) * r, z + sin(t) * r))
	return h
