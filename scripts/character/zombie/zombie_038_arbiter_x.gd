## 仲裁者：单体三行载具，拥有后方减伤光场和低血量坠毁演出。
extends Zombie000Base
class_name Zombie038ArbiterX

## 本体生命严格低于此值时进入坠毁，单位为生命点。
const CRASH_HP_THRESHOLD: int = 100
## 开场仲裁者从近景尾流俯冲到本列航线的战斗秒。
const OPENING_ENTRY_SECONDS := 0.39

## 复用原生敌方死亡与登记者，避免多行导致三次波次减员。
@onready var arbiter_attack: AttackComponentZombieArbiterX = $AttackComponent
## 巡航、双尾焰与光束的表现控制器。
@onready var arbiter_presentation: ArbiterXPresentation = $ArbiterPresentation
## 仅为后方僵尸提供具名伤害减免，不移除其受击资格。
@onready var arbiter_field: ArbiterXField = $ArbiterField

## 清场期间不触发击毁爆炸、撞家失败或第二次吹飞。
var _wind_exit: bool = false
## 生命周期只允许向死亡流程提交一次。
var _death_completed: bool = false
## 只有苍穹公爵开场编队需要短暂的进场姿态与战斗组件锁定。
var _opening_entry := false
## 即刻开火的定点进场延迟，负值表示常规巡航或开场俯冲。
var _fire_entry_delay := -1.0


## 由苍穹公爵在正式工厂入树前调用，脚点仍是本列的真实战斗坐标。
func prepare_sky_duke_entry() -> void:
	_opening_entry = true


## 入树前设置 [param delay]。本体在本行定点闪现，准备阶段暂不参与战斗。
func prepare_sky_duke_flash(delay: float) -> void:
	_fire_entry_delay = maxf(0.0, delay)


## 返回该实体是否正处于苍穹公爵的开场俯冲，供场景收集待揭示的机身。
func is_sky_duke_entering() -> bool:
	return _opening_entry

## 先保留原生角色初始化，再启用有效战斗中的三项独立能力。
func _ready() -> void:
	head1_path_candidate.assign([NodePath("Body/HeadAnchor")])
	super()
	hp_component.set_death_hp(CRASH_HP_THRESHOLD - 1)
	hp_component.scale_death_hp_on_promotion = false
	arbiter_presentation.configure(self, _opening_entry, _fire_entry_delay >= 0.0)
	if character_init_type == E_CharacterInitType.IsNorm:
		if _opening_entry:
			_begin_opening_entry()
		elif _fire_entry_delay >= 0.0:
			_begin_fire_entry()
		else:
			_enable_combat()


## 俯冲期间暂不碾压、移步或参与受击；影子随进场落位。
func _begin_opening_entry() -> void:
	move_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	signal_status_update.emit()
	var shadow_alpha: float = shadow.modulate.a # 保存原关卡和物种使用的触地浓度。
	shadow.modulate.a = 0.0
	var entry: Tween = create_tween().set_parallel() # 随本体暂停，释放时回收整段俯冲。
	entry.tween_method(arbiter_presentation.set_opening_progress, 0.0, 1.0, OPENING_ENTRY_SECONDS)
	entry.tween_property(shadow, ^"modulate:a", shadow_alpha, OPENING_ENTRY_SECONDS) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	entry.chain().tween_callback(_finish_opening_entry)


## 即刻开火的临时锁定与真实机身共同结束，原有光场和碾压只在显形后启动。
func _begin_fire_entry() -> void:
	move_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	signal_status_update.emit()
	var shadow_alpha: float = shadow.modulate.a # 机身尚未闪现时也没有脚下投影。
	shadow.modulate.a = 0.0
	var cast: Tween = create_tween() # 暗影追随原画显形而非预警光。
	cast.tween_property(shadow, ^"modulate:a", shadow_alpha, ArbiterXPresentation.FLASH_SETTLE_SECONDS) \
		.set_delay(_fire_entry_delay)
	arbiter_presentation.begin_flash_arrival(_fire_entry_delay, _finish_opening_entry)


## 机体落到巡航轨道后再交还原生移动、受击和技能。
func _finish_opening_entry() -> void:
	_opening_entry = false
	_fire_entry_delay = -1.0
	if is_death or _wind_exit or is_queued_for_deletion():
		return
	move_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
	hurt_box_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
	signal_status_update.emit()
	_enable_combat()


## 让同一个真实体开始保护后方队友和碾压临近植物。
func _enable_combat() -> void:
	arbiter_field.activate(self)
	arbiter_attack.activate(self)

## [param row] 所在攻击行的邻行亦可以真正命中本体；不再限定中心行。
func covers_attack_lane(row: int) -> bool:
	return absi(row - lane) <= 1

## 巨大机体属于低空载具而不是不可由普通植物命中的气球。
func is_blover_flying_target() -> bool:
	return not _wind_exit and not is_death and _fire_entry_delay < 0.0

## 进场俯冲和吹离期间使用原生暂态空中标志。
func is_native_airborne() -> bool:
	return _wind_exit or _opening_entry or _fire_entry_delay >= 0.0

## 完全冻结转成相同总时长的寒冷减速。
func can_cold_freeze() -> bool:
	return false

## [param _cells] 是共享风场距离，本物种不创建第二个强制位移。
## [param flying] 只由三叶草分类接口提供，免疫普通击退混入。
func handle_blover_wind(cells: int, flying: bool, on_exit: Callable = Callable()) -> bool:
	if _wind_exit or is_death or not flying:
		return false
	_wind_exit = true
	arbiter_field.clear()
	arbiter_attack.finish_life()
	arbiter_presentation.finish_life()
	move_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	var blow: Tween = create_tween()
	blow.set_parallel(true)
	var width: float = Global.main_game.board.cell_width_at(global_position, lane)
	var extra: float = width * float(maxi(0, cells - AdventureZombieWindGust.displacement_cells(true)))
	blow.tween_property(self, ^"position", position + Vector2(250.0 + extra, -135.0), 0.55)
	blow.tween_property(self, ^"modulate:a", 0.0, 0.55)
	blow.tween_property(body, ^"rotation_degrees", -16.0, 0.55)
	blow.chain().tween_callback(func() -> void:
		if on_exit.is_valid():
			on_exit.call()
		retire_from_battle())
	return true

## 爆炸致死也继续播放本物种的俯冲坠毁。
func _preserves_blast_death_animation() -> bool:
	return true

## 低血量立即停止保护和碾压；敌方仲裁者的坠毁伤害在独立机体触地后结算。
func character_death() -> void:
	if _death_completed:
		return
	_death_completed = true
	if is_instance_valid(arbiter_field):
		arbiter_field.clear()
	if is_instance_valid(arbiter_attack):
		arbiter_attack.finish_life()
	if is_instance_valid(arbiter_presentation):
		if not _wind_exit and not retiring_from_battle and hp_component.death_effects_allowed():
			var crash: ArbiterXCrash = arbiter_presentation.play_crash() # 触地信号由脱离死亡本体的节点发出。
			var game: MainGameManager = Global.main_game # 捕获当前归属，爆炸时再验证战斗身份。
			if crash != null and is_instance_valid(game) and game.is_ancestor_of(self):
				crash.first_touchdown.connect(AttackComponentZombieArbiterX.apply_crash_damage.bind(
					game, game.curr_game_round, AdventureSession.get_active_phase(game.game_para), lane,
					get_instance_id(), is_hypno).unbind(2), CONNECT_ONE_SHOT)
		arbiter_presentation.finish_life()
	super()
	queue_free()
