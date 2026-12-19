extends RefCounted

## 同一母图坐标下的视口和绘制工厂。
const Layout := preload("res://scripts/ui/start_menu/coastal/render_layout.gd")
## 建筑视觉层：输入命中与状态不依赖效果算法；可按uniform契约替换材质。
## Shader输入类型验证，失败时不替换当前可用材质。
const Uniforms=preload("res://scripts/ui/start_menu/coastal/effect_uniforms.gd")
## 默认效果保留建筑纹理，只在内边缘与斜向掠光中提示交互。
const DEFAULT_SHADER := "res://shaders/ui/main_menu/entry_highlight.gdshader"
## 这两种内置效果支持局部蒙版，同时在零强度时完全透传。
const REGION_SHADERS := [DEFAULT_SHADER, "res://shaders/ui/main_menu/entry_sweep.gdshader"]
## 当前场景独占高亮材质，不修改共享资源实例。
var material: ShaderMaterial
## 承载前级场景纹理及当前高亮材质的显示节点。
var display: TextureRect
## 基础表现来自entries.style，效果参数不能改业务状态。
var style: Dictionary={}
## 入口对应的可见蒙版；不等同于点击范围。
var masks: Dictionary={}
## 只有裁切过的蒙版才需要从母图 UV 映射到这个像素矩形。
var _mask_regions: Dictionary[String, Rect2i] = {}
## 已安装的自定义效果使用原画幅采样，切回内置效果即释放补齐的蒙版。
var _full_masks: Dictionary = {}
## 当前蒙版身份；离开后暂时保留以便渐出。
var active_id := ""
## 权限和按下状态共同决定的目标强度。
var desired := 0.0
## 连续过渡后的当前强度。
var amount := 0.0
## 当前反馈色；替换算法时保留。
var accent := Vector3(1.0,.83,.51)
## 显式效果时间，与本机日时钟分离。
var effect_seconds := 0.0
## 高亮画面变更世代，不包含隐藏时的时钟进位。
var revision := 0
## 两个内置效果支持零强度透传和局部最终合成。自定义着色器可以改变整幅图的透明度。
var uses_builtin_effect := true
## 只有实际可见的动态算法才需要连续的时间 uniform。
var _animated := true
## 最近一次提交的扫光时间。
var _submitted_seconds := 0.0

## [param host] 提供贴图，[param folder] 为数据根，[param view] 在风和港口之前。
## [param source] 是当前受光结果。
func configure(host: Node, folder: String, view: SubViewport, source: Texture2D) -> void:
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("config/entries.json"))) # 单一几何与样式来源。
	style=data.style.duplicate(true)
	for entry: Dictionary in data.entries: # 每个入口只加载对应可见蒙版，不读取命中轮廓。
		var key := "entry_assets/%s.png" % entry.id # 与发布器的局部像素范围共用身份。
		masks[entry.id] = host.texture_file(folder.path_join(key))
		var bounds: Rect2i = host.assets.regions.get(key, Rect2i()) # 全图旧包和制作源可没有记录。
		if bounds.has_area() and bounds.size != Vector2i(source.get_size()):
			_mask_regions[entry.id] = bounds
	display = Layout.artwork(view, source, Rect2(Vector2.ZERO, source.get_size()))
	var candidate: Dictionary=prepare_effect({}) # 默认材质也走同一个真实契约。
	assert(candidate.ok,str(candidate.get("error","Invalid default hover")))
	install_effect(candidate)

## [param effect] 只指定shader与parameters；返回成功候选或错误说明，不修改当前材质或过渡。
func prepare_effect(effect: Variant) -> Dictionary:
	if display==null:
		return {"ok":true,"skip":true} if effect is Dictionary and effect.is_empty() else {"ok":false,"error":"此场景未配置建筑高亮层"}
	if not effect is Dictionary:
		return {"ok":false,"error":"hover必须为对象"}
	for key: String in effect: # 拒绝配置中未知字段，避免表现参数静默失效。
		if key not in ["shader","parameters"]:
			return {"ok":false,"error":"未知hover字段："+key}
	if not effect.get("shader",DEFAULT_SHADER) is String or not effect.get("parameters",{}) is Dictionary:
		return {"ok":false,"error":"hover.shader必须为路径，parameters必须为对象"}
	var defaults: Dictionary={"fill_gain":float(style.get("fill_gain",.018)),"inner_edge_gain":float(style.get("inner_edge_gain",.22)),"sheen_gain":float(style.get("sheen_gain",.028)),"sheen_speed":float(style.get("sheen_speed",.035))} # 替换算法仅继承其声明过的基础参数。
	var path: String = effect.get("shader", DEFAULT_SHADER) # 决定外部材质是否需要全幅蒙版。
	var parameters: Dictionary = effect.get("parameters", {}) # 区域来自资产清单，不能被内置效果参数覆盖。
	if path in REGION_SHADERS and parameters.has("entry_mask_rect"):
		return {"ok":false,"error":"entry_mask_rect 由入口蒙版决定"}
	var candidate: Dictionary = Uniforms.prepare(path, parameters, defaults) # 先校验 shader 再准备它的输入。
	if not candidate.ok or path in REGION_SHADERS or _mask_regions.is_empty():
		return candidate
	if not _full_masks.is_empty():
		candidate.full_masks = _full_masks
		return candidate
	var restored: Dictionary = {} # 仅显式安装自定义 shader 才补齐，失败时仍保留原效果。
	for id: String in _mask_regions: # 港口始终是全幅，可以直接使用原资源。
		var cut: Image = masks[id].get_image() # 仅在替换效果时读回一次，悬停期间不读像素。
		if cut == null or cut.is_empty():
			return {"ok":false,"error":"无法还原入口蒙版：" + id}
		var full := Image.create_empty(int(display.size.x), int(display.size.y), false, cut.get_format()) # 与前级画布使用同一像素网格。
		full.fill(Color.BLACK)
		full.blit_rect(cut, Rect2i(Vector2i.ZERO, cut.get_size()), _mask_regions[id].position)
		restored[id] = ImageTexture.create_from_image(full)
	candidate.full_masks = restored
	return candidate

## [param candidate] 由prepare_effect生成；一次性替换，不重建命中或重新绑定业务信号。
func install_effect(candidate: Dictionary) -> void:
	if candidate.get("skip",false):
		return
	material=candidate.material
	var shader_path: String = candidate.shader # 未核对的替换效果沿用全图输入和原绘制链路。
	uses_builtin_effect = shader_path in REGION_SHADERS
	_full_masks = candidate.get("full_masks", {})
	var id: String=active_id if masks.has(active_id) else str(masks.keys()[0]) # 离开时仍保留旧入口的渐出。
	_bind_mask(id)
	material.set_shader_parameter("strength",amount)
	material.set_shader_parameter("accent",accent)
	_submitted_seconds = effect_seconds
	material.set_shader_parameter("effect_seconds", effect_seconds)
	display.material = material
	if shader_path == DEFAULT_SHADER:
		_animated = float(candidate.parameters.sheen_gain) != 0.0 and float(candidate.parameters.sheen_speed) != 0.0
	else:
		_animated = not uses_builtin_effect or float(candidate.parameters.get("sweep_gain", 0.16)) != 0.0
	revision += 1

## [param id] 对应当前入口。全幅图保留原 UV，港口描边继续使用相同的双线性采样。
func _bind_mask(id: String) -> void:
	material.set_shader_parameter("entry_mask", _full_masks.get(id, masks[id]))
	if uses_builtin_effect:
		var rect: Rect2i = _mask_regions.get(id, Rect2i()) # 空矩形表示直接使用原 UV。
		material.set_shader_parameter("entry_mask_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))

## [param id] 为空表示离开；[param mode] 区分权限，[param pressed] 为按下反馈。
func set_target(id: String, mode: String, pressed: bool=false) -> void:
	if material==null:
		return
	if id.is_empty() or not masks.has(id):
		desired = 0.0
		if amount == 0.0:
			active_id = ""
		return
	if active_id!=id:
		active_id=id
		amount=0.0
		material.set_shader_parameter("strength",amount)
		_bind_mask(id)
		revision += 1
	var rgb: Array = style.available_color if mode == "available" else style.locked_color # 权限状态色。
	var color := Vector3(rgb[0], rgb[1], rgb[2]) # 不重复提交相同高亮色。
	if color != accent:
		accent = color
		material.set_shader_parameter("accent", accent)
		revision += 1
	desired=(1.0 if mode=="available" else float(style.locked_strength))*(float(style.pressed_multiplier) if pressed else 1.0)

## [param delta] 独立推进悬停强度，不重置其他动画。
func advance(delta: float) -> void:
	if material == null or amount == desired:
		return
	var duration: float = style.fade_in_seconds if desired > amount else style.fade_out_seconds # 渐出略长。
	var weight := 1.0 - exp(-maxf(delta, 0.0) * 3.0 / maxf(duration, .001)) # 连续指数插值。
	var next := lerpf(amount, desired, weight) # 当前输入的下一步强度。
	if absf(next - desired) < .001:
		next = desired
	if amount == next:
		return
	amount = next
	material.set_shader_parameter("strength", amount)
	revision += 1
	if amount == 0.0:
		active_id = ""
	_submit_elapsed()

## [param seconds] 显式动作时钟；隐藏时只记住时间，下一次出现沿用原相位。
func set_elapsed(seconds: float) -> void:
	effect_seconds = seconds
	_submit_elapsed()

## 返回是否仍须使用此层；内置效果完全消退后由上游直接透传。
func needs_view() -> bool:
	return material != null and (amount > 0.0 or not uses_builtin_effect)

## 只为仍可见的扫光刷新时间。
func _submit_elapsed() -> void:
	if not needs_view() or not _animated or effect_seconds == _submitted_seconds:
		return
	_submitted_seconds = effect_seconds
	material.set_shader_parameter("effect_seconds", effect_seconds)
	revision += 1
