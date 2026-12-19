## 熔炉僵王独占的总线与效果租约；只处理混音，不加载音轨或修改用户滑杆。
extends RefCounted

## 技能与待机汇合后送往SFX，保留原生静音和音量设置。
var boss_bus: StringName = &""
## 实际安装时的普通战斗声路由，用于验收和避免夺取其他环境租约。
var original_routes: Dictionary = {}
## 本实例当前使用的两条普通音效路线。
var routes: Dictionary = {}
## 同一场景的弱引用，退出时不延长场景生命周期。
var _owner: WeakRef
## 仅保存本实例创建的总线名，绝不长期保存易变的索引。
var _created: Array[StringName] = []
## 效果按资源身份撤销，保留同一总线原有的处理链。
var _effects: Array[Dictionary] = []
## 有界的增益器及基础衰减、技能衰减深度。
var _amps: Array[Dictionary] = []
## 仅原先两路均为SFX时才取得环境门面租约。
var _leased: bool = false
## 技能压低包络，0到1，真实动作开始后才上升。
var _envelope: float = 0.0
## 最后一名Boss离场时平滑撤回普通声的基础衰减。
var _presence: float = 1.0
## 观测到的Boss采样峰值；不是重建后的真峰值测量。
var _max_boss_peak: float = -200.0
## 实际炉膛总线，空名表示当前战场没有该独立声场。
var _furnace_bus: StringName = &""
## 所有效果与总线已经撤销时防止重复清理。
var _released: bool = false

## [param owner] 持有本租约；[param game] 是其祖先战场。缺少SFX时拒绝改走Master。
func configure(owner: Node, game: Node) -> bool:
	if AudioServer.get_bus_index(&"SFX") < 0: return false
	_owner = weakref(owner)
	original_routes = {"combat": SoundManager.spatial_sfx_bus(SoundManager.SFXSpace.COMBAT), "distant": SoundManager.spatial_sfx_bus(SoundManager.SFXSpace.DISTANT)}
	routes = original_routes.duplicate()
	_leased = original_routes.combat == &"SFX" and original_routes.distant == &"SFX"
	if _leased:
		routes.combat = _create_bus("FurnaceCombat_%s" % owner.get_instance_id())
		routes.distant = _create_bus("FurnaceDistant_%s" % owner.get_instance_id())
	boss_bus = _create_bus("FurnaceBoss_%s" % owner.get_instance_id()) # 较高索引先混音，供普通声侧链读取。
	var limiter := AudioEffectHardLimiter.new() # 双Boss合流后统一限制峰值。
	limiter.ceiling_db = -3.0; limiter.pre_gain_db = 0.0; limiter.release = 0.1
	_attach(boss_bus, limiter)
	_ordinary(routes.combat, -6.0 if routes.combat == routes.distant else -5.0, &"combat")
	if routes.distant != routes.combat: _ordinary(routes.distant, -6.0, &"distant")
	if _leased: SoundManager.set_environment_routes(owner, routes.combat, routes.distant)
	var director: Node = game.get_node_or_null(^"FurnaceDirector") if is_instance_valid(game) else null # 只借用本场炉膛总线。
	if director != null and director.has_method(&"boss_environment_audio_bus"):
		_furnace_bus = StringName(director.call(&"boss_environment_audio_bus"))
		if _furnace_bus not in [&"", &"SFX", &"Master", &"BGM"]: _amplify(_furnace_bus, 0.0, -3.5, &"furnace")
	# BGM 只由 FurnaceAudio 管理；此处绝不重复申请音乐压低效果。
	advance(0.0, false, true)
	return true

## [param requested] 是实例唯一名称；返回已创建且发送到SFX的新总线名。
func _create_bus(requested: String) -> StringName:
	var unique: StringName = StringName(requested) # 名称碰撞时只增后缀，绝不接管已有总线。
	while AudioServer.get_bus_index(unique) >= 0: unique = StringName(String(unique) + "_")
	AudioServer.add_bus()
	var index: int = AudioServer.bus_count - 1 # 仅本次调用中使用的新总线位置。
	AudioServer.set_bus_name(index, unique); AudioServer.set_bus_send(index, &"SFX")
	_created.append(unique)
	return unique

## 给普通声[param bus]设置[param base_db]基础衰减；[param role]用于验收标识。
func _ordinary(bus: StringName, base_db: float, role: StringName) -> void:
	if bus in [&"", &"SFX", &"Master", &"BGM"]: return # 混合自有路由时不压低公共UI总线。
	_amplify(bus, base_db, -5.0, role)
	var compressor := AudioEffectCompressor.new() # 峰值叠加时由真实Boss音频驱动，不是固定削平普通音效。
	compressor.threshold = -12.0; compressor.ratio = 3.0
	compressor.attack_us = 2000.0; compressor.release_ms = 220.0
	compressor.gain = 0.0; compressor.mix = 1.0; compressor.sidechain = boss_bus
	_attach(bus, compressor)

## [param bus]按名字定位；[param effect]仅登记本实例添加的资源身份。
func _attach(bus: StringName, effect: AudioEffect) -> bool:
	var index: int = AudioServer.get_bus_index(bus) # 总线随场景增删，调用时重新查询。
	if index < 0: return false
	AudioServer.add_bus_effect(index, effect)
	_effects.append({"bus": bus, "effect": effect})
	return true

## 给[param bus]追加独占增益器；[param base_db]是常驻衰减，[param depth_db]是技能衰减，[param role]标识用途。
func _amplify(bus: StringName, base_db: float, depth_db: float, role: StringName) -> void:
	var effect := AudioEffectAmplify.new() # 不写已有增益器，也不改变总线音量滑杆。
	effect.volume_db = base_db
	if _attach(bus, effect): _amps.append({"effect": effect, "base": base_db, "depth": depth_db, "role": role})

## [param delta]为实际游戏帧秒数；[param active]只含已开始动作，[param occupied]控制最终撤回。
func advance(delta: float, active: bool, occupied: bool) -> void:
	_envelope = move_toward(_envelope, 1.0 if active else 0.0, delta / (0.06 if active else 0.35))
	_presence = move_toward(_presence, 1.0 if occupied else 0.0, delta / 0.35)
	for entry: Dictionary in _amps: # 固定最多四个增益器，不遍历场景和播放器池。
		var effect: AudioEffectAmplify = entry.effect # 本租约独占的增益资源。
		effect.volume_db = float(entry.base) * _presence + float(entry.depth) * _envelope
	_max_boss_peak = maxf(_max_boss_peak, _peak(boss_bus))

## 返回压低已经归零的状态；最后所有者离场还需等待基础衰减归零。
func can_release() -> bool:
	return _envelope <= 0.0 and _presence <= 0.0

## 返回实际总线仪表[param bus]的左右声道最大采样峰值，静默统一为-200dB。
func _peak(bus: StringName) -> float:
	var index: int = AudioServer.get_bus_index(bus) # 读取时重新定位，不误读移位后的别路。
	if index < 0: return -200.0
	var peak: float = -200.0 # 可序列化的静默下限，不输出负无穷。
	for channel: int in AudioServer.get_bus_channels(index): # 每个实际音频通道对。
		peak = maxf(peak, maxf(AudioServer.get_bus_peak_volume_left_db(index, channel), AudioServer.get_bus_peak_volume_right_db(index, channel)))
	return peak

## 只在验收请求时构建字典，不在每帧复制音频资源或效果链。
func snapshot() -> Dictionary:
	var duck: Dictionary = {"combat_base": 0.0, "distant_base": 0.0, "combat_extra": 0.0, "distant_extra": 0.0, "furnace": 0.0, "bgm": 0.0} # 只报告实际附着的增益器，不把跳过的公共路线算作已压低。
	for entry: Dictionary in _amps: # 已创建的有界效果集合。
		var role: StringName = entry.role # 普通声分别报告基础与技能衰减，侧链另列参数。
		if role in [&"combat", &"distant"]:
			duck[String(role) + "_base"] = float(entry.base) * _presence
			duck[String(role) + "_extra"] = float(entry.depth) * _envelope
		else: duck[role] = float(entry.depth) * _envelope
	if routes.get("combat") == routes.get("distant"):
		duck.distant_base = duck.combat_base; duck.distant_extra = duck.combat_extra
	return {"routes": {"original": original_routes.duplicate(), "assigned": routes.duplicate(), "current": {"combat": SoundManager.spatial_sfx_bus(SoundManager.SFXSpace.COMBAT), "distant": SoundManager.spatial_sfx_bus(SoundManager.SFXSpace.DISTANT)}, "leased": _leased, "boss": boss_bus, "furnace": _furnace_bus},
		"peak_db": {"boss": _peak(boss_bus), "sfx": _peak(&"SFX"), "master": _peak(&"Master"), "observed_max_boss": _max_boss_peak},
		"duck_db": duck, "sidechain": {"bus": boss_bus, "threshold_db": -12.0, "ratio": 3.0, "attack_us": 2000.0, "release_ms": 220.0},
		"restored": _envelope <= 0.0, "released": _released, "limiter_ceiling_db": -3.0, "meter": "Godot bus sample peak; not true peak"}

## 撤回自己的门面租约、效果和总线；其他环境或玩家设置保持原有身份。
func stop() -> void:
	if _released: return
	_released = true
	if _leased and _owner != null and is_instance_valid(_owner.get_ref()): SoundManager.clear_environment_routes(_owner.get_ref())
	for entry: Dictionary in _effects: # 删除时反查资源身份，不依赖效果原始位置。
		var index: int = AudioServer.get_bus_index(entry.bus) # 外部已删总线时安全跳过。
		if index < 0: continue
		for effect_index: int in range(AudioServer.get_bus_effect_count(index) - 1, -1, -1): # 逆序只移除自己的同一资源。
			if AudioServer.get_bus_effect(index, effect_index) == entry.effect: AudioServer.remove_bus_effect(index, effect_index)
	for bus: StringName in _created: # 各路都只发送SFX，删除顺序不形成悬挂发送链。
		var index: int = AudioServer.get_bus_index(bus) # 每次删除后其它总线索引可能变化。
		if index >= 0: AudioServer.remove_bus(index)
	_amps.clear(); _effects.clear(); _created.clear(); _owner = null; _leased = false
	_envelope = 0.0; _presence = 0.0
