## 横屏海滨扩景。两边的画带与母图共用场景机位、时钟、绘制顺序和原有建筑命中。
extends "res://scripts/ui/mobile/panorama_sides.gd"

## 只装入扩绘的两条边带，不能把整幅静态彩图压在动态港口上。
const ATLAS := "res://assets/adventure/main_menu/coastal/textures/mobile_shores.res"
## 平板纵向化的天空树冠与草坡，中央原画只有一份。
const VERTICAL := "res://assets/adventure/main_menu/coastal/textures/mobile_vertical.res"
## 精确的时段、海面和雾色由 MenuClock 传入。
var _ink := ShaderMaterial.new()
## 上次提交的时态对象，时钟未推进时无需重新给材质赋值。
var _last: Dictionary
## 原港口当前纹理用于取海水与天际交接处的颜色，不复制画布或截图。
var _harbor: Texture2D
## [param artwork] 是中央原画尺寸，[param light] 沿用当前场景已取样的日周期。
func build(artwork: Vector2, light: Dictionary) -> void:
	configure(artwork, load(ATLAS) as Texture2D, 436.0, Vector2(338, 496), 1.23)
	configure_height(load(VERTICAL) as Texture2D, 316.0, Vector2(277, 363))
	_ink.shader = preload("res://shaders/ui/main_menu/mobile_shores.gdshader")
	material = _ink
	relight(light)

## [param light] 含海滨着色器已使用的光照参数。复用日周期，避免两个时钟在转场和午夜漂移。
## [param harbor] 是主城已合成的纹理，合成器切换局部更新时也跟随新的颜色来源。
func relight(light: Dictionary, harbor: Texture2D = null) -> void:
	if harbor != null and harbor != _harbor:
		_harbor = harbor
		_ink.set_shader_parameter("harbor_edge", harbor)
	if is_same(_last, light):
		return
	_last = light
	for key: String in ["light_direction", "ambient_rgb", "key_rgb", "saturation", "sky_top", "sky_horizon",
			"sky_mix", "cloud_color", "water_tint", "foreground_shade_strength", "distance_haze_strength",
			"horizon_glow_color", "horizon_glow_strength", "horizon_glow_x"]: # 地面反光、远海及天空共享正式参数。
		if light.has(key):
			_ink.set_shader_parameter(key, light[key])
