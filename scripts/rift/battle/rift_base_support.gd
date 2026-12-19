## 本场功能基座域：只处理实际已占格的功能实体，原生攻击和生产仍使用原组件。
extends RefCounted
class_name RiftBaseSupport

## 当前事件门面；有效功能卡及累计产阳按真实身份登记。
var _p: RiftAffixProgram
var _utilities: Dictionary={}
var _spikes: Dictionary={}
var _sun_claims: Dictionary[String,int]={}
## 功能存在门禁，避免普通阵容每0.2秒重复扫描。
var _has_heal: bool=false
var _has_guard: bool=false
var _has_torch: bool=false
## 治疗每战斗秒，范围防御随实际活体每0.2秒更新。
var _heal_left: float=1.0
var _guard_left: float=0.0

## [param program] 本场权威。
func _init(program: RiftAffixProgram) -> void:
	_p=program

## [param uid] 实际部署身份；只在成功提交原生放置后登记。
func register(uid: String) -> void:
	var base: Dictionary=_p.base_snapshot(uid)
	if base.has("utility"):
		_utilities[uid]=base.utility.duplicate(true)
		_has_heal=_has_heal or base.utility.kind=="heal"
		_has_guard=_has_guard or base.utility.kind=="area_guard"
		_has_torch=_has_torch or base.utility.kind=="torch"
	if int(base.species)==47 and base.has("native_interval"):
		_spikes[uid]=[float(base.native_interval),float(base.native_interval)]

## 只撤销未开战的部署登记，不影响真实阵亡或复生的持久计数。
func unregister_prepared(uid: String) -> void:
	_utilities.erase(uid)
	_spikes.erase(uid)
	_sun_claims.erase(uid)
	_has_heal=false
	_has_guard=false
	_has_torch=false
	for rule: Dictionary in _utilities.values():
		_has_heal=_has_heal or rule.kind=="heal"
		_has_guard=_has_guard or rule.kind=="area_guard"
		_has_torch=_has_torch or rule.kind=="torch"

## [param uid] 生产实体；[param cap] 单张永久卡本场上限；[param value] 原生实际生产值。
func credit_sun(value: int,uid: String,cap: int) -> int:
	if not RiftShotEmitter.is_battle_active(_p.game) or _p.living(uid)==null:
		return 0
	var source: String=_p.loadouts.economic_owner(uid) # 复生和临时复制不刷新永久卡上限。
	var total: int=int(_sun_claims.get(source,0))
	var accepted: int=clampi(value,0,maxi(0,cap-total))
	_sun_claims[source]=total+accepted
	_p.add_sun(accepted)
	return accepted

## [param plant] 功能植株。失能、死亡、冻结时不产生主动功能。
static func available(plant: Plant000Base) -> bool:
	return is_instance_valid(plant) and not plant.is_death and not plant.is_sleeping and not plant.is_cold_frozen() and plant.action_rate()>0.0

## [param delta] 已含游戏倍速的实际物理秒。无功能基座时不扫描场地。
func advance(delta: float) -> void:
	for uid: String in _spikes:
		var plant: Plant047SpikeRock=_p.living(uid) as Plant047SpikeRock
		if not available(plant) or not plant.is_attack:
			continue
		var clock: Array=_spikes[uid]
		clock[1]=float(clock[1])-delta*plant.action_rate()
		while float(clock[1])<=0:
			clock[1]=float(clock[1])+float(clock[0])
			plant.strike()
			if not available(plant):
				break
	if not _has_heal and not _has_guard:
		return
	_heal_left-=delta
	_guard_left-=delta
	if _has_guard and _guard_left<=0:
		_guard_left=0.2
		_refresh_guards()
	if _has_heal and _heal_left<=0:
		_heal_left+=1.0
		_heal_neighbors()

## 相邻治疗只取最强来源，使用真实生命治疗事件，不发出伪造子弹。
func _heal_neighbors() -> void:
	var healing: Dictionary[String,float]={}
	for uid: String in _utilities:
		var rule: Dictionary=_utilities[uid]
		var plant: Plant000Base=_p.living(uid)
		if rule.kind!="heal" or not available(plant):
			continue
		for target: String in _p.neighbors(plant):
			healing[target]=maxf(float(healing.get(target,0)),float(rule.fraction))
	for uid: String in healing:
		var plant: Plant000Base=_p.living(uid)
		if plant!=null:
			plant.hp_component.heal(roundi(plant.hp_component.max_hp*healing[uid]))

## 保护伞只投影范围减伤；原生落物拦截仍归该植物原组件。
func _refresh_guards() -> void:
	var guard: Dictionary[String,float]={}
	for uid: String in _utilities:
		var rule: Dictionary=_utilities[uid]
		var plant: Plant000Base=_p.living(uid)
		if rule.kind!="area_guard" or not available(plant):
			continue
		var targets: Array[String]=_p.neighbors(plant)
		targets.append(uid)
		for target: String in targets:
			guard[target]=maxf(float(guard.get(target,0)),float(rule.fraction))
	for uid: String in _p.plants:
		var plant: Plant000Base=_p.living(uid)
		if plant!=null and plant.hp_component is HpComponentPlant:
			plant.hp_component.area_damage_reduction=float(guard.get(uid,0))

## 是否存在实际部署过的火炬，避免无关弹体建立独立运行态快照。
func has_torch() -> bool:
	return _has_torch

## [param bullet] 原生经过区域的真实弹体；[param uid] 火炬身份；[param fraction] 固有增强倍率。
func torch_pass(bullet: Bullet000Base,uid: String,fraction: float) -> void:
	if available(_p.living(uid)) and bullet is Bullet000NormBase and bullet.bullet_camp==CharacterRegistry.CharacterType.Plant and bullet.payload_augmentation.is_valid():
		bullet.payload_augmentation.call(fraction)
