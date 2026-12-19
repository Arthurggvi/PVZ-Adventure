## 电能豌豆单枚电球的出手快照；已离手电球不依赖母株继续存活。
extends RefCounted
class_name ElectricPeaShotContext

## 原关卡、棋盘、轮次及冒险阶段共同限制电球生命周期。
var game: MainGameManager
## 发射时的棋盘实例，换板后旧弹立即失效。
var board: BoardRuntime
## 发射时的关卡轮次。
var round_index: int = -1
## 发射时的冒险阶段资源；普通关卡为空。
var phase: StagePhaseDefinition
## 命中来源决定能否触发攻击眩晕；矩阵持续场伤总是绕过控制。
enum HitKind {
	CONTACT, ## 电球与目标真实碰撞。
	ARC, ## 半秒放电的原始电弧。
	JUMP, ## 从原始电弧派生的一次跳跃。
	SPLIT, ## 母球首个实际命中的分裂撞击。
	FIELD, ## 矩阵持续场伤。
}

const HitAudit = preload("res://scripts/bullet/electric_pea_hit_audit.gd")

## 同一株实际出战实例的身份，母株死亡后仍用于合并矩阵。
var source_id: int = 0
## 本轮离手的电球规则；所有路线及后代共享。
var promotions: ElectricPeaPromotions
## 矩阵每0.1秒伤害，包含一次出战输出修正。
var matrix_damage: int = 0
## 发射的地面行，屋顶高度不改变行身份。
var lane: int = -1
## 原地格的世界间距，用于把原版格数范围换算为本项目坐标。
var cell_pitch: Vector2 = Vector2(80.0, 100.0)
## 已含卡片、光环及通用输出修正的穿透伤害。
var contact_damage: int = 5
## 原始出战及直伤词条的浮点倍率，洛基不从已取整的5点接触伤害反推。
var morph_source_multiplier: float = 1.0
## 已含卡片、光环及通用输出修正的邻近电击伤害。
var bolt_damage: int = 20
## 冻结的转职配色档，零为原始贴图。
var appearance_rank: int = 0
## 发射时冻结的共享攻击词条，命中时只计算动态目标因素。
var attack_context: PlantAttackContext
## 外部派生电球的实际伤害回执观察者；默认空，不改变原电能豌豆。
var hit_observer: Callable


## 从实际出手的 [param plant] 捕获一次离手；[param rules] 为冻结的转职参数。原战场已失效时返回空。
static func capture(plant: Plant000Base, rules: ElectricPeaPromotions) -> ElectricPeaShotContext:
	if not is_instance_valid(plant) or not is_instance_valid(plant.plant_cell):
		return null
	var shot := ElectricPeaShotContext.new() # 同一次离手共享伤害与击杀账本。
	shot.game = Global.main_game
	if not is_instance_valid(shot.game) or not shot.game.is_ancestor_of(plant):
		return null
	shot.board = shot.game.board
	shot.round_index = shot.game.curr_game_round
	shot.phase = AdventureSession.get_active_phase(shot.game.game_para)
	if not shot.is_active():
		return null
	shot.source_id = plant.get_instance_id()
	shot.promotions = rules
	if rules.matrix_damage > 0:
		shot.matrix_damage = plant.battle_damage(rules.matrix_damage)
	shot.lane = plant.lane
	shot.cell_pitch = shot.board.local_pitch(plant.plant_cell).abs()
	shot.cell_pitch.x = maxf(1.0, shot.cell_pitch.x)
	shot.cell_pitch.y = maxf(1.0, shot.cell_pitch.y)
	shot.morph_source_multiplier = plant.battle_damage_multiplier * rules.direct_damage_multiplier
	shot.contact_damage = roundi(plant.battle_damage(5) * rules.direct_damage_multiplier)
	shot.bolt_damage = roundi(plant.battle_damage(20) * rules.direct_damage_multiplier)
	shot.appearance_rank = plant.plant_spawn_profile.promotion_tier() if plant.plant_spawn_profile != null else 0
	shot.attack_context = plant.capture_attack_context()
	return shot


## 返回本枚电球是否仍属于原战场的有效战斗；普通暂停保留弹体但不推进时钟。
func is_active() -> bool:
	return is_instance_valid(game) and game.is_inside_tree() and not game.is_queued_for_deletion() \
		and game == Global.main_game and game.get_tree().current_scene == game \
		and board != null and game.board == board and game.curr_game_round == round_index \
		and AdventureSession.get_active_phase(game.game_para) == phase \
		and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME \
		and not TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver, false) \
		and not TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.AdventureContinue, false)


## 返回 [param target] 的攻击行；根节点与机甲落点分离时按 [param impact] 查当前棋盘。
func target_lane(target: Character000Base, impact: Vector2) -> int:
	if not target is ZB000Base:
		return target.lane
	var cell: PlantCell = board.nearest_cell(impact) # 僵王落点可能同时覆盖多行。
	return cell.combat_lane if is_instance_valid(cell) else lane


## 用本球快照对 [param target] 结算矩阵场伤，[param scope] 按实际承伤者去重。
## [param audit] 仅在矩阵同步区间复用已验证的 [param slot] 监听；省略时逐次核对。
## 返回本击是否可能经同步回调改变后续候选的受击几何。
func hit_field(target: Character000Base, scope: CombatHitScope, audit: HitAudit.State = null, slot: int = 0) -> bool:
	if matrix_damage <= 0 or not is_active() or game.get_tree().paused or not BattlePhasePolicy.execution_open(game):
		return false
	if attack_context != null or not target is Zombie000Base:
		hit(target, matrix_damage, HitKind.FIELD, scope)
		return true
	var zombie: Zombie000Base = target as Zombie000Base # 矩阵在精确相交前已核对仍可命中。
	var hp: HpComponentZombie = zombie.hp_component as HpComponentZombie # 真实伤害仍由原生命组件处理。
	var resolved: int = HitAudit.resolve(game, zombie, hp, scope, matrix_damage, audit, slot) # 负值表示必须即时结算并刷新几何。
	if resolved > 0 and audit != null and scope != null and scope.hit_tags == 0 \
			and HitAudit.try_open_window(audit, slot, hp, matrix_damage, resolved, scope):
		return false
	var hit_game: MainGameManager = game # 回调前后成对处理同一战场，即使期间切换关卡。
	if resolved < 0:
		ElectricPeaFlightQuery.begin_sync_hit(hit_game)
	hp.apply_hit(matrix_damage, BulletRegistry.AttackMode.Real,
		true, false, true, 1.0, 0, -1, null, scope, resolved)
	if resolved < 0:
		ElectricPeaFlightQuery.end_sync_hit(hit_game)
	return resolved < 0


## 对 [param target] 结算 [param base_damage]，保留防具、保护者、免疫及击杀归属。
## [param kind] 区分直击、原弧、跳跃、分裂撞击和持续帧伤；[param scope] 按实际承伤者去重。
## [param hit_receipt] 可选输出实际承伤者。返回实扣的本体和防具生命总量；零不触发派生效果。
func hit(target: Character000Base, base_damage: int, kind: HitKind,
		scope: CombatHitScope = null, hit_receipt: Dictionary = {}, allow_stable_geometry: bool = false) -> int:
	if not is_active() or game.get_tree().paused or not BattlePhasePolicy.execution_open(game) or not ElectricPeaFlightQuery.can_hit(target) or base_damage <= 0:
		HpComponent.reset_hit_receipt(hit_receipt, null)
		return 0
	# 伤害信号可同步改变受击盒或棋盘，后续电球按新世界几何查询。
	var hit_game: MainGameManager = game # 回调前后成对处理同一战场。
	var resolved: int = -1
	if allow_stable_geometry and attack_context == null and not hit_observer.is_valid() and kind != HitKind.SPLIT \
			and target is Zombie000Base and (promotions.stun_seconds <= 0.0 or _refreshing_stun(target)) \
			and is_instance_valid(target.body) \
			and target.body.get_script() == HitAudit.NATIVE_BODY:
		var native_hp := target.hp_component as HpComponentZombie # 仅完整通过原生监听与伤害审计的普通僵尸可复用。
		resolved = HitAudit.resolve(hit_game, target as Zombie000Base, native_hp, scope, base_damage)
		if resolved > 0 and scope != null and scope.hit_tags == 0 and not scope.capture_reactions \
				and scope.can_claim(target) \
				and (native_hp.curr_hp_armor1 > 0 or native_hp.curr_hp - resolved > native_hp.combat_minimum_hp) \
				and native_hp._can_receive_battle_view_hit():
			native_hp.apply_verified_real_hit(resolved, scope, hit_receipt)
			if kind != HitKind.FIELD:
				target.body.body_light()
				if promotions.stun_seconds > 0.0 and int(hit_receipt.actual_loss) > 0:
					_apply_stun(HpComponent.hit_recipient(hit_receipt), promotions.stun_seconds)
			return int(hit_receipt.actual_loss)
	# 无法证明本次命中没有外部副作用时，保留完整结算及同步回调失效机制。
	if resolved < 0:
		ElectricPeaFlightQuery.begin_sync_hit(hit_game)
	var damage: int = attack_context.modify_damage(base_damage, target) if attack_context != null else base_damage # 动态目标修饰只执行一次。
	var receipt: Dictionary = hit_receipt # 生命入口先清空回执，再写入真实承伤者、损血及死亡者。
	if target is Zombie000Base:
		var armor: float = attack_context.armor_multiplier if attack_context != null else 1.0 # 共享修饰只改变装备防具。
		(target.hp_component as HpComponentZombie).apply_hit(damage, BulletRegistry.AttackMode.Real,
			true, false, true, armor, 0, -1, receipt, scope, resolved)
		if kind != HitKind.FIELD and is_instance_valid(target) and is_instance_valid(target.body):
			target.body.body_light()
	else:
		target.be_attacked_bullet(damage, BulletRegistry.AttackMode.Real, true, false, 0, -1, receipt, scope)
	if attack_context != null:
		attack_context.resolve_kill(receipt.get("casualty"))
	var loss: int = int(receipt.get("actual_loss", 0)) # 免疫、格挡和零伤害均不派发实伤效果。
	if (loss > 0 or kind == HitKind.SPLIT) and kind != HitKind.FIELD:
		var seconds: float = promotions.stun_seconds # 继承过载；母球首次实伤时可额外使用分裂眩晕。
		if kind == HitKind.SPLIT:
			seconds = maxf(seconds, promotions.split_stun)
		if seconds > 0.0:
			_apply_stun(HpComponent.hit_recipient(receipt), seconds)
	if resolved < 0:
		ElectricPeaFlightQuery.end_sync_hit(hit_game)
	if loss>0 and hit_observer.is_valid():
		hit_observer.call(receipt)
	return loss


## 仅在原生普通 [param zombie] 已受控、计时器仍在且没有阶段策略或额外韧性回调时成立。
## 重复命中仍经过正式控制入口并刷新时长，不会在此区间增删节点或再次发出首次控速的通知。
static func _refreshing_stun(zombie: Zombie000Base) -> bool:
	if zombie.get_script() != HitAudit.NATIVE_ZOMBIE or not zombie.is_stunned() \
			or is_instance_valid(zombie.battle_phase_policy):
		return false
	var ledger := zombie.control_resilience # 已启动的原生账本刷新期限不会建节点或触发外部回调。
	if is_instance_valid(ledger) and (ledger.get_script() != Character000Base.ControlResilience or not ledger.is_physics_processing()):
		return false
	var timer: Timer = zombie.all_timer[Zombie000Base.E_TimerType.Stun] # 失效或已换成自定义计时器时保留完整隔离。
	return is_instance_valid(timer) and not timer.is_queued_for_deletion() and timer.get_script() == null


## 向实际承伤者 [param recipient] 施加原时长 [param seconds] 的眩晕。首次控制仍在完整同步命中区间内。
func _apply_stun(recipient: Variant, seconds: float) -> void:
	if is_active() and is_instance_valid(recipient):
		AdventurePlantNegativeEffects.apply(recipient, AdventurePlantNegativeEffects.Kind.STUN, source_id, seconds)


## 火炬转化仍能保留派生球的真实伤害归因。
static func forward_external_receipt(receipt: Dictionary, _at: Vector2, _contact_id: int, source: ElectricPeaShotContext) -> void:
	if source!=null and source.is_active() and int(receipt.get("actual_loss",0))>0 and source.hit_observer.is_valid():
		source.hit_observer.call(receipt)
