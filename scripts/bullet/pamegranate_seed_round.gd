## 原生石榴籽挂载冻结弹药回执，原版无转职种子沿用基类。
extends BulletLinear000Base

## 正式单枚弹药来源脚本。
const SeedShot = preload("res://scripts/bullet/pamegranate_shot_context.gd")

## [param bullet_paras] 是正式发射或相位恢复的原生参数。
func init_bullet(bullet_paras: Dictionary):
	super.init_bullet(bullet_paras)
	var shot := attack_source as SeedShot # 回调绑定离手快照，换形后仍能由新弹体继承。
	if shot == null:
		return
	combat_hit_resolved.connect(shot.resolve_hit)
	if shot.excluded > 0:
		exclude_contact(shot.excluded)
		hit_scope = CombatHitScope.new() # 洛基变形或范围命中也必须排除母受害者。
		hit_scope.exclude_identity(shot.excluded)
