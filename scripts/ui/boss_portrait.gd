## 共用首领肖像。单层绘制切角铜框、角色点色和原画，随宿主释放，不持有全局贴图缓存。
extends ColorRect

## 一次绘制完成取景、暗衬和边缘遮罩。
const PORTRAIT_SHADER = preload("res://shaders/ui/boss_portrait.gdshader")
## 取景和配色共用同一个首领身份。
const BossArt = preload("res://scripts/adventure/ui/boss_portrait_art.gd")

## 每枚肖像仅保存自己的资源和绘制参数，实际着色器由引擎共享。
var _ink := ShaderMaterial.new()
## 已提交的阶段色量，阻止静止的头像重复写入材质。
var _phase_mix := 0.0

## 就绪前即可指定素材；肖像区域始终由宿主处理输入。
func _init() -> void:
	_ink.shader = PORTRAIT_SHADER
	material = _ink
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## 呈现 [param type_id] 和 [param texture]，空图使用对应角色色的刻印占位。[br]
## 兼容独立小图和图集区域；只传采样坐标，不读取像素或重新上传贴图。
func present(type_id: int, texture: Texture2D) -> void:
	_ink.set_shader_parameter(&"accent", BossArt.accent_for(type_id))
	if texture == null:
		_ink.set_shader_parameter(&"has_picture", false)
		_ink.set_shader_parameter(&"picture", null)
		return
	var source: Texture2D = texture # 普通小图直接交给渲染器。
	var region: Rect2 = BossArt.region_for(type_id, texture) # 优先采用登记的原画取景。
	if texture is AtlasTexture and texture.atlas != null:
		source = texture.atlas
		region = texture.region if texture.region.has_area() else Rect2(Vector2.ZERO, source.get_size())
	var pixels: Vector2 = source.get_size() # 采样区域转为底层贴图的归一化坐标。
	var origin: Vector2 = (region.position + Vector2(0.5, 0.5)) / pixels # 内缩半个纹素，避免采到图集邻格。
	var span: Vector2 = (region.size - Vector2.ONE).max(Vector2.ZERO) / pixels # 保留单像素源图的合法区域。
	_ink.set_shader_parameter(&"source_uv", Vector4(origin.x, origin.y, span.x, span.y))
	_ink.set_shader_parameter(&"source_aspect", region.size / maxf(region.size.x, region.size.y))
	_ink.set_shader_parameter(&"picture", source)
	_ink.set_shader_parameter(&"has_picture", true)

## [param value] 为零至一的阶段色量，静止时复用已提交的值。
func set_phase_mix(value: float) -> void:
	if _phase_mix != value:
		_phase_mix = value
		_ink.set_shader_parameter(&"phase_mix", value)
