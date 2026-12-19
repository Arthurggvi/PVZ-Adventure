## 丑小狸。场上始终只有一个能被击中的实体。台上节目、两路导播和退场都跟着这一份生命值。
extends ZB000Base

## 台下换片机。
const Player := preload("res://scripts/character/zombie_boss/carnival/ringside.gd")
## 原生身体承接伤害闪光，舞台只控制这棵子树。
@onready var act: Player = $Body/Diva
## 负责任务的现役战场，图鉴没有。
var arena: MainGameManager
## 只在本关由导播接管的独角戏，离场后不可继续调用。
var show: Node
## 台口移交前只播放电影，保留正式登记、血条与索敌。
var on_air := false
## 伤害使生命首次越过半血，等这次伤害栈退出再抢切镜头。
var tripped := false
## 已完成半血过场的实际动作表；读档不会重放。
var furious := false
## 召唤或独立展示在没有音乐同步时的踏步拍数。
var _count := 0.0
## 不能叠乘两次的易伤区间。常态保留原生遭遇倍率。
var _open := false
## 血量归零之后的退场只触发一次。
var _leaving := false

## 正式出场时保留原生血量信号和能力许可。屏幕上的台词只走独立的 CV 声道。
func _ready() -> void:
	is_can_death_language = false
	super()
	if character_init_type!=E_CharacterInitType.IsNorm:
		return
	if is_instance_valid(Global.main_game) and Global.main_game.is_ancestor_of(self):
		arena = Global.main_game

## [param manager] 以实景最右格的脚点为准。[param spawn_lane] 未指定时落在中路。
func get_default_boss_spawn_position(manager: ZombieManager, spawn_lane: int = -1) -> Vector2:
	var spot := super(manager,spawn_lane) # 不规则战场没有格子时仍使用默认行。
	if manager.all_zombie_rows.is_empty() or manager.main_game.board==null:
		return spot
	var row := spawn_lane if spawn_lane>=0 else floori(manager.all_zombie_rows.size()/2.0) # 逻辑行从零起。
	var edge := -INF # 比较各格的世界中心，不受行收分影响。
	for cell: PlantCell in manager.main_game.board.row_cells(row): # 右边留出入场演员的通道。
		edge = maxf(edge,cell.get_spawn_global_position().x+cell.size.x*0.83)
	if is_finite(edge):
		spot.x = manager.zombie_boss_root.to_local(Vector2(edge,0)).x
	return spot

## 血条登记之后请求上层舞台交棒。其它战场与图鉴不抢占镜头。
func play_spawn_entrance() -> void:
	if arena==null or is_death or not is_instance_valid(arena.phase_presentation):
		return
	var booth := arena.phase_presentation # 沿用正式冒险的阶段展示实例。
	if booth.has_method(&"give_microphone"):
		show = booth.call(&"give_microphone",self) as Node
		on_air = show!=null

## 专用演出跟随预热的本体加载，不在全局导演登记纹理。
func make_show() -> Node:
	return preload("res://scripts/character/zombie_boss/carnival/finale.gd").new()

## 任何由技能召唤的演员均不产生额外掉落。
func summon_allows_loot_drops() -> bool:
	return false

## 主持人只有把自己完全交给棋盘后才参与受击。
func _can_receive_damage() -> bool:
	return not on_air and super()

## [param phase] 由原生血量阈值唯一提交，[param animated] 为假表示静默恢复。
func _apply_boss_visual_phase(phase: int, animated: bool) -> void:
	body.set_boss_phase_pulse(false)
	if phase==2:
		tripped = animated
		if not animated:
			go_red()

## 扔掉节目单后才切换本体的愤怒状态。
func go_red() -> void:
	tripped = false
	furious = true
	act.angry = true

## [param value] 表示砸麦或争吵中。两个动作交接时不得重复翻倍。
func vulnerable(value: bool) -> void:
	if _open!=value:
		_open = value
		hp_component.incoming_damage_factor *= 2.0 if value else 0.5

## 非本关的召唤和图鉴随 [param delta] 秒踏拍。本关由导播在双屏曝光前推进同一动作。
func _process(delta: float) -> void:
	if is_death or is_instance_valid(show):
		return
	_count += delta*2.2
	if tripped:
		go_red()
	act.stand(_count)

## 死亡演出期间由原生管理器保留奖杯请求；强制清理不持有暂停。
func delays_victory_for_defeat_presentation() -> bool:
	return forced_defeat_source.is_empty() and is_instance_valid(show) and not show.is_queued_for_deletion()

## 钻石留到终场灯灭后投入原生掉落系统。
func drop_diamond_after_presentation() -> bool:
	return delays_victory_for_defeat_presentation()

## 信号先交给僵王登记和波次结算，清场的同帧不能重新踏入攻击。
func character_death() -> void:
	if is_death:
		return
	super()
	vulnerable(false)
	if forced_defeat_source.is_empty():
		_exit_ramp.call_deferred()

## 只有正式战场仍等待这一位演员时才保留特写，其他入口立即完成原生奖励请求。
func _exit_ramp() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or _leaving:
		return
	_leaving = true
	if delays_victory_for_defeat_presentation() and arena.zombie_manager.allows_boss_defeat_presentation(self):
		show.call(&"sign_off")
	else:
		leave_house()

## 终场只发一次奖杯请求，结束后马上退出登记。
func leave_house() -> void:
	if is_queued_for_deletion() or not is_death:
		return
	request_trophy()
	queue_free()
