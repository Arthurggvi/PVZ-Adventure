## 净化只撤销已知可解除的负面状态；保留物种动作、等阶和正向来源。
extends RefCounted
class_name RiftEnemyPurge

## [param zombie] 真实敌人；[param ammo] 当前单场乱流附着账本。
static func apply(zombie: Zombie000Base,ammo: RiftAmmoRuntime) -> void:
	if not RiftEnemyArea.alive(zombie):
		return
	zombie.clear_timed_controls()
	zombie.hp_component.clear_degradation()
	zombie.hp_component.brittleness_stacks=0
	zombie.hp_component.cactus_wound_stacks=0
	zombie.hp_component.damage_reduction.clear_erosion()
	for child: Node in zombie.get_children(): # 只调用原效果自己的清理协议。
		if child is AdventurePeriodicDamageEffect or child is AdventureFreezeChargeEffect or child is AdventureDetonationChargeEffect or child is AdventureSunBeanEffect or child is AdventureFearEffect or child is AdventureSilenceEffect or child is AdventureDeepCold:
			child.clear()
	ammo.purge(zombie.get_instance_id())
