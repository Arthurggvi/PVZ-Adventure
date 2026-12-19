## 原生PAM素材的转职反馈，不生成粒子节点、不分配逐弹材质。
extends RefCounted

const Rules = preload("res://scripts/adventure/research/dandelion_promotion_rules.gd") ## 冻结规则类型。

## 连发反馈长度，单位为动作秒。
const DURATION: float = 0.20
## 剩余回弹时钟；普通无连发植株始终为零。
var _left: float = 0.0
## 首发采用原生起手，后续子轮轻微增强后坐。
var _strength: float = 0.0

## [param art] 为原PAM根节点；[param later] 表明是否为后续连发。
func kick(art: Node2D, later: bool) -> void:
	_left = DURATION
	_strength = 1.0 if later else 0.55
	_pose(art)

## 用 [param seconds] 个动作秒更新 [param art]，闲置不写变换。
func advance(art: Node2D, seconds: float) -> void:
	if _left <= 0.0:
		return
	_left = maxf(0.0, _left-seconds)
	_pose(art)

## 吹散打断连发时清除附加动作，不影响原始动画轨道。
func reset(art: Node2D) -> void:
	_left = 0.0
	_pose(art)

## [param art] 的PAM根节点为单位变换，原骨架保持独立。
func _pose(art: Node2D) -> void:
	var remaining: float = _left/DURATION # 单次快后坐、缓回弹。
	var pulse: float = remaining*remaining*_strength # 快速衰减，不积累偏移。
	art.rotation = -0.065*pulse
	art.scale = Vector2(1.0-0.055*pulse,1.0+0.035*pulse)

## [param art] 与 [param burst] 使用同一原图集；[param rules] 只读，[param child] 标识半伤子弹。
static func style_seed(art: Node2D, burst: Node2D, rules: Rules, child: bool) -> void:
	var tint := Color.WHITE # 未转职时保持原素材色彩。
	if rules.all_lanes:
		tint = tint.lerp(Color(0.56,0.94,1.0),0.50)
	if rules.burn:
		tint = tint.lerp(Color(1.0,0.68,0.31),0.66)
	if rules.stun:
		tint = tint.lerp(Color(0.76,0.60,1.0),0.68)
	if child:
		art.scale *= 0.80
		tint = tint.lerp(Color(1.0,0.92,0.68),0.32)
	art.modulate *= tint
	burst.modulate *= tint.lerp(Color.WHITE,0.22)
	if rules.wide:
		burst.scale *= 1.55 # 原爆裂素材扩展表现，减少大量齐射时的白屏叠加。
		burst.modulate.a *= 0.84

## [param cell] 与爆炸共用扣血前冻结的实际命中地块。
## [param rules] 仅在大量转职弹中启用短时视觉合并；表现账本不影响伤害、控制和分裂。
static func allow_impact(rules: Rules, shot: RepeaterShotContext, cell: PlantCell) -> bool:
	if not rules.wide and not rules.split and rules.contacts == 1 and rules.volleys == 1:
		return true # 原版普通攻击保持逐颗爆裂。
	if shot == null or not shot.is_active():
		return true
	if not is_instance_valid(cell) or not shot.board.contains_cell(cell):
		return true
	var host: Node2D = shot.game.bullets # 每张战场独享有限格数的表现账本。
	var ledger: Dictionary = host.get_meta(&"_dandelion_impact_frames", {}) # 不创建新节点或定时器。
	var key: StringName = cell.cell_id # 稀疏地图使用稳定格子身份。
	var frame: int = Engine.get_physics_frames() # 固定物理帧避免帧率差异。
	if frame < int(ledger.get(key, -1)):
		return false
	ledger[key] = frame + ceili(Engine.physics_ticks_per_second*0.12)
	host.set_meta(&"_dandelion_impact_frames", ledger)
	return true
