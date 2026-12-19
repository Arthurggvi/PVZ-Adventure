extends ComponentNormBase
class_name BombComponentBase

## 启用限伤的炸弹以原始爆炸伤害的 1.5 倍为单次僵王伤害上限。
const BOSS_BLAST_CAP_MULTIPLIER: float = 1.5

## 爆炸检测区域,部分爆炸组件(火爆辣椒\寒冰菇)没有
## 爆炸检测区域检测敌人的受击检测框而不是受击真实框,角色移动y时,更新爆炸组件位置,更新检测框位置
@onready var area_2d_bomb: Area2D = get_node_or_null("Area2DBomb")

## 爆炸的行范围，-1 表示所有行，0表示当前行，1表示包含上下一行
@export var bomb_lane:int=-1
## 爆炸伤害
@export var bomb_value:int = 1800
## 僵王伤害是否以原始爆炸伤害为基准封顶，供樱桃炸弹和火爆辣椒启用。
@export var limit_boss_blast_damage: bool = false
## Bombs normally inherit their plant owner's combat multiplier.
## Projectile-owned bombs receive the same factor at projectile creation.
var projectile_damage_multiplier: float = 1.0

func resolved_damage() -> int:
	if owner is Plant000Base:
		return (owner as Plant000Base).battle_damage(bomb_value)
	return maxi(0, roundi(float(bomb_value) * projectile_damage_multiplier))

## 返回单次爆炸对僵王的减伤前上限，负一表示不限制；原始伤害不含星级、转职和光环增益。
func boss_blast_damage_cap() -> int:
	return maxi(0, floori(float(bomb_value) * BOSS_BLAST_CAP_MULTIPLIER)) if limit_boss_blast_damage else -1

## 是否为灰烬炸弹（非土豆雷）
@export var is_cherry_bomb:= true
## 死亡时是否自动引爆
@export var is_auto_bomb_in_death:bool = true
## 已经爆炸过，植物死亡时检测是否爆炸过，若没有且死亡时爆炸，则爆炸
var is_bomb:= false
## 声明物理触发型引信；真实触点只能在独立接触许可下执行。
var contact_triggered: bool = false
@export_group("攻击范围")
## 可以攻击的敌人状态
@export_flags("1 正常", "2 悬浮", "4 地刺", "8 低矮") var can_attack_plant_status:int = 15
@export_flags("1 正常", "2 跳跃", "4 水下", "8 空中", "16 地下", "32 跳入泳池") var can_attack_zombie_status:int = 1

@export_group("爆炸音效")
## 攻击音效名字
@export var bomb_sfx:StringName = &"CherryBomb"

## 爆炸一次信号,毁灭菇使用
signal signal_bomb_once
## 即时引信开始处理真实目标时发出，和 [signal signal_bomb_once] 配对供现场记录实际命中。
## 暂存中的引信没有在此帧结算目标，因此不发出本信号。
signal blast_resolution_started

## 死亡时判断是否爆炸过
func judge_death_bomb():
	if is_enabling and not is_bomb and is_auto_bomb_in_death:
		bomb_once()

## 原生植物引信的冻结快照；具体炸弹声明自己的原生/转职结算契约。
func capture_phase_blast() -> PhaseBlastTask:
	return null

## 提交或立即执行一次爆炸，成功才消费引信。失败绝不报告已引爆。
func bomb_once() -> bool:
	if not is_enabling or is_bomb:
		return false
	if owner is Plant000Base and is_instance_valid(owner.battle_phase_policy):
		var policy: BattlePhasePolicy = owner.battle_phase_policy
		if contact_triggered:
			if not policy.allows_contact_execution(owner):
				return false
		elif not owner.phase_allows_attack():
			return false # 未承诺的主动引信不得从迷雾植物产生新攻击。
		if not policy.allows_attack_execution():
			var task: PhaseBlastTask = capture_phase_blast()
			if task == null:
				return false
			if not policy.store_committed_attack(task):
				task.discard() # 拒绝提交仅释放准备的独立执行器，不删除原株视觉。
				return false
			is_bomb = true
			task.detach_visual()
			signal_bomb_once.emit()
			return true
	is_bomb = true
	_play_bome_sfx()
	_start_bomb_fx()
	if blast_resolution_started.has_connections():
		blast_resolution_started.emit()
	_bomb_all_enemy()
	signal_bomb_once.emit()
	return true

## 播放音效
func _play_bome_sfx():
	## 播放音效
	SoundManager.play_character_SFX(bomb_sfx, self, area_2d_bomb.global_position if is_instance_valid(area_2d_bomb) else global_position, 3)

## 爆炸特效
func _start_bomb_fx():
	pass

## 炸死所有敌人
func _bomb_all_enemy():
	pass

## 更新爆炸巨剑位置
func update_component_y(move_y:float):
	position.y += move_y
	if is_instance_valid(area_2d_bomb):
		area_2d_bomb.position.y -= move_y
