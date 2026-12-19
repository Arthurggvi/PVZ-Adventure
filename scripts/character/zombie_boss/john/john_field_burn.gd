## 震击与狂暴重力落地共用的全场灼烧。
extends RefCounted
## 当前有效敌我目标的查询入口。
const Context=preload("res://scripts/character/zombie_boss/john/john_combat_context.gd")
## 与原生灼烧同步结束的移动倍率来源。
const BurnHaste=preload("res://scripts/character/zombie_boss/john/john_burn_haste.gd")

## 在 [param context] 中施加 [param duration] 秒灼烧，受影响的僵尸获得 [param speed] 移速倍率。
static func apply(context: Context, duration: float, speed: float = 1.6) -> void:
	if context==null or not context.is_active():return
	for plant: Plant000Base in context.plants(context.game.board.cells()): # 全场植物只受到灼烧。
		if not context.is_active():return
		AdventurePlantNegativeEffects.apply(plant,AdventurePlantNegativeEffects.Kind.BURN,context.boss.get_instance_id(),duration)
	if not context.is_active():return
	for zombie: Zombie000Base in context.game.zombie_manager.all_zombies_1d.duplicate(): # 仅在灼烧生效后给予加速。
		if not context.is_active():return
		if context.valid_target(zombie) and AdventurePlantNegativeEffects.apply(zombie,AdventurePlantNegativeEffects.Kind.BURN,context.boss.get_instance_id(),duration):
			BurnHaste.grant(zombie, speed)

