extends Node3D
## Décor partagé (écran titre et partie) : applique le niveau de graphismes choisi.
##   Basse   : sans brouillard volumétrique ni occlusion ambiante, ombres simples
##   Moyenne : brouillard volumétrique, occlusion ambiante, MSAA 2x
##   Haute   : + réflexions (flaques), lumière indirecte écran, ombres des braseros, TAA
##   Ultra   : + illumination globale (SDFGI), ombres très fines, MSAA 4x

@onready var _env: Environment = $WorldEnvironment.environment
@onready var _moon: DirectionalLight3D = $Moon


func _ready() -> void:
	# Copie propre de l'environnement : changer de zone ne doit pas modifier la
	# ressource partagée par toutes les scènes qui utilisent ce décor.
	_env = _env.duplicate(true)
	_env.sky = _env.sky.duplicate(true)
	$WorldEnvironment.environment = _env
	apply_quality(GameData.graphics_quality())


func apply_quality(q: int) -> void:
	var vp := get_viewport()
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = q >= 2
	vp.positional_shadow_atlas_size = 4096 if q >= 2 else 2048
	vp.mesh_lod_threshold = 1.0 if q >= 2 else 2.0

	var shadow_quality: RenderingServer.ShadowQuality = [RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q]
	RenderingServer.directional_soft_shadow_filter_set_quality(shadow_quality)
	RenderingServer.positional_soft_shadow_filter_set_quality(shadow_quality)
	RenderingServer.directional_shadow_atlas_set_size(8192 if q >= 3 else 4096, true)
	_moon.directional_shadow_max_distance = [40.0, 50.0, 60.0, 80.0][q]

	_env.ssao_enabled = q >= 1
	_env.volumetric_fog_enabled = q >= 1
	_env.ssr_enabled = q >= 2
	_env.ssr_max_steps = 64 if q >= 3 else 40
	_env.ssr_fade_in = 0.15
	_env.ssr_fade_out = 2.0
	_env.ssil_enabled = q >= 2
	_env.ssil_intensity = 1.0
	_env.sdfgi_enabled = q >= 3
	_env.sdfgi_use_occlusion = true
	_env.sdfgi_energy = 2.2
	_env.sdfgi_bounce_feedback = 0.5
	_env.sdfgi_read_sky_light = true
	_env.sdfgi_min_cell_size = 0.2
	_env.sdfgi_cascades = 4
	# Rayons de lune dans le brouillard, plus marqués en haute qualité.
	_moon.light_volumetric_fog_energy = 0.6 if q < 2 else 1.0
	# La SDFGI remplace une partie de la lumière ambiante : on compense en Ultra.
	_env.tonemap_exposure = 1.8 if q >= 3 else 1.35
	_moon.light_energy = 1.5 if q >= 3 else 1.2


## Ambiance d'une zone (voir zone_manager.gd) : couleurs du brouillard, de la
## lune, de l'horizon et de la lumière ambiante ; le brouillard s'épaissit.
func apply_zone(def: Dictionary, zone: int) -> void:
	_env.fog_light_color = def.fog
	_env.volumetric_fog_albedo = def.albedo
	_env.ambient_light_color = def.ambient
	_env.fog_density = 0.02 + 0.003 * mini(zone - 1, 4)
	_moon.light_color = def.moon
	var sky := _env.sky.sky_material as ProceduralSkyMaterial
	if sky:
		sky.sky_horizon_color = def.horizon
		sky.ground_horizon_color = def.horizon.darkened(0.55)
