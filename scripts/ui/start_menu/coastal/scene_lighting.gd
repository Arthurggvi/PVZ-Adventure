## 全景受光和局部窗光共用一张持久视口。窗灯动画只覆写已核对的灯光包络。
extends RefCounted

## 同一母图坐标下的视口和绘制工厂。
const Layout := preload("res://scripts/ui/start_menu/coastal/render_layout.gd")
## 复用宿主的资源缓存；调参首次使用旧底图时才读取。
const AssetStore := preload("res://scripts/ui/start_menu/coastal/asset_store.gd")
## 先验证日周期输入与材质声明，再写入确实变化的参数。
const Uniforms := preload("res://scripts/ui/start_menu/coastal/effect_uniforms.gd")
## 两份材质共享这张 shader 和所有输入纹理。
const Relight := preload("res://shaders/ui/main_menu/relight.gdshader")
## 原始工作底图的逻辑键，RGB 为地表修复前颜色，Alpha 为旧溢光权重。
const WORKING_BASE := "working_base.png"
## 全景精灵与窗光精灵在同一视口内的可见层，供每次提交选择绘制范围。
const BASE_LAYER := 1
## 窗光精灵在全景之后绘制，保留原有局部 UV 和材质的取样顺序。
const WINDOW_LAYER := 2
## 受光图首次绘制整幅母图，之后保留上一次提交的像素。
var base_view: SubViewport
## 调参门面可查询当前实际倍率。
var window_material: ShaderMaterial
## 只接受日周期或手动光照的输入。
var _base_material: ShaderMaterial
## 旧制作包没有局部包络时，窗光材质本身覆盖整幅母图。
var _has_window_regions := false
## 当前宿主唯一的资源入口，供手动切回旧版地表或溢光时使用。
var _assets: AssetStore
## 一次调参取用原工作底图后，其纹理可继续供本宿主的后续变化复用。
var _using_working_base := false
## 缓存光照 shader 的输入类型和已验证提交值。
var _types: Dictionary = {}
## 最近一次成功写入的时态参数。
var _committed: Dictionary = {}

## [param host] 提供统一贴图入口，[param parent] 是消费方，[param folder] 为数据根。
## [param size] 与 [param regions] 使用母图坐标；[param reference] 提供共用参考光。
func configure(host: Node, parent: Node, folder: String, size: Vector2i,
		regions: Array[Rect2], reference: Dictionary) -> void:
	_assets = host.assets
	base_view = Layout.make_view(size, parent, "Relight")
	base_view.canvas_cull_mask = BASE_LAYER
	var master: Texture2D = host.texture_file(folder.path_join("master_original.png")) # 不替换母图。
	_base_material = ShaderMaterial.new()
	_base_material.shader = Relight
	for declaration: Dictionary in Relight.get_shader_uniform_list(): # 只在构建时获取真实类型。
		_types[str(declaration.name)] = int(declaration.type)
	var inputs := {"ground_finished": "ground_finished.png",
		"normal_data": "maps/normal.png", "control_data": "maps/controls.png",
		"environment_data": "maps/environment.png", "local_emission_data": "finish_maps/local_emission.png",
		"source_halo_data": "finish_maps/source_halo.png"} # 所有贴图仍由宿主同一缓存拥有。
	for key: String in inputs: # 不增加独立光场纹理。
		if key in ["local_emission_data","source_halo_data"]:
			host.assets.bind_region(_base_material,key,folder.path_join(inputs[key]))
		else:
			_base_material.set_shader_parameter(key,host.texture_file(folder.path_join(inputs[key])))
	_base_material.set_shader_parameter("base_working", _base_material.get_shader_parameter("ground_finished"))
	_assets.bind_receiver(_base_material, folder.path_join("attenuation_maps/receivers.rgba32f"))
	for key: String in reference: # 固定校准参数，与实时灯光无关。
		var value: Array = reference[key] # 同一光照模型的 RGB 或方向向量。
		_base_material.set_shader_parameter(key, Vector3(value[0], value[1], value[2]))
	window_material = _base_material.duplicate()
	var full := Rect2(Vector2.ZERO, Vector2(size)) # 缺已验证包络时窗光沿用全景绘制。
	var base := Layout.region(base_view, master, full, _base_material) # 保持全景光栅顺序与原来的参考底图一致。
	base.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	base.visibility_layer = BASE_LAYER
	_has_window_regions = not regions.is_empty()
	var bounds_to_draw: Array = regions if _has_window_regions else [full] # 旧制作包的完整画布也使用原 UV。
	for bounds: Rect2 in bounds_to_draw: # 先绘参考底图，再按原次序覆写局部像素。
		var sprite := Layout.region(base_view, master, bounds, window_material) # 保留各矩形独立的光栅插值。
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.visibility_layer = WINDOW_LAYER

## [param values] 为光照参数或关键帧；部分热调只覆盖 [param current] 已提交的对应字段。
## 缺失时沿用 shader 默认值，任一旧通道可见时返回真。
static func needs_working_base(values: Dictionary, current: Dictionary = {}) -> bool:
	var ground := float(values.get("ground_strength", current.get("ground_strength", 1.0))) # 取 1 时完全使用完成版地面。
	var spill := float(values.get("legacy_spill_strength", current.get("legacy_spill_strength", 0.0))) # 取 0 时不读旧溢光权重。
	return ground != 1.0 or spill != 0.0

## [param values] 为时态参数。-1 为验证失败，0 为无变化，1 为受光像素失效。
func apply_uniforms(values: Dictionary) -> int:
	var decoded: Dictionary = Uniforms.scene_values(values, _types) # 验证后再统一提交，失败保留全帧。
	if not decoded.ok:
		push_error(str(decoded.error))
		return -1
	if not decoded["values"].has("enabled"):
		decoded["values"]["enabled"] = true
	if not _using_working_base and needs_working_base(decoded["values"], _committed):
		var working := _assets.texture(_assets.root.path_join(WORKING_BASE)) # 先取得两份材质需要的原底图，再提交本次热调。
		if working == null:
			return -1
		_base_material.set_shader_parameter("base_working", working)
		window_material.set_shader_parameter("base_working", working)
		_using_working_base = true
	var changed := false # 空闲时不重写材质参数。
	for key: String in decoded["values"]: # 真实日周期拥有的参数，不写效果控制器的倍率。
		var value: Variant = decoded["values"][key] # 已转换为实际 GDScript shader 参数类型。
		if _committed.get(key) == value:
			continue
		_committed[key] = value
		_base_material.set_shader_parameter(key, value)
		window_material.set_shader_parameter(key, value)
		changed = true
	return int(changed)

## [param local] 表示窗光有实际贡献；[param full] 表示保留的全景底色也已失效。
## 按视口掩码选已有绘制命令，使本帧新时态和局部灯光能在同一张目标上按序生效。
func select_draw(local: bool, full: bool) -> void:
	# Compatibility 的不透明视口绘制时保留目标 Alpha；首次及全图重建须先把它清为 1。
	# 旧制作包每次覆盖全图。正式局部绘制则沿用上次单次清屏后的底色和 Alpha。
	base_view.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE if full or not _has_window_regions else SubViewport.CLEAR_MODE_NEVER
	if not local:
		base_view.canvas_cull_mask = BASE_LAYER
	elif full and _has_window_regions:
		base_view.canvas_cull_mask = BASE_LAYER | WINDOW_LAYER
	else:
		base_view.canvas_cull_mask = WINDOW_LAYER

## [param energy] 是四组效果倍率。仅当相关光场有贡献且倍率不同于静态参考时需要局部层。
func needs_window_light(energy: Vector4) -> bool:
	return energy != Vector4.ONE and bool(_committed.get("enabled", true)) and (
		float(_committed.get("local_strength", 0.0)) != 0.0
		or float(_committed.get("halo_strength", 0.0)) != 0.0
		or (float(_committed.get("window_energy", 0.0)) != 0.0
			and float(_committed.get("emission_balance", 1.0)) != 0.0))
