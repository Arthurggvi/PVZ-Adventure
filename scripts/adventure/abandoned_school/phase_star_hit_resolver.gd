## 晨星命中结算：逐发走原生防具路由，命中后才提交下一代派生快照。
extends RefCounted

## 原生与数据弹共用命中顺序和生命路由，具体弹种保留自己的结算钩子。
const HitTransaction = preload("res://scripts/battle/projectiles/combat/projectile_hit_transaction.gd")

const Payload=preload("res://scripts/bullet/repeater_star_payload.gd")

static func resolve(data: Payload,target: Zombie000Base,point: Vector2,direction: Vector2,depth: int,game: MainGameManager) -> void:
	HitTransaction.resolve_linear_zombie(target, data.damage, direction, data.shot.attack_context)
	SoundManager.play_bullet_attack_SFX(SoundManagerClass.TypeBulletSFX.Pea,game,point)
	if data.shot.is_same_battle():
		RepeaterImpactVisual.spawn(game.bullets,data.kind(),point,direction,depth)
	if data.generation==1 and data.shot.is_active() and is_instance_valid(target):
		RepeaterStarFork.split_snapshot(data.parameters,data.damage,null,target,data.shot,1,point)
