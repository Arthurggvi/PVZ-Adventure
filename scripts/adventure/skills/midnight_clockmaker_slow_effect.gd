## 钟表匠为当前及十二秒内到场的敌方僵尸和僵王施加同一份行动时钟。
extends CharacterSkillEffect

## 每次施放持续的战斗秒数。
const SLOW_SECONDS := 12.0
## 施放立即生效的初始速度。
static func start_rate(rank: int) -> float:
	return 1.0 / CharacterSkillRoster.rank_value(8.0, 12.0, rank)

## [param rank] 的原生减速时间轴与界面共享同一参数。
func rank_description(rank: int) -> String:
	return "使首领及可受控敌方僵尸行动降至原速的 1/%s，在12秒内逐渐恢复，后入场敌人继承当前倍率。" % String.num(1.0 / start_rate(rank), 2).trim_suffix(".0")

## [param rank] 的等级对比。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"初始行动速度": "1/%s" % String.num(1.0 / start_rate(rank), 2).trim_suffix(".0"), "持续时长": "12s"}
## 首个恢复控制点；前半程保持在接近初始行动速度。
const RECOVERY_FIRST_HANDLE := Vector2(0.60, 0.0)
## 第二个恢复控制点；最后阶段快速提升到正常行动速度。
const RECOVERY_SECOND_HANDLE := Vector2(0.88, 0.06)
## 本次施放的独立行动时钟，随装备技能惰性解析。
const Slowdown = preload("res://scripts/adventure/skills/battle_action_slowdown.gd")
## 跟随各目标的世界表盘。
const ClockDials = preload("res://scripts/adventure/skills/midnight_clockmaker_dials.gd")
## 位于战场合成层的镜片。
const Presentation = preload("res://scripts/adventure/skills/midnight_clockmaker_presentation.gd")

## [param context] 仍允许发动角色主动技能时返回 true。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active()

## 为 [param source] 中实际回场的 [param targets] 复用 TMC 曲线与表盘。
## [param seconds] 是持续战斗秒数，[param rate] 是起始倍率，不触发角色全屏镜片和后来者订阅。
static func slow_returning(source: RepeaterShotContext, targets: Array[Character000Base], seconds: float, rate: float) -> void:
	if targets.is_empty() or not source.is_active():
		return
	var clock := Slowdown.new(source, targets, seconds, rate, RECOVERY_FIRST_HANDLE, RECOVERY_SECOND_HANDLE, false) # 与角色施放来源独立。
	clock.add_child(ClockDials.new(clock))
	source.game.add_child(clock)

## 施放时捕获已有敌人，空场也可预先发动；后续出生由行动时钟接管。
func execute(context: CharacterSkillContext) -> bool:
	var source: RepeaterShotContext = context.state_source() # 战局、阶段和轮次统一失效。
	if source == null:
		return false
	var phase: AdventureBattleRuntime = context.game.adventure_runtime # 同时持有减速、滤镜和最后一声钟鸣。
	if not is_instance_valid(phase) or phase.is_queued_for_deletion():
		return false
	var targets: Array[Character000Base] = context.hostile_targets(true, false, false) # 包括僵王，行动效果允许暂时关闭受击框的角色进入。
	var slowdown := Slowdown.new(source, targets, SLOW_SECONDS, start_rate(context.rank),
		RECOVERY_FIRST_HANDLE, RECOVERY_SECOND_HANDLE) # 每次施放独立存储来源与恢复曲线。
	var display := Presentation.new(slowdown) # 镜片共用原版取屏、暂停和关停路径。
	if context.outfit_id() == EquipmentCatalog.KORO_PROGRAMMER:
		display.lens = load("res://shaders/adventure/city_life_monitor.gdshader")
		var platforms: Script = load("res://scripts/adventure/skills/city_life/koro_slow.gd") # 仅本局穿上卫衣时创建。
		slowdown.add_child(platforms.new(slowdown, BoardQueries.bounds(context.board.cells())))
	else:
		slowdown.add_child(ClockDials.new(slowdown))
	slowdown.add_child(display)
	phase.add_child(slowdown)
	return true
