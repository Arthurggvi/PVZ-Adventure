## 普通直射弹沿用正式生命入口、动态来源词条和独立命中反馈。
extends RefCounted

## 原生与数据弹共用命中顺序和生命路由，具体弹种保留自己的结算钩子。
const HitTransaction = preload("res://scripts/battle/projectiles/combat/projectile_hit_transaction.gd")

const Flight = preload("res://scripts/adventure/abandoned_school/phase_pea_flight.gd")
const Audit = preload("res://scripts/adventure/abandoned_school/phase_pea_hit_audit.gd")
const Impacts = preload("res://scripts/fx/bullet_effect/pea_impact_pool.gd")
var audit := Audit.new()

## 返回几何是否可继续复用；未知监听、阶段变化、致死等同步副作用必定失效。
func resolve(shot: Flight, target: Zombie000Base, point: Vector2, game: MainGameManager, impacts: Impacts) -> bool:
	var has_impact: bool=shot.impact.is_valid()
	var receipt: Variant = {} if has_impact else null # 无附带控制的普通弹仍省略命中快照。
	var reusable: bool = not has_impact and audit.can_reuse(target, game)
	var stage: int = target.hp_stage_change_component.curr_hp_stage if reusable else -1
	var casualty: Zombie000Base = HitTransaction.resolve_linear_zombie(target, shot.damage, shot.direction, shot.context, receipt) # 致死会令索引缓存失效。
	if has_impact:
		HitTransaction.dispatch_impact(shot.impact, receipt, true)
	SoundManager.play_bullet_attack_SFX(SoundManagerClass.TypeBulletSFX.Pea, game, point)
	if is_instance_valid(target) and is_instance_valid(target.hurt_box_component) and Bullet000NormBase.claim_dense_pea_feedback(target, shot.finisher):
		impacts.present(Vector2(target.hurt_box_component.global_position.x, point.y), shot.lane)
	return reusable and casualty == null and is_instance_valid(target) and not target.is_death and not target.is_queued_for_deletion() and is_instance_valid(target.hp_stage_change_component) and target.hp_stage_change_component.curr_hp_stage == stage
