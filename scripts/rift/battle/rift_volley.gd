## 基座发射几何。取弹与动画刻点独立；原生弹口、行和目标继续作为权威。
extends RefCounted
class_name RiftVolley

## [param attack] 离树武器；[param base] 基座定义。未知发射拓扑拒绝安装。
static func is_compatible(attack: AttackComponentBulletBase,base: Dictionary) -> bool:
	if attack==null or (base.get("trajectory")=="lob")!=(attack is AttackComponentBulletPultBase):
		return false
	var topology: String=str(base.get("topology",""))
	if (attack is AttackComponentBulletThreePea)!=(topology=="lanes") or (attack is AttackComponentBulletTrack)!=(topology=="tracking"):
		return false
	if attack is AttackComponentBulletPultBase and (base.emission_sites.size()!=1 or RiftLobPresentation.carrier_for(attack)==null):
		return false
	var detect: DetectComponent=attack.get_node_or_null(attack.detection_path) as DetectComponent
	if detect==null:
		return false
	var directions: int=0 # 原生检测区定义实际发射方向。
	for child: Node in detect.get_children():
		if child is Area2D:
			directions+=1
	for site: int in base.emission_sites:
		var marker: int=0 if topology=="lanes" else site
		if marker>=attack.markers_2d_bullet.size() or site>=directions or not is_instance_valid(attack.markers_2d_bullet[marker]):
			return false
	return not base.emission_sites.is_empty()

## [param attack] 真实离手组件；[param base] 固定几何；[param selected] 冻结取弹；[param batch] 本刻点实际逻辑位。
static func capture(attack: AttackComponentBulletBase,base: Dictionary,selected: Array[String],batch: Array,sites: Array[int]=[]) -> Array[Dictionary]:
	var result: Array[Dictionary]=[] # 只返回本刻点的真实非空弹。
	var lob: RiftLobPresentation=RiftLobPresentation.for_attack(attack)
	var topology: String=str(base.get("topology",""))
	for index: int in batch:
		if selected[index].is_empty():
			continue
		var site: int=int(base.emission_sites[sites[index] if not sites.is_empty() else index])
		var marker: int=0 if topology=="lanes" else site
		var origin: Vector2=lob.release_origin() if lob!=null else attack.markers_2d_bullet[marker].global_position
		var heading: Vector2=attack.detect_component.ray_area_direction[site]
		var entry: Dictionary={"index":index,"uid":selected[index],"origin":origin,"parameters":attack.get_bullet_paras(origin,heading)}
		if RiftShotGeometry.configure(entry,attack,topology,site):
			result.append(entry)
	return result
