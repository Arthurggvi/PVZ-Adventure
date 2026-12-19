## 单盆浇水和采收的有限动作。短效使用同一盆内坐标，动画结束即释放。
extends Node3D

## 共享绘制资源随场景释放，道具实例只属于本次动作。
const Props = preload("res://scripts/home/planting/home_crop_action_props.gd")
## 由土面向前偏移，水花在常用视角能露出厚唇内侧。
const SPLASH_CENTER := Vector3(.059, .010, .128)
## 起手、倾倒、落水及收回的完整时长，单位秒。
const WATER_TIME := 1.32
## 从植株收势到钱币或卡片落幕，单位秒。
const HARVEST_TIME := .94
## 壶身开始倾斜，随动效播放壶柄接触。
const HANDLE_TIP_PHASE := .134
## 水流初次离开喷头，随后连续落在盆中。
const FIRST_DROP_PHASE := .265
## 金盏花第一枚硬币弹出的时刻；录制的三声金属响沿用各枚的间距。
const FIRST_COIN_PHASE := .194
## 提株开始的时刻，用于对齐松土和茎叶的拟音。
const ROOT_PULL_PHASE := .12
## 卡片开始翻出的时刻，用于对齐纸面翻转声。
const CARD_FLIP_PHASE := .329

## 同一物件生命周期内只持续一段 Tween。
var _motion: Tween
## 当前真实植株的土面枢轴。
var _crop: Node3D
## 可选的真实土层，一次作物采收结束时退入花盆。
var _soil: MeshInstance3D
## 用米制土面高度复位植株。
var _crop_rest := Vector3.ZERO
## 壶身在其自身轴心旋转；喷头沿模型顶点位置出水。
var _can: Node3D
## 同一时间轴上的主水流和低矮溅点。
var _drops: Array[MeshInstance3D] = []
## 土层表面按流速依次扩散的细环。
var _rings: Array[MeshInstance3D] = []
## 三枚实厚钱币的独立翻转枢轴。
var _coins: Array[Node3D] = []
## 从原植株抬起位置翻出的收获卡。
var _card: Node3D


## 在 [param crop] 的实际枢轴旁装配水壶和水花，开始一次完整浇水。
func water(crop: Node3D) -> void:
	_crop = crop
	_crop_rest = crop.position
	_can = Props.watering_can(self)
	for index: int in 23: # 前十五颗是交错的流，余下八颗向外溅开。
		_drops.append(Props.water_drop(self, StringName("Water%d" % index)))
	for crest: int in 3: # 让视线先读落点，再读层层晕开的水纹。
		_rings.append(Props.water_ripple(self))
	_sample_water(0.)
	_motion = create_tween()
	_motion.tween_method(_sample_water, 0., 1., WATER_TIME)
	_motion.parallel().tween_callback(SoundManager.play_other_SFX.bind(&"home_can_handle")).set_delay(WATER_TIME * HANDLE_TIP_PHASE)
	_motion.parallel().tween_callback(SoundManager.play_other_SFX.bind(&"home_watering")).set_delay(WATER_TIME * FIRST_DROP_PHASE)
	_motion.tween_callback(queue_free)


## 园丁手持水壶时只在 [param landing] 播放落在土面上的涟漪与水声。
## [param crop] 为可选的活作物茎基，会随首股水压轻弯后复位；空盆和装饰盆栽没有种植事务。
func receive_water(landing: Vector3, crop: Node3D = null) -> void:
	_crop = crop
	for index: int in 3: # 三圈水纹错开扩散，整个动作归本盆所有。
		_rings.append(Props.water_ripple(self))
	_sample_landing(0.0, landing)
	SoundManager.play_other_SFX(&"home_watering")
	_motion = create_tween()
	_motion.tween_method(_sample_landing.bind(landing), 0.0, 1.0, .72)
	_motion.tween_callback(queue_free)


## 按 [param phase] 在局部落水点 [param landing] 扩散；水束本身随园丁手中的实际壶嘴移动。
func _sample_landing(phase: float, landing: Vector3) -> void:
	for index: int in _rings.size(): # 后两个波峰在最初一道波纹之后起圈。
		var ring := _rings[index] # 每圈共用实际浇水效果的薄环网格。
		var progress := (phase - index * .17) / .65 # 以各自的起始时刻算扩张范围。
		ring.visible = progress >= 0.0 and progress < 1.0
		if ring.visible:
			var size := lerpf(.022, .145, progress) # 米制直径小于最窄的盆面。
			ring.position = landing + Vector3.UP * .006
			ring.scale = Vector3(size, .012 * (1.0 - progress), size)
	if is_instance_valid(_crop):
		var response := sin(phase * TAU * 1.08) * pow(1.0 - phase, 1.65) # 初次落水压叶，尾段恢复。
		_crop.rotation.z = -.16 * response


## [param crop] 是实际植株，[param soil] 是同盆真实泥土。
## [param perennial] 保留植株并弹币；一次作物显示带 [param art] 的收获卡并移除整个盆栽外观。
func harvest(crop: Node3D, soil: MeshInstance3D, perennial: bool, art: Texture2D) -> void:
	_crop = crop
	_soil = soil
	_crop_rest = crop.position
	_motion = create_tween()
	if perennial:
		for index: int in 3: # 三枚钱币拥有不同出射点和角速度。
			_coins.append(Props.coin(self, index))
		_sample_coins(0.)
		_motion.tween_method(_sample_coins, 0., 1., HARVEST_TIME)
		_motion.parallel().tween_callback(SoundManager.play_other_SFX.bind(&"home_harvest_coins")).set_delay(HARVEST_TIME * FIRST_COIN_PHASE)
		_motion.tween_callback(queue_free)
	else:
		_card = Props.harvest_card(self, art)
		for index: int in 10: # 植株提离时，从根部飞出几粒低矮土屑。
			_drops.append(Props.loose_soil(self, index))
		_sample_card(0.)
		_motion.tween_method(_sample_card, 0., 1., HARVEST_TIME)
		_motion.parallel().tween_callback(SoundManager.play_other_SFX.bind(&"home_harvest_pull")).set_delay(HARVEST_TIME * ROOT_PULL_PHASE)
		_motion.parallel().tween_callback(SoundManager.play_other_SFX.bind(&"home_harvest_card")).set_delay(HARVEST_TIME * CARD_FLIP_PHASE)
		_motion.tween_callback(_finish_single)


## 替换动作前停掉时序并立即退场。植株复位由其视觉所有者统一执行。
func cancel() -> void:
	if _motion != null:
		_motion.kill()
	hide()
	queue_free()


## [param phase] 为归一化 Pour 时间。按水滴各自的出生时间取喷头位置，使收壶不会拉走在途水滴。
func _sample_water(phase: float) -> void:
	_can.transform = _can_pose(phase)
	for index: int in 15: # 两列交错的水线有不同落点。
		var birth := FIRST_DROP_PHASE + float(index) * .0242 # 水从喷口依次落出。
		var falling := (phase - birth) / .218 # 以持续时间归一化求单粒轨迹。
		var drop := _drops[index] # 该水滴只在本段可见。
		drop.visible = falling > 0. and falling < 1.
		if not drop.visible:
			continue
		var offset := float(index % 3 - 1) # 给喷孔的三个出水方向分配窄间距。
		var origin := _can_pose(birth) * (Props.POUR_TIP + Vector3(0., 0., offset * .014)) # 壶身位置与倾角来自该水滴出发帧。
		var landing := SPLASH_CENTER + Vector3(offset * .024, 0., offset * .025) # 水股汇入盆内同一区域。
		var curve := maxf(0., sin(falling * PI)) # 水滴在小弧线中逐粒下落。
		drop.position = origin.lerp(landing, falling) + Vector3(curve * .034, curve * .046, 0.)
		var tangent := landing - origin + Vector3(.034, .046, 0.) * (PI * cos(falling * PI)) # 细长水滴的正轴沿轨迹转动。
		var width := .013 * lerpf(.82, 1.10, curve) # 入盆前收窄，水线不会显得像光杆。
		drop.basis = Basis(Quaternion(Vector3.UP, tangent.normalized())).scaled_local(Vector3(width, .068 + .039 * falling, width))
	for index: int in 8: # 土面向前、向两侧喷出两簇飞散小水滴。
		var progress := (phase - .441 - float(index % 2) * .125) / .236 # 第二团回声出现在落土最密的时候。
		var drop := _drops[index + 15] # 已离开主水流的低矮溅点。
		drop.visible = progress > 0. and progress < 1.
		if not drop.visible:
			continue
		var angle := .43 + float(index) * 2.40 # 黄金角分散落点，避免画成一样大小的圆圈。
		var travel := .060 + float(index % 3) * .025 # 大水珠略重，走更短的路径。
		var arc := sin(progress * PI) # 飞溅回到土面前有短暂升高。
		drop.position = SPLASH_CENTER + Vector3(cos(angle) * travel * progress, arc * (.067 + .011 * float(index % 3)), sin(angle) * travel * progress)
		drop.scale = Vector3(.019, .035, .019) * (1. - .63 * progress)
	for index: int in _rings.size(): # 土面光环从落点向外扩散并缩细。
		var ring := _rings[index] # 只在各自波峰期间出现。
		var progress := (phase - .446 - float(index) * .105) / .264 # 每个圆环越晚出现越慢。
		ring.visible = progress > 0. and progress < 1.
		if not ring.visible:
			continue
		var spread := lerpf(.031, .166, progress) # 整个环的米制直径，保持在盆内。
		ring.position = SPLASH_CENTER + Vector3(0., .008 - .003 * float(index), 0.)
		ring.scale = Vector3(spread, .12 * (1. - progress), spread)
	var damp := smoothstep(.30, .52, phase) * (1. - smoothstep(.52, .73, phase)) # 水滴首次触到叶片后压向一侧。
	var rebound := clampf((phase - .58) / .42, 0., 1.) # 收壶前让茎叶弹回原位。
	_crop.rotation.z = -.19 * damp + .14 * sin(TAU * rebound * 1.24) * (1. - rebound)


## 采样 [param phase] 的起手、倾倒和收壶姿态。两个短量程均相对花盆。
static func _can_pose(phase: float) -> Transform3D:
	var enter := smoothstep(0., .233, phase) # 从盆的左后方抬起至倾倒位置。
	var pour := smoothstep(HANDLE_TIP_PHASE, .334, phase) * (1. - smoothstep(.674, .851, phase)) # 向盆中心倾斜并短暂停留。
	var exit := smoothstep(.791, 1., phase) # 关流水滴仍按原先出水点落下。
	var place := Vector3(-.624, .452, .166).lerp(Vector3(-.320, .551, .161), enter) + Vector3(-.272, .086, -.041) * exit # 壶体位置留出喷口。
	var attitude := Vector3(-.12 * (1. - enter), .18, .29 * (1. - enter) - .82 * pour + .17 * exit) # 主要倾倒绕壶体横向平面。
	var weight := smoothstep(0., .16, phase) * (1. - smoothstep(.847, 1., phase)) # 入场长大，离场缩回。
	return Transform3D(Basis.from_euler(attitude).scaled_local(Vector3.ONE * maxf(.001, weight)), place)


## [param phase] 推进一次金盏花采收。压茎后立即回弹并弹出三枚翻动的钱币。
func _sample_coins(phase: float) -> void:
	var bow := smoothstep(.015, .217, phase) * (1. - smoothstep(.217, .408, phase)) # 压低真实花冠，蓄势后释放。
	var bounce := clampf((phase - .222) / .778, 0., 1.) # 回弹波幅随时间衰减。
	_crop.rotation.z = -.25 * bow + .26 * sin(bounce * TAU * 1.65) * pow(1. - bounce, 2.)
	_crop.scale.y = 1. - .073 * bow
	for index: int in _coins.size(): # 三条出射弧以不同角度掠过花冠。
		var coin := _coins[index] # 同一硬币模型，单独决定位置和翻转。
		var age := (phase - FIRST_COIN_PHASE - float(index) * .054) / .70 # 外侧币稍晚到达。
		coin.visible = age > 0. and age < 1.
		if not coin.visible:
			continue
		var spread := float(index - 1) # 把中间一枚留在植株上方，其余朝两侧弹开。
		var travel := 1. - pow(1. - age, 2.) # 钱币升起后慢一些经过识别位置。
		coin.position = Vector3(spread * (.039 + .290 * travel), .471 + .26 * travel + .22 * sin(travel * PI), .109 + index * .055 + .16 * travel)
		coin.rotation = Vector3(.60 + age * TAU * 1.17 + index, spread * .32 + age * 1.4, spread * .47 + age * 1.14)
		var shrink := smoothstep(0., .15, age) * (1. - smoothstep(.78, 1., age)) # 弧线末端收光，避免突然硬切。
		coin.scale = Vector3.ONE * shrink


## [param phase] 推进一次作物的提株、根部溅土、成卡和退回空盆。
func _sample_card(phase: float) -> void:
	var brace := smoothstep(0., .16, phase) * (1. - smoothstep(.16, .37, phase)) # 提株前向下短压，拉起后恢复。
	var pull := smoothstep(ROOT_PULL_PHASE, .54, phase) # 米制垂直提起的主动作。
	var change := smoothstep(.38, .72, phase) # 卡面接管时植株缩入画面中心。
	_crop.position = _crop_rest + Vector3(.10 * pull, .438 * pull - .021 * brace, .074 * pull)
	_crop.rotation = Vector3(-.15 * pull, .19 * pull, -.13 * brace + .27 * pull)
	_crop.scale = Vector3.ONE * ((1. - change) * (1. + .085 * pull) + .06 * change)
	_crop.visible = phase < .73
	for index: int in _drops.size(): # 小土粒先越过盆沿再落到盘面下。
		var crumb := _drops[index] # 单颗泥土的大小和旋转各不相同。
		var age := (phase - .158 - float(index % 4) * .021) / .495 # 提株后前几帧连续洒落。
		crumb.visible = age > 0. and age < 1.
		if not crumb.visible:
			continue
		var angle := float(index) * 2.40 # 沿不等距方向扇出。
		var travel := (.084 + .036 * float(index % 4)) * age # 横向尽量留在陶盆和托盘范围内。
		crumb.position = Vector3(cos(angle) * travel, .019 + (.182 + .031 * float(index % 3)) * sin(age * PI) - .075 * age, sin(angle) * travel)
		crumb.rotation = Vector3(age * 8., angle, age * 3.)
		crumb.scale = Vector3(.032, .023, .026) * ((1. - age * .76) * (1. + .20 * float(index % 3)))
	var card_phase := smoothstep(CARD_FLIP_PHASE, .64, phase) # 接住抬起的植株并翻出正面。
	var departure := smoothstep(.735, 1., phase) # 让卡先停顿一瞬再离开镜头。
	_card.visible = phase > CARD_FLIP_PHASE and phase < 1.
	_card.position = Vector3(.101, .438, .200).lerp(Vector3(.221, .789, .236), card_phase) + Vector3(.046, .119, .086) * departure
	_card.rotation = Vector3(-.20 - .20 * card_phase, -2.55 + 2.19 * card_phase, -.24 + .18 * card_phase)
	var card_scale := card_phase * (1. + .12 * sin(card_phase * PI)) * (1. - departure) # 实体卡的世界尺度在最后降至零。
	_card.scale = Vector3.ONE * maxf(.001, card_scale)
	_soil.position.y = -.094 * smoothstep(.674, .94, phase)
	_soil.visible = phase < .936


## 一次作物本体和泥土已经一起退场，延迟到当前 Tween 回调完成后释放盆内子树。
func _finish_single() -> void:
	get_parent().queue_free()
