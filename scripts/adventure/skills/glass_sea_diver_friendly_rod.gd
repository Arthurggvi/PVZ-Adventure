## 可啃食的友方灯条受击代理。原明灯灯条仅承担完整原生演出，友方生命与碰撞只在此节点结算。
extends FriendlyBattleBarrier
class_name GlassSeaDiverFriendlyRod

## 原生灯条场景按展示模式运行，不登记敌方设施、不参与敌方索敌。
const ROD_SCENE: PackedScene = preload("res://scenes/character/zombie_boss/ming_lantern_rod.tscn")
## 到期或被击杀后只通知一次，同一时刻关闭碰撞。
signal detonated(cell: PlantCell, point: Vector2)
## 向宿主转发原生接触帧，用于声音。
signal planted(rod: MingLanternRod)
## 此次灯条所在的实际种植格，不占植物槽。
var cell: PlantCell
## 原阶段战局边界。
var _battle: RepeaterShotContext
## 本次展示使用的灯条场景，皮肤仅覆盖绘制，生命周期和引信仍为明灯原生逻辑。
var rod_scene: PackedScene = ROD_SCENE
## 保留完整下落、接地及引信的展示实例。
var rod: MingLanternRod
## 原生降落姿态的倾斜方向。
var _axis: Vector2
## 是否已开始实际承伤。
var _planted: bool = false

## 在入树前绑定 [param battle]、[param target_cell]、[param health] 与 [param axis]。
func prepare(battle: RepeaterShotContext, target_cell: PlantCell, health: int, axis: Vector2) -> void:
	_battle = battle
	cell = target_cell
	lane = cell.combat_lane
	_axis = axis
	var hp: HpComponent = get_node("HpComponent") as HpComponent # 仅设置本友方代理的真实血池。
	hp.set_spawn_max_health(health)

## 复用原生命及检测组件；展示节点不产生第二个可攻击目标。
func _ready() -> void:
	super()
	_sync_position()
	hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	hp_component.change_display_HP_label(false)
	rod = rod_scene.instantiate() as MingLanternRod
	rod.character_init_type = Character000Base.E_CharacterInitType.IsShow
	rod.address = cell.row_col
	rod.lane = lane
	rod.flight_axis = _axis
	rod.fuse_seconds = MingLanternRod.FUSE_TIME
	rod.landed.connect(_on_landed)
	rod.burst.connect(_on_fuse)
	add_child(rod)
	add_to_group(GROUP)

## [param zombie] 只允许本攻击行的正常地面敌人；继承原屏障迎敌方向及受击门禁。
func can_intercept(zombie: Zombie000Base) -> bool:
	return _planted and zombie.lane == lane and super(zombie)

## 更新移动平台上的同一真实地块，保持表现及受击框同位。
func _sync_position() -> void:
	var rect: Rect2 = cell.get_global_rect() # 原明灯的落点位于格底稍上。
	global_position = Vector2(rect.get_center().x, rect.end.y - 10.0)
	lane = cell.combat_lane

## [param _delta] 不另建引信；原生展示灯条的10秒计时为唯一引爆时钟。
func _process(_delta: float) -> void:
	if not _battle.is_active() or not CharacterSkillTargetQuery.is_live_grid_cell(_battle.board, cell):
		queue_free()
		return
	_sync_position()

## 原生 [param visual] 着地时，才开放真实受击框并开始可啃食期。
func _on_landed(visual: MingLanternRod) -> void:
	if not _battle.is_active() or is_death:
		return
	_planted = true
	hurt_box_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
	hp_component.change_display_HP_label(Global.config_service.display_zombie_HP_label)
	planted.emit(visual)

## 原生灯条引信结束时只走一次真实死亡入口。
func _on_fuse(_visual: MingLanternRod) -> void:
	character_death()

## 被啃死和计时结束共用同一个爆炸事务；场景销毁不触发攻击。
func character_death() -> void:
	if is_death:
		return
	remove_from_group(GROUP)
	hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	var point: Vector2 = to_global(MingLanternRod.CONTACT) # 真实灯尖水线与原爆炸中心一致。
	super.character_death()
	if _planted and _battle.is_active() and CharacterSkillTargetQuery.is_live_grid_cell(_battle.board, cell):
		detonated.emit(cell, point)
	queue_free()
