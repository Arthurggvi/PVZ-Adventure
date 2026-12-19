## 莫伊的周期斩击。锁定最靠屋子的在盘敌人，用其真实格确定短切位置。
extends RefCounted

## 本场的实格和原生镰刀受击入口。
const ReaperArea = preload("res://scripts/adventure/skills/unemployed_reaper_area.gd")
## 战场临时效果层的资格。
const Hit = preload("res://scripts/adventure/skills/unemployed_reaper_hit.gd")
## 与主动共享图集和短刀表现。
const Art = preload("res://scripts/adventure/skills/unemployed_reaper_field_art.gd")
## 短刀自己的接触声。锁定目标却未扣损时降低增益。
const Cues = preload("res://scripts/adventure/skills/unemployed_reaper_cues.gd")

## 一次短斩的余光。只持有当前落点，不依赖被攻击单位。
class CleaveVisual extends Node2D:
	## 短刀的实秒寿命。
	const LIFETIME: float = 0.76

	## 同一棋盘的三格世界投影。
	var _bounds: Rect2
	## 原战局变更后立即清走余光。
	var _battle: RepeaterShotContext
	## 有真实血池损失时才播放完整重量的短刀声。
	var _landed: bool
	## 与主动共用的图集。
	var _atlas: Texture2D
	## 当前战局为外卖骑手时使用送达标识。
	var _courier: Script
	## 演出已经过的实际秒。
	var _age: float = 0.0

	## 为 [param battle] 当前落点 [param bounds] 建立独立余光，[param landed] 表示真实伤害，[param courier] 选择送达动效。
	func _init(battle: RepeaterShotContext, bounds: Rect2, landed: bool, courier: bool = false) -> void:
		_battle = battle
		_bounds = bounds
		_landed = landed
		if courier:
			_courier = load("res://scripts/adventure/skills/city_life/moi_route.gd")

	## 用短时间轴控制一张图集，无额外碰撞节点。
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE
		global_transform = Transform2D.IDENTITY
		if _courier != null:
			texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		else:
			_atlas = Art.prepare(self)
		TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
		Cues.play(self, Cues.Cue.CLEAVE, 0.0 if _landed else -6.0)
		var timeline: Tween = create_tween().set_ignore_time_scale(true) # 被动即时命中，短尾光使用实际秒。
		timeline.tween_method(_advance, 0.0, LIFETIME, LIFETIME)
		timeline.finished.connect(queue_free)

	## [param elapsed] 更新余光相位并检查战斗边界。
	func _advance(elapsed: float) -> void:
		_retire_if_inactive()
		if not is_queued_for_deletion():
			_age = elapsed
			queue_redraw()

	## 绘制一次竖向短刀，不用每格建立渲染实例。
	func _draw() -> void:
		if _courier != null:
			_courier.cleave(self, _bounds, _age, _landed)
		elif _atlas != null:
			Art.draw_cleave(self, _atlas, _bounds, _age)

	## 失去原战局立即回收。
	func _retire_if_inactive() -> void:
		if not _battle.is_active():
			hide()
			queue_free()

## 在 [param context] 锁定合法敌人并切割实格，[param damage] 为基础伤害。
## 空场没有斩击或声音；返回是否有真实血池损失。
static func apply(context: CharacterSkillContext, damage: int) -> bool:
	var host: Node2D = Hit.visual_host(context) # 周期被动只受战斗阶段限制。
	if host == null:
		return false
	var battle: RepeaterShotContext = context.state_source() # 确保余光与被动遵守同一关卡阶段。
	if battle == null:
		return false
	var targets: Array[Character000Base] = context.hostile_targets() # 锁定与结算使用同一份正式敌人名单。
	var cells: Array[PlantCell] = ReaperArea.lock_vertical(context, targets) # 一列最多三个真实格。
	var bounds: Rect2 = BoardQueries.bounds(cells) # 刀光用实际三格的世界投影。
	if not bounds.has_area():
		return false
	var landed: bool = ReaperArea.strike_cells(context, battle, cells, targets, damage) # 同一帧兑现伤害并选择短刀的声音强度。
	if battle.is_active() and is_instance_valid(host) and not host.is_queued_for_deletion():
		host.add_child(CleaveVisual.new(battle, bounds, landed, context.outfit_id() == EquipmentCatalog.MOI_COURIER))
	return landed
