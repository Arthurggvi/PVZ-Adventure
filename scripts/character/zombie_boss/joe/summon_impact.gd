## 召唤真实脚点的白热接触池、双层压力前沿和金属碎屑；固定形状在准备时计算。
extends RefCounted
## 沿用已有无纹理三角形批，保持单次前景提交。
const Geometry = preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
## 宽银蓝雾光，不以高饱和青色替代原白光体积。
const BLUE: Color = Color(0.35, 0.65, 1.0)
## 原落地当帧的银白热芯。
const WHITE: Color = Color(0.90, 0.98, 1.0)
## 原接地环保留44段，不降低细分。
const SEGMENTS: int = 44
## 原固定34颗碎屑全部保留。
const PARTICLES: int = 34
## 同一椭圆环的单位方向，末点与首点连续。
var _ring: PackedVector2Array = PackedVector2Array()
## 每路环段明暗，不在持续帧重新求哈希。
var _variations: Array[PackedFloat32Array] = []
## 每路碎屑的横速、纵速、初始抬升与亮度种子。
var _debris: Array[PackedFloat32Array] = []
## 每路七团云气的透视方向及尺寸。
var _puffs: Array[PackedVector3Array] = []

## 为[param count]条原生道路准备同型确定性细节，不创建纹理或粒子节点。
func prepare(count: int) -> void:
	clear(); _ring.resize(SEGMENTS + 1)
	for step: int in range(SEGMENTS + 1): # 原44段闭合轮廓的静态方向。
		var angle: float = TAU * float(step) / float(SEGMENTS) # 当前环段方位。
		_ring[step] = Vector2(cos(angle), sin(angle) * 0.20)
	for lane: int in count: # 每路保留各自原确定性种子。
		var variation: PackedFloat32Array = PackedFloat32Array() # 原环段亮度表。
		var debris: PackedFloat32Array = PackedFloat32Array() # 每颗四浮点的原抛物线参数。
		var puffs: PackedVector3Array = PackedVector3Array() # 七团原接地云气参数。
		variation.resize(SEGMENTS); debris.resize(PARTICLES * 4); puffs.resize(7)
		for step: int in SEGMENTS: variation[step] = 0.63 + _hash(float(step * 19 + lane * 71)) * 0.57 # 非等亮轮廓。
		for index: int in PARTICLES: # 保留34颗，不用降低密度缩短CPU开销。
			var random: float = _hash(float(index * 31 + lane * 113)) # 原碎屑种子。
			var phase: float = float(index) * 2.399 + float(lane) * 1.73 # 原不等距方向。
			var speed: float = 92.0 + random * 216.0 # 原横向速率。
			debris[index * 4] = cos(phase) * speed
			debris[index * 4 + 1] = sin(phase) * speed * 0.18
			debris[index * 4 + 2] = 68.0 + _hash(float(index * 57 + lane * 29)) * 138.0
			debris[index * 4 + 3] = random
		for puff: int in 7: # 固定云团方位与大小只在准备阶段求三角函数。
			var angle: float = TAU * float(puff) / 7.0 + float(lane) * 0.53 # 原错列云气方位。
			puffs[puff] = Vector3(cos(angle), sin(angle) * 0.20, 0.7 + _hash(float(puff + lane * 29)) * 0.7)
		_variations.append(variation); _debris.append(debris); _puffs.append(puffs)

## [param batch]为已有前景批次，[param point]为真实脚点，[param age]为原落地后的秒数。
## [param lane]选择本路缓存，[param unit]只取290世界特效倍率，不随270本体缩小。
func draw(batch: Geometry, point: Vector2, age: float, lane: int, unit: float) -> void:
	if lane >= _debris.size() or age < 0.0 or age >= 1.15: return
	var flash: float = exp(-age * 12.0) # 原短接触闪光，不延长致白阶段。
	var recoil: float = (1.0 - exp(-age * 70.0)) * exp(-age * 7.5) # 落地后卷起的体积回流。
	var fade: float = pow(maxf(0.0, 1.0 - age / 1.15), 2.0) # 原碎屑和压力寿命。
	var radius: float = (37.0 + age * 285.0) * unit # 原桥面横向传播速度。
	batch.glow(point - Vector2(0.0, 5.0) * unit, Vector2(292.0, 88.0) * unit, BLUE, flash * 1.25 + recoil * 0.42) # 同一外散射稍抬离桥面，包络及混合比例不变。
	batch.glow(point - Vector2(0.0, 8.0) * unit, Vector2(178.0, 66.0) * unit, Color(0.65, 0.85, 1.0), flash * 1.45) # 将薄横光的部分能量改成接触体积。
	batch.glow(point - Vector2(0.0, 7.0) * unit, Vector2(148.0, 40.0) * unit, WHITE, flash * 2.15) # 保留原峰值与衰减，白热核形成有面积的足底接触。
	batch.glow(point, Vector2(228.0, 13.0) * unit, WHITE, flash * 0.48) # 仍保留横向glare层，弱化细白条对落地的支配。
	batch.glow(point - Vector2(0.0, 34.0) * unit, Vector2(118.0, 104.0) * unit, BLUE, flash * 0.50 + recoil * 0.88) # 同一蓝雾前景层只裹脚及下腿，不均匀照白全身。
	batch.glow(point + Vector2(0.0, 7.0) * unit, Vector2(radius * 1.18, radius * 0.27), BLUE, fade * 0.25)
	for layer: int in 2: # 主前沿与随后卷起的厚气浪，不把接触表现缩成单根椭圆线。
		var lag: float = float(layer) * 0.075 # 同次冲击的气浪传播延迟，不另发落地事件。
		if age < lag: continue
		var wave_radius: float = radius if layer == 0 else (37.0 + (age - lag) * 285.0) * unit * 0.86 # 真实同心压力尾层。
		var opacity: float = fade * (1.0 if layer == 0 else 0.42) # 后层更宽更暗，保留方向层次。
		for step: int in SEGMENTS: # 两层均保留原44段精度。
			var a: Vector2 = point + _ring[step] * wave_radius # 当前前沿起点。
			var b: Vector2 = point + _ring[step + 1] * wave_radius # 共端点连续轮廓。
			var variation: float = _variations[lane][step] # 原明暗错落。
			batch.ribbon(a, b, (11.6 + layer * 4.0) * unit * fade, 8.4 * unit * fade, Color(BLUE, opacity * variation * 0.27)) # 原两层前沿保留，向有厚度的冷蓝气浪重新分配。
			batch.ribbon(a, b, 1.25 * unit * fade, 0.65 * unit * fade, Color(WHITE, opacity * variation * 0.38)) # 白边仍在，但不能盖过雾核形成线框。
	for puff: Vector3 in _puffs[lane]: # 仍是原七团雾，变宽变高后在前景包住脚与下腿。
		var lift: float = (18.0 + age * 23.0 + (1.0 - absf(puff.x)) * 20.0) * unit # 中间云团略高，外侧仍接住桥面压力前沿。
		var center: Vector2 = point + Vector2(puff.x, puff.y) * radius * 0.72 - Vector2(0.0, lift) # 原横向速度、错列方位与上升速率均保留。
		batch.glow(center, Vector2(82.0, 56.0) * unit * puff.z, BLUE, recoil * 0.46) # 沿原回流包络增厚局部雾，不新增粒子、层数或时间峰。
	for index: int in PARTICLES: # 相同数量、寿命和重力，改为复用准备好的初速度。
		var offset: int = index * 4 # 本颗在固定四浮点表中的起点。
		var horizontal: float = _debris[lane][offset] # 原横向初速度。
		var vertical: float = _debris[lane][offset + 1] - _debris[lane][offset + 2] # 原透视纵速减去抬升。
		var random: float = _debris[lane][offset + 3] # 原尾迹长度种子。
		var head: Vector2 = point + Vector2(horizontal * age, vertical * age + 235.0 * age * age) * unit # 原重力抛物线。
		var velocity: Vector2 = Vector2(horizontal, vertical + 470.0 * age) # 同一曲线瞬时速度。
		var tail: Vector2 = head - velocity.normalized() * (7.0 + random * 12.0) * unit * fade # 保留原有方向拖尾。
		var tint: Color = Color(1.0, 0.65, 0.25) if index % 5 == 0 else BLUE # 原稀疏暖金属碎屑。
		batch.ribbon(tail, head, 2.2 * unit, 0.35 * unit, Color(tint, fade * 0.26))
		batch.ribbon(tail, head, 0.45 * unit, 0.95 * unit, Color(WHITE if index % 5 != 0 else tint, fade * 0.90))

## 归还本次有限缓存，不留下跨场景粒子或静态资源。
func clear() -> void:
	_ring = PackedVector2Array(); _variations.clear(); _debris.clear(); _puffs.clear()

## [param value]映射零至一，沿用原种子函数，不改变游戏随机状态。
static func _hash(value: float) -> float:
	return fposmod(sin(value * 12.9898 + 7.13) * 43758.5453, 1.0)
