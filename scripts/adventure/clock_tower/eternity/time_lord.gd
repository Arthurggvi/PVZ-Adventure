## 六翼眼的正式首领身份。受击框覆盖七行的右端，升空和斜掠期间始终能打到留在塔身上的光环。
extends ZB000Base
class_name ZB011TimeLord

## 只从这一场钟楼战斗中取得工位、短时记忆和机台。
const Crew := preload("res://scripts/adventure/clock_tower/workforce/crew.gd")
## 六翼、天井及招式的共用时轴。
const Fugue := preload("res://scripts/adventure/clock_tower/eternity/fugue.gd")
## 真实引信写入的卡种。爆炸外形、穿透攻击、弹丸与转职均不能替代此身份。
const ASH := [CharacterRegistry.PlantType.P003CherryBomb,CharacterRegistry.PlantType.P016DoomShroom,CharacterRegistry.PlantType.P021Jalapeno]
## 活动的关卡。工具预览和图鉴不会控制关卡。
var work: Crew
## 一次遭遇只有一份招式与画面。
var performance: Fugue
## 先完成同一灰烬作用域内的所有伤害，再从快照重建。
var reversals := 0
## 眼睛闭合以后延迟结算，避免奖杯截断坠翼。
var dismissal := -1.

## [param manager] 的实际机台位置是右端悬挂轴。[param spawn_lane] 保留通用生成接口。
func get_default_boss_spawn_position(manager: ZombieManager, spawn_lane: int = -1) -> Vector2:
	var row := clampi(spawn_lane if spawn_lane>=0 else 3,0,manager.all_zombie_rows.size()-1) # 七行取中位，两端仍能命中。
	var elevation := manager.all_zombie_rows[row].zombie_create_position.global_position.y # 与棋盘的中行齐平。
	return manager.zombie_boss_root.to_local(Vector2(Fugue.Halo.Seals.BODY_X,elevation))

## 树内就绪同时登记秒表。这里不依赖进场动画回调，读档同样会恢复同一套机制。
func ready_norm() -> void:
	super()
	var room := Global.main_game as MainGameManager # 当前宿主，防止退出后从全局重新取到下一局。
	if not is_instance_valid(room) or not room.is_ancestor_of(self) or not ("crew" in room):
		return
	work = room.get("crew") as Crew
	if not is_instance_valid(work):
		return
	TreePauseManager.block_menu_pause(self)
	work.angel = self
	performance = work.choir as Fugue
	work.choir = null
	if not is_instance_valid(performance):
		performance = Fugue.new()
		work.add_child(performance)
		performance.assemble(work)
	performance.begin(self)
	if boss_phase>=2:
		performance.collapse(false)

## [param phase] 只会升高。回溯可以补回血量但不会把下坠改回上升。[param animated] 在恢复战斗时为假。
func _apply_boss_visual_phase(phase: int,animated: bool) -> void:
	if phase>=2 and is_instance_valid(performance):
		performance.collapse(animated)

## [param delta] 遵循原战斗时钟，菜单的暂停因子由进入战场时安装的门闩处理。
func _physics_process(delta: float) -> void:
	if is_show or not is_instance_valid(performance) or is_queued_for_deletion():
		return
	if dismissal>=.0:
		# 和入场相同，终祷使用音乐秒。倍速不会提前放出奖杯或把余晖截成一帧。
		dismissal += delta/maxf(.001,Engine.time_scale)
		performance.requiem(dismissal)
		if dismissal>=Fugue.CODA:
			request_trophy()
			queue_free()
		return
	if is_death or not work.battle.zombie_manager.is_game_running():
		return
	if reversals>0:
		var count := reversals # 每张合格的牌各掷一次，不能用同一帧的布尔位吞掉第二次。
		reversals = 0
		performance.reverse(count)
	performance.advance(delta)

## [param before] 和 [param scope] 共同验证有效伤害与传入卡种。致死伤害已进入退场阶段。
func _respond(before: int,scope: CombatHitScope) -> void:
	if not is_instance_valid(performance) or is_death or hp_component.curr_hp>=before:
		return
	performance.hit(before-hp_component.curr_hp)
	if scope!=null and scope.ash_card in ASH and randf()<.5:
		reversals += 1

## [param attack_value]、[param bullet_mode]、[param is_drop]、[param trigger_be_attack_SFX] 与原生受击一致。
## [param bonus_damage]、[param bonus_cap]、[param receipt]、[param hit_scope] 始终透传，按真实生命差判定。
func be_attacked_bullet(attack_value: int, bullet_mode: BulletRegistry.AttackMode = BulletRegistry.AttackMode.Norm,
		is_drop: bool = true,trigger_be_attack_SFX := true,bonus_damage: int = 0,bonus_cap: int = -1,
		receipt: Variant = null,hit_scope: CombatHitScope = null):
	var hp := hp_component.curr_hp # 穿透前的生命值。
	super(attack_value,bullet_mode,is_drop,trigger_be_attack_SFX,bonus_damage,bonus_cap,receipt,hit_scope)
	_respond(hp,hit_scope)

## 辣椒有独立的整行伤害入口，保持 [param attack_value]、[param boss_damage_cap]、[param hit_scope] 的结算定义。
func be_jalapeno(attack_value: int,boss_damage_cap: int = -1,hit_scope: CombatHitScope = null) -> void:
	var hp := hp_component.curr_hp # 只看原生引信实际造成的伤害。
	super(attack_value,boss_damage_cap,hit_scope)
	_respond(hp,hit_scope)

## 横跨两条外栏的双机随光束生成。
func reserved_enemy_spawn_slots() -> int:
	return 2

## 胜利检测须等到最后一拍光线归位。无关卡机台的展示实例不进入等待。
func delays_victory_for_defeat_presentation() -> bool:
	return is_instance_valid(performance)

## 由通用扣血路径触发一次，清除所有倍率和场上仍在蓄力的灾害。
func prepare_death_animation() -> void:
	super()
	if not is_instance_valid(performance):
		request_trophy()
		queue_free()
		return
	dismissal = .0
	performance.finish()

## 重新开始、终局和直接退出都从首领名下拆除演出。
func _exit_tree() -> void:
	if is_instance_valid(work) and work.angel==self:
		work.angel = null
	if is_instance_valid(performance):
		performance.dispose()
		performance.queue_free()
