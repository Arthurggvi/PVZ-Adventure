## 按家园场景复用米制饰面材质，变更房间时无需重新加载纹理。
extends RefCounted
class_name HomeFinishPalette

## 共用既有材质图集与连续橡木铺装。
const ATLAS_PATH := "res://assets/home/models/starter/starter_surfaces.png"
const OAK_PATH := "res://assets/home/models/starter/starter_oak.png"
## 场景与样板分别使用三维和二维出光。
const COVERING = preload("res://shaders/home/editor_covering.gdshader")
const SAMPLE_PATH := "res://shaders/home/market_finish.gdshader"

## 只创建玩家使用到的替换材质。
var _cache: Dictionary[String, ShaderMaterial] = {}
## 每次打开百货仅在浏览饰面时建立样板材质。
var _samples: Dictionary[String, ShaderMaterial] = {}

## [param category]、[param style] 是饰面目录身份，原有饰面返回 null。
func material(category: String, style: String) -> Material:
	if style == HomeDecorCatalog.DEFAULT_FINISH:
		return null
	var key := category + "/" + style # 同种饰面在多个房间可以共用。
	if not _cache.has(key):
		_cache[key] = _make(COVERING, HomeDecorCatalog.FINISHES[category][style])
	return _cache[key]

## 在商品样板上预览 [param category] 的 [param style]，仅用于可购买的替换饰面。
func sample(category: String, style: String) -> ShaderMaterial:
	var key := category + "/" + style # 浏览其他分类再返回时复用已创建的样板。
	if not _samples.has(key):
		_samples[key] = _make(load(SAMPLE_PATH) as Shader, HomeDecorCatalog.FINISHES[category][style])
	return _samples[key]

## 将目录 [param info] 与家园原始纹理绑定到 [param shader]，供房间或商品样板采样。
static func _make(shader: Shader, info: Dictionary) -> ShaderMaterial:
	var finish := ShaderMaterial.new() # ResourceLoader 在已持有的材质间复用两张贴图。
	finish.shader = shader
	finish.set_shader_parameter("surface_atlas", load(ATLAS_PATH))
	finish.set_shader_parameter("oak_pattern", load(OAK_PATH))
	finish.set_shader_parameter("style_id", info.kind)
	finish.set_shader_parameter("style_tint", info.tint)
	return finish
