extends RefCounted
## Éléments et résistances des attaques (gel, feu, poison, chaos).
## `res_mult` donne le multiplicateur de dégâts pour une résistance donnée :
## résistance positive = réduction (le chaos ne compte que la moitié), négative = bonus.

const IDS: Array[String] = ["ice", "fire", "poison", "chaos"]
const NAMES := {"ice": "Gel", "fire": "Feu", "poison": "Poison", "chaos": "Chaos"}
const COLORS := {"ice": Color(0.5, 0.75, 1.0), "fire": Color(1.0, 0.55, 0.15),
	"poison": Color(0.5, 1.0, 0.35), "chaos": Color(0.7, 0.45, 1.0)}
const CODES := {"": 0, "ice": 1, "fire": 2, "poison": 3, "chaos": 4}
## Dégâts élémentaires bonus (pourcentages) et pénétration de résistance tenant compte
## des objets portés. Remplis au début de partie dans main.gd.
static var damage_bonus := {}
static var pen := {}
## Vrai pendant l'application de dégâts reçus du réseau (ne pas appliquer deux fois).
static var remote_hit := false


static func res_mult(res: float, element: String) -> float:
	var r := res
	if element == "chaos" and r > 0.0:
		r *= 0.5
	return 1.0 - r


static func element_code(element: String) -> int:
	return int(CODES.get(element, 0))


static func element_from_code(code: int) -> String:
	for e in CODES:
		if CODES[e] == code:
			return e
	return ""
