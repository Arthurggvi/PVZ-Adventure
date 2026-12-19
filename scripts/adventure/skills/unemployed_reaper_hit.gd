## 冥镰几种落刀的共同战斗入口，保留原生受击、代伤与灼烧的归属。
extends RefCounted

## 返回 [param context] 当前可挂载演出的战场爆炸层，供同一棋盘上所有镰刀效果共用。
static func visual_host(context: CharacterSkillContext) -> Node2D:
	if context == null or not context.is_active():
		return null
	var host: Node2D = context.game.bombs # 随场景释放的前景层。
	return host if is_instance_valid(host) and host.is_inside_tree() and not host.is_queued_for_deletion() else null

## 在 [param battle] 以 [param damage] 打击 [param target]。僵王的基础切伤先乘 [param boss_scale]。
## [param scope] 由一次独立刀锋共享，[param receipt] 是本次循环独占临时容器。
## 正实际损失才为真实承伤单位施加 [param burn_seconds]，并返回是否实际扣损。
static func apply(battle: RepeaterShotContext, target: Character000Base, damage: int, burn_seconds: float,
		scope: CombatHitScope, receipt: Dictionary, boss_scale: float = 1.0) -> bool:
	var raw: int = roundi(float(damage) * boss_scale) if target is ZB000Base else damage # 僵王继续走原防御与减伤。
	receipt.clear()
	target.be_attacked_bullet(raw, BulletRegistry.AttackMode.Norm, true, false, 0, -1, receipt, scope)
	var loss: int = int(receipt.get("actual_loss", 0)) # 真实防具或本体的损失均可引燃。
	var recipient: Variant = receipt.get("recipient") # 保护转移、同步阵亡等情况下以原生回执为准。
	if loss > 0 and burn_seconds > 0.0 and is_instance_valid(recipient) and battle.is_active():
		UnemployedReaperBurn.ignite(recipient, battle, burn_seconds)
	return loss > 0
