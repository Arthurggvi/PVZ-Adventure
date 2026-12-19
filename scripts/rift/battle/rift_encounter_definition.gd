## 固定阵容数据；不包含随机自然波次。坐标以零起始的行和相对末列偏移表示。
extends Resource
class_name RiftEncounterDefinition

## 稳定遭遇 ID。
@export var encounter_id: StringName
## 每条包含物种、行、相对末列偏移、游戏秒及等阶；数组顺序为同秒先后顺序。
@export var enemies: Array[Dictionary] = []
## 本场独立 Boss 遭遇（为空则普通战斗）；不写回共享资源。
var boss: BossEncounterDefinition
## 本场已冻结的试炼投影；单场 P2 验证为空。
var trials: RiftTrialProjection
## 当前难度曲线的预算及分析窗口；固定开发遭遇可为空。
var difficulty: RiftDifficultyProfile
## 冻结遭遇派生的唯一账单，不写入存档或战斗数值。
var threat: Dictionary={}
## 生成阶段参考预算（不含试炼）；0代表旧固定遭遇。
var baseline_budget: int=0
## Boss技能援军预估，不包含在实际普通敌军账单或召唤限制中。
var boss_aid_reference: int=0
## 原生场景阶段及自动承托、备战墓碑；不包含冒险波次。
var environment_phase: StagePhaseDefinition.Kind=StagePhaseDefinition.Kind.NORMAL
var auto_lily: bool=false
var graves: int=0
var sparse: bool=false

## 校验 [param game] 的实际棋盘与出场资格，绝不自动换行或跳过坏记录。
func is_valid(game: MainGameManager, affixes: RiftEnemyAffixCatalog) -> bool:
	if encounter_id.is_empty() or (enemies.is_empty() and boss == null) or game.board == null:
		return false
	if boss != null and (not boss.require_defeat or boss.retreat_after_phase_two or boss.timing != BossEncounterDefinition.Timing.PHASE_START or not boss.validate(0, AdventureZombieTierCatalog.tier_ids()).is_empty()):
		return false # 强制 Boss 必须是合法实战遭遇，不接受撤退即胜利。
	var previous: float = -1.0 # 同时允许多个同秒出场。
	for entry: Dictionary in enemies: # 资源中的确定出场顺序。
		var time: float = float(entry.get("time", -1.0)) # 相对开战的有效游戏秒。
		var lane: int = int(entry.get("lane", -1)) # 零起始实际攻防行。
		var offset: int = int(entry.get("offset", -99)) # 相对于最后逻辑列的偏移。
		var species: int = int(entry.get("species", 0)) # 原生僵尸注册编号。
		if not is_finite(time) or time < 0.0 or time < previous or offset < -2 or offset > 2:
			return false
		if not game.zombie_manager.can_spawn_zombie_in_lane(species as CharacterRegistry.ZombieType,lane,species==39 and bool(entry.get("fixed_lane",false))):
			return false
		var tier: StringName = StringName(entry.get("tier", "base")) # 现有等阶目录稳定 ID。
		if not AdventureZombieTierCatalog.tier_ids().has(tier) or not spawn_position(game, lane, offset).is_finite():
			return false
		if affixes == null or RiftEnemySpawnPlan.project(game,entry,affixes).is_empty():
			return false
		previous = time
	return true

## [param offset] -2..0 表示最后三列，1..2 表示场外两列；不创建虚拟种植格。
static func spawn_position(game: MainGameManager, lane: int, offset: int) -> Vector2:
	if lane < 0 or lane >= game.board.extent.x:
		return Vector2.INF
	var column: int = game.board.extent.y - 1 + mini(0, offset) # 使用真实最后逻辑列。
	var cell: PlantCell = game.board.cell_at(Vector2i(lane, column)) # 真实地块决定脚点及列距。
	if cell == null:
		return Vector2.INF
	var point: Vector2 = cell.get_spawn_global_position() # 世界脚点位置。
	if offset > 0:
		point.x += game.board.local_pitch(cell).x * offset
	return point

## [param seed_value] 本场稳定战斗种子，[param catalog] 权威评分，[param mechanics] 实际机制目录。复制遭遇，先固定出生形态再计算单份账单。
## 原生冒险随机、共享资源、试炼和Boss配置均不修改；无玩家阵容参与评分。
func freeze(seed_value: int,catalog: RiftEnemyThreatCatalog,mechanics: RiftEnemyAffixCatalog) -> RiftEncounterDefinition:
	var result: RiftEncounterDefinition=duplicate(true) as RiftEncounterDefinition # 本场独立记录。
	result.boss=boss
	result.trials=trials
	result.difficulty=difficulty
	result.baseline_budget=baseline_budget
	result.boss_aid_reference=boss_aid_reference
	result.environment_phase=environment_phase
	result.auto_lily=auto_lily
	result.graves=graves
	result.sparse=sparse
	for index: int in result.enemies.size(): # 按稳定遭遇记录索引派生独立随机。
		var entry: Dictionary=result.enemies[index]
		if PlantCardInstance.is_positive_integer(entry.get("species")) and int(entry.species)==int(CharacterRegistry.ZombieType.Z042RocketZombie) and entry.get("armor_form","") is String and str(entry.get("armor_form","")).is_empty():
			var forms: Array=RiftEnemySpawnTraits.ROCKET_FORMS.duplicate() # 原生三种形态。
			forms.sort()
			var rng: RandomNumberGenerator=RiftRandom.stream(seed_value,"enemy_form:%s:%d"%[encounter_id,index])
			entry["armor_form"]=forms[rng.randi_range(0,forms.size()-1)]
		if trials!=null:
			trials.theme_effects.freeze(entry,seed_value,"%s:%d"%[encounter_id,index],sparse)
	result.threat=RiftEnemyThreatReport.evaluate(catalog,mechanics,result.enemies,trials,difficulty.threat_window_seconds if difficulty!=null else RiftEnemyThreatReport.DEFAULT_WINDOW)
	return result

## 当前冻结账单的预算拒绝原因；固定开发遭遇默认无上限。
func threat_rejection() -> String:
	if threat.is_empty():
		return "威胁配置无效"
	return difficulty.threat_rejection(threat) if difficulty!=null else ""
