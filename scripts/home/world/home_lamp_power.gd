## 一个摆件的实际点光与发光表面。材质和补间均属于这一个灯具实例。
extends RefCounted

## 裁墙与房间交接期间，发光也沿用现有裁切材质。
const Cutouts = preload("res://scripts/home/world/home_cutout_materials.gd")

## 每个确实发光的表面和它独享的原始材质。
class Emitter:
	## 实际所在的网格、表面索引和该灯独享的原始材质。
	var mesh: MeshInstance3D
	## 网格内部的材质表面索引。
	var index: int
	## 保留原纹理采样并写入私有发光值的材质。
	var material: StandardMaterial3D
	## 额定发光倍数，灯罩比灯泡更加柔和。
	var strength: float

## 点击目标与逐帧表现分别保存，快速反复按下时从当前亮度衔接。
var on := true
## 已渲染的通电量与执行当前过渡的补间。
var _level := 1.0
## 快速二次点击会替换此补间。
var _fade: Tween
## 灯的实际补光和原有不同款式的能量。
var _light: Light3D
## 房间分配能量额度所用的额定光强。
var nominal_energy: float
## 仅登记灯泡、灯芯和原本参与发光的表面。
var _emitters: Array[Emitter] = []
## 受墙遮挡的覆盖率、动作反馈与房间交接分别更新。
var _coverage := 1.0
## 房间淡动覆盖率。
var _stage := 1.0
## 短点或放置动效附带的轻量能量倍率。
var _motion := 1.0
## 当前房间为每盏灯分配的统一系数。
var _budget := 1.0

## 使用 [param light] 的颜色装配 [param owner] 模型内已有的灯芯。
func _init(owner: Node3D, light: Light3D) -> void:
	_light = light
	nominal_energy = light.light_energy
	var copies: Dictionary[StandardMaterial3D, StandardMaterial3D] = {} # 同盏灯的重复网格表面共享一个发光材质。
	for mesh: MeshInstance3D in owner.find_children("*", "MeshInstance3D", true, false): # 包括独立铰接件中的灯芯。
		if mesh.mesh == null or mesh.material_override != null:
			continue
		for index: int in mesh.mesh.get_surface_count(): # 只有实际标注的表面由开关接管。
			var source := mesh.get_active_material(index) as StandardMaterial3D # 导出标记或既有立灯的实际灯泡。
			if source == null or (not source.resource_name.begins_with("LampEmitter") and mesh.name != &"Bulb"):
				continue
			var material: StandardMaterial3D = copies.get(source) # 纹理仍由原有图集供给。
			if material == null:
				material = source.duplicate() as StandardMaterial3D
				material.emission_enabled = true
				if not source.emission_enabled:
					material.emission = Color("#fa7c9c") if source.resource_name == "LampEmitterWarm" else light.light_color
				copies[source] = material
			mesh.set_surface_override_material(index, material)
			var emitter := Emitter.new() # 裁切期间也能通过同一个表面找到临时材质。
			emitter.mesh = mesh
			emitter.index = index
			emitter.material = material
			emitter.strength = source.emission_energy_multiplier if source.emission_enabled else .60
			if source.resource_name == "LampEmitterShade":
				emitter.strength = .18 # 亚麻灯罩轻透暖色，灯泡仍是最亮区域。
			elif source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				emitter.strength = .31 # 半透明伞盖保留颜色和体积感。
			_emitters.append(emitter)
	_apply()

## [param value] 是已保存的开关。[param immediate] 用于首次装配或静态试铺。
func set_on(value: bool, immediate: bool) -> void:
	if on == value and not immediate:
		return
	on = value
	if _fade != null:
		_fade.kill()
		_fade = null
	var target := 1.0 if on else 0.0 # 从当前画面继续，适配快速反复开关。
	if immediate or not (_light.get_parent() as Node3D).is_visible_in_tree() or is_equal_approx(_level, target):
		_set_level(target)
		return
	var seconds := (.28 if on else .22) * lerpf(.52, 1.0, absf(target - _level)) # 短距离反向衔接更灵敏。
	_fade = _light.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fade.tween_method(_set_level, _level, target, seconds)

## [param value] 为这间房根据灯具数量分配的补光比例。
func set_budget(value: float) -> void:
	_budget = value
	_apply()

## [param alpha] 令灯光跟随原有空间运镜。
func set_stage(alpha: float) -> void:
	_stage = alpha
	_apply()

## [param coverage] 为墙的覆盖率，[param motion] 为一次局部动作脉冲。
func refresh(coverage: float, motion: float) -> void:
	_coverage = coverage
	_motion = motion
	_apply()

## [param value] 是灯泡和点光共用的通电量。
func _set_level(value: float) -> void:
	_level = value
	_apply()

## 关闭时停用实时灯提交。既有裁切材质使用同一次计算得到的发光量。
func _apply() -> void:
	var power := _level * _stage # 交接时让已消隐房间的灯光随舞台逐步退出。
	var energy := nominal_energy * power * _coverage * _motion * _budget # 墙挂件的实体遮挡同时约束它的点光。
	if not is_equal_approx(_light.light_energy, energy):
		_light.light_energy = energy
	var shines := energy > .001 # 零能量灯不占实时灯槽。
	if _light.visible != shines:
		_light.visible = shines
	for emitter: Emitter in _emitters: # 只遍历已装配的专用发光表面。
		var multiplier := emitter.strength * power # 灯芯的视觉亮度由自己的通电状态决定。
		if not is_equal_approx(emitter.material.emission_energy_multiplier, multiplier):
			emitter.material.emission_energy_multiplier = multiplier
		var active := emitter.mesh.get_active_material(emitter.index) as ShaderMaterial # 正式裁墙与房间淡动可临时替换材质。
		if active != null and (active.shader == Cutouts.SOLID or active.shader == Cutouts.GLASS):
			var emission := emitter.material.emission * multiplier # 与裁切前的发光量一致。
			if active.get_shader_parameter(&"emission_color") != emission:
				active.set_shader_parameter(&"emission_color", emission)
