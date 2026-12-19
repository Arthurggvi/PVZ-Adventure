## 共享的发射组合工具：只改离手快照，不修改构筑装配、原生时钟或物理。
extends RefCounted
class_name RiftAffixFireCopies

## [param build] 构筑，[param shot] 当前主弹，[param uid] 基座，[param ammo_uid] 弹药。
static func add_seam(build: RiftBattleLoadouts,shot: Dictionary,uid: String,ammo_uid: String) -> void:
	var slots: Array[String]=build.sockets(uid)
	if slots.size()<2 or slots[0].is_empty() or slots[-1].is_empty():
		return
	var opposite: String=slots[-1] if ammo_uid==slots[0] else slots[0] if ammo_uid==slots[-1] else ""
	if not opposite.is_empty():
		RiftAffixShot.add_payload_effect(shot,RiftAffixShot.portable_effect(build.projectile(opposite).get("effects",[])))

## [param payload] 要复制的旧弹，[param release] 本次真实发射坐标与基座弹道。
static func at_release(payload: Dictionary,release: Dictionary) -> Dictionary:
	var child: Dictionary=RiftAffixShot.clean(payload)
	# 当前基座的完整路线与原弹药的固有射程独立，复制不会恢复旧目标或主弹权限。
	RiftShotGeometry.copy_release(child,release,true)
	child["base_armor_mode"]=int(release.get("base_armor_mode",BulletRegistry.AttackMode.Real if child.lobbed else BulletRegistry.AttackMode.Norm))
	child.damage_mode=int(child.ammo_damage_mode) if bool(child.get("explicit_armor_mode",false)) else int(child.base_armor_mode)
	child.factor=float(payload.regular_factor)
	child.source_plant=release.source_plant # 治疗等归属当前真实复制者，不再指向被镜像母株。
	child.base_uid=release.base_uid
	# 镜像保留被复制弹药的被动规则，但基座资格归于实际发射者。
	for key: String in ["focus", "lifesteal", "kill_reset", "bounty"]:
		child.classic_impact.erase(key)
		if release.get("classic_impact",{}).has(key):
			child.classic_impact[key] = release.classic_impact[key]
	return child

## [param p] 战场，[param shot] 冻结主弹，[param source_lane] 实际发射行。在安全物理步向相邻行发射。
static func fork(p: RiftAffixProgram,shot: Dictionary,source_lane: int) -> void:
	var candidates: Array[Character000Base] = p.targets.nearby(shot.root_world, float(shot.pitch) * 12.0, int(shot.statuses), {}) # 每次分岔只进行一次合法目标查询。
	for offset: int in [-1,1]: # 从原真实弹口向有目标的相邻行发射。
		var lane: int=source_lane+offset
		if lane<0 or lane>=p.game.board.extent.x:
			continue
		for target: Character000Base in candidates:
			if target.lane==lane:
				var child: Dictionary=RiftAffixShot.derive(shot,p.game,shot.root_world,Vector2.RIGHT)
				RiftAffixShot.aim(child,p.game,shot.root_world,target,bool(shot.lobbed))
				child.erase("track_target") # 普通分岔保持直射或原生抛射，不自动获得追踪。
				child.pierce = shot.pierce
				child.range_px = shot.range_px
				child.damage_mode = shot.damage_mode
				child.parameters[Bullet000NormBase.E_InitParasAttr.IsActivateLane]=true
				p.emit_shot(child)
				break

## [param p] 战场，[param previous] 各基座上一真实轮次，[param uid] 镜像来源，[param last] 本轮离手几何。
static func mirror(p: RiftAffixProgram,previous: Dictionary,uid: String,last: Dictionary) -> void:
	var plant: Plant000Base=p.living(uid)
	if plant==null:
		return
	var cell: PlantCell=p.game.board.right_of(plant.plant_cell) # 使用真实前方拓扑。
	if cell==null:
		return
	for other: String in p.neighbors(plant):
		if p.living(other).plant_cell==cell:
			for shot: Dictionary in previous.get(other,[]):
				p.emit_shot(at_release(shot,last))
			return
