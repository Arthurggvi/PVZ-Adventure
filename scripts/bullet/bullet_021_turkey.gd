## 抛射载荷只在真正碰撞或自然落地时生成一次友军；撞墙或跨阶段销毁不生成。
extends Bullet000ParabolaBase

## 生成事务独立于弹体寿命，交给战场原生安全队列。
const Spawn = preload("res://scripts/character/zombie/tofu_turkey_spawn.gd")
## 落地前读取已冻结的体型，保持原生召唤时序。
const TurkeyShot = preload("res://scripts/bullet/turkeypult_shot.gd")
var _spawn_committed: bool = false

## [param delta] 使用已有抛物线碰撞与地形、过火等处理。
func _physics_process(delta: float) -> void:
	if not is_attack_active():
		queue_free()
		return
	super(delta)

## [param enemy] 的真实直接接触先结算原生投掷伤害，再独立生成豆腐火鸡。
func _attack_enemy(enemy: Character000Base) -> void:
	var shot: RepeaterShotContext = attack_source
	var game: MainGameManager = Global.main_game
	if _spawn_committed or shot == null or not shot.is_active() or not is_instance_valid(game):
		super(enemy)
		return
	_spawn_committed = true # 在外部伤害与场景回调之前消费一次生成资格。
	var row: int = lane
	var x: float = movement_component.end_global_pos.x if enemy == null and flight_binding == null else global_position.x
	if enemy is Zombie000Base:
		row = enemy.lane
		var size_factor := (shot as TurkeyShot).size_multiplier if shot is TurkeyShot else 1.0 # 每增加一倍体型，为探头啄食多留一个身位。
		x = enemy.global_position.x - 16.0 - 48.0 * (size_factor - 1.0)
	var factor: float = morph_damage_multiplier() # 产物继承已兑现的出手与弹体加成，不重新读母株。
	super(enemy)
	if shot.is_active() and BattlePhasePolicy.execution_open(game):
		game.zombie_manager.periodic_updates.enqueue_battle_spawn(Spawn.commit.bind(shot,row,x,factor))
