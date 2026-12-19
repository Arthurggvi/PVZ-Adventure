## 原版磁力菇与转职共享吸取账本；原生 SpeedTimer 仍负责消化及攻速来源。
extends ComponentNormBase
class_name MagnetComponent
const Cycle=preload("res://scripts/adventure/research/magnet_absorption_cycle.gd")
const Selection=preload("res://scripts/adventure/research/magnet_target_selection.gd")
const ORIGINAL_CELL_WIDTH:float=80.0
const NORMAL_RADIUS:float=270.0
const EATING_RADIUS:float=320.0
const MAX_LANE_DELTA:int=2
const CIRCLE_Y_OFFSET:float=20.0

@export var curr_iron_container:Node2D
@onready var attack_cd_timer:SpeedTimer=$AttackCdTimer
@export var attack_cd:float=15.0
## 保留首件副本观察口；多件由 cycle 管理。
var curr_iron:Node2D
var is_attack_cd:bool=false
var _owner_speed_product:float=1.0
var _attack_rates:=CombatAttackRate.new()
var _attack_rate_multiplier:float=1.0
var cycle:=Cycle.new()
var _phase_action: PhaseTargetAction

signal signal_attack_start
signal signal_attack_cd_end

func configure_promotion(event:Dictionary)->void:
	cycle.configure(event)

func _ready()->void:
	super()
	attack_cd_timer.base_wait_time=cycle.duration(attack_cd,1)
	owner_update_speed(GlobalUtils.get_dic_product(owner.influence_speed_factors))

## 由真实植株就绪后安装，普通关卡保持单一原生轮询。
func install_phase_action(plant: Plant000Base) -> void:
	_phase_action = PhaseTargetAction.install(plant, _ready_to_absorb, _claim_prepared, _cancel_claim)

func _ready_to_absorb() -> bool:
	var plant := owner as Plant000Base
	var game: MainGameManager = Global.main_game
	return is_enabling and not is_attack_cd and _owner_speed_product > 0.0 \
		and is_instance_valid(plant) and not plant.is_death and not plant.is_queued_for_deletion() \
		and not plant.is_sleeping and not plant.is_cold_frozen() and is_instance_valid(game) \
		and is_instance_valid(plant.plant_cell) and plant.plant_cell.board == game.board and plant.lane >= 0 \
		and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME

## 领取接口和原生轮询共用资格；相位战场必须持有真实执行凭证。
func can_claim_equipment() -> bool:
	if not _ready_to_absorb():
		return false
	return not is_instance_valid(owner.battle_phase_policy) or (is_instance_valid(_phase_action) and _phase_action.execution_open())

func _claim_prepared() -> bool:
	var plant := owner as Plant000Base
	return cycle.absorb(self, plant, Global.main_game)

## 跨战局回收已领取的物理铁器，而不重新发放旧伤害或护甲。
func _cancel_claim() -> void:
	attack_cd_timer.stop()
	cycle.cancel(self)
	is_attack_cd = false
	signal_attack_cd_end.emit()

func _physics_process(_delta:float)->void:
	if is_instance_valid(_phase_action):
		return # 相位事务唯一消费入口，不能额外走普通索敌轮询。
	if _ready_to_absorb():
		cycle.absorb(self, owner as Plant000Base, Global.main_game)

## 几何测试与真实战场共用同一实现。
static func target_score(source:Vector2,target:Rect2,lane_delta:int,eating:bool,scale_factor:float)->float:
	return Selection.target_score(source,target,lane_delta,eating,scale_factor)

func _on_attack_cd_timer_timeout()->void:
	if is_instance_valid(_phase_action) and not _phase_action.admit_cue(_on_attack_cd_timer_timeout):
		return
	if is_instance_valid(owner) and not owner.is_death:
		cycle.finish(self,owner as Plant000Base)
	is_attack_cd=false
	if is_instance_valid(_phase_action):
		_phase_action.finish()
	signal_attack_cd_end.emit()

func owner_update_speed(speed_product:float)->void:
	_owner_speed_product=speed_product
	_refresh_attack_rate()

func set_attack_rate_source(source_id:int,bonus:float)->void:
	if _attack_rates.set_bonus(source_id,bonus):
		_attack_rate_multiplier=_attack_rates.multiplier()
		_refresh_attack_rate()

func set_attack_slowdown_source(source_id:int,rate:float)->void:
	if _attack_rates.set_scale(source_id,rate):
		_attack_rate_multiplier=_attack_rates.multiplier()
		_refresh_attack_rate()

func _refresh_attack_rate()->void:
	if is_instance_valid(attack_cd_timer):
		attack_cd_timer.set_speed_scale(_owner_speed_product*_attack_rate_multiplier)
