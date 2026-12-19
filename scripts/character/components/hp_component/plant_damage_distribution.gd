## 植物多承伤分配的统一入口。先解析原生全额保护，再可选拆分原始伤害；每份仍由真实生命组件结算。
extends RefCounted
class_name PlantDamageDistribution

## [param victim] 原目标生命，[param primary] 主伤，[param mode] 原分流，[param drop]、[param sfx]、[param extra_drop] 表现选项；
## [param bonus]、[param cap] 同击附伤及上限；[param receipt] 原目标回执，[param scope] 同击归因与资格。
static func apply(victim: HpComponentPlant,primary: int,mode: BulletRegistry.AttackMode,drop: bool,sfx: bool,extra_drop: bool,bonus: int,cap: int,receipt: Variant,scope: CombatHitScope) -> void:
	if scope != null and not scope.permits_target(victim.owner_character):
		HpComponent.reset_hit_receipt(receipt, victim.owner_character)
		return
	var impact: CombatHitScope.PlantImpact=scope.plant_impact if scope!=null else CombatHitScope.PlantImpact.DIRECT
	if not victim.is_damage_immune() and (Plant038UmbrellaLeaf.absorb_blast(victim.owner_character as Plant000Base, scope) or victim.try_plantern_blast(scope)):
		HpComponent.reset_hit_receipt(receipt,victim.owner_character)
		return
	if transfer_shell(victim,primary,mode,drop,sfx,extra_drop,bonus,cap,receipt,scope):
		return
	var recipient: HpComponentPlant=victim._impact_recipient(impact) if not victim.is_damage_immune() else victim
	if recipient==null:
		HpComponent.reset_hit_receipt(receipt,victim.owner_character)
		return
	var guard: HpComponentPlant=share_guard(victim,scope) if recipient==victim else null
	if guard==null:
		recipient._receive_plant_hit(primary,mode,drop,sfx,extra_drop,bonus,cap,receipt,scope)
		return
	# 拆分原始容量，格挡/易伤/减伤分别作用于真正承伤者。单次附伤上限也按比例拆分。
	var fraction: float=clampf(guard.share_rear_fraction,0.0,1.0)
	var shared_primary: int=floori(maxi(0,primary)*fraction)
	var shared_bonus: int=floori(maxi(0,bonus)*fraction)
	if shared_primary+shared_bonus<=0:
		victim._receive_plant_hit(primary,mode,drop,sfx,extra_drop,bonus,cap,receipt,scope)
		return # 不以零伤害占用护卫同击资格。
	var shared_cap: int=-1 if cap<0 else floori(cap*fraction)
	var origin: CombatHitScope=scope if scope!=null else CombatHitScope.for_plant_attack(null,impact)
	var guard_scope: CombatHitScope=origin.plant_transfer_branch(true)
	var transferred: Dictionary={}
	guard._receive_plant_hit(shared_primary,mode,drop,sfx,extra_drop,shared_bonus,shared_cap,transferred,guard_scope)
	victim._receive_plant_hit(primary-shared_primary,mode,drop,sfx,extra_drop,bonus-shared_bonus,cap-shared_cap if cap>=0 else -1,receipt,scope)
	append_transfer(receipt,transferred)

## [param victim] 原目标，[param scope] 本击资格。仅在原目标及实际前方护卫都可承伤时拆分，不凭空丢失伤害。
static func share_guard(victim: HpComponentPlant,scope: CombatHitScope) -> HpComponentPlant:
	if victim.is_damage_immune() or (scope!=null and (not scope.allow_plant_transfer or not scope.can_claim(victim.owner_character))):
		return null
	var plant: Plant000Base=victim.owner_character as Plant000Base
	if plant==null or not plant.is_inside_tree():
		return null
	for occupied: PlantCell in plant.battle_placement_cells:
		if not is_instance_valid(occupied) or occupied.board==null:
			continue
		var guard: HpComponentPlant=HpComponentPlant._guard_in(occupied.board.right_of(occupied),plant)
		if guard!=null and guard.share_rear_fraction>0.0 and (scope==null or scope.can_claim(guard.owner_character)):
			return guard
	return null

## [param recipient] 真实代偿者；[param amount] 原目标防护后仍致死的本体伤害；
## [param scope] 原同击身份，[param receipt] 原目标回执。代偿者进入自己的原生防护，不再递归转移。
static func transfer_lethal(recipient: HpComponentPlant,amount: int,scope: CombatHitScope,receipt: Variant) -> bool:
	if recipient==null or amount<=0 or recipient.is_death or (scope!=null and (not scope.allow_plant_transfer or not scope.can_claim(recipient.owner_character))):
		return false
	var origin: CombatHitScope=scope if scope!=null else CombatHitScope.for_plant_attack(null)
	var result: Dictionary={}
	recipient._receive_plant_hit(amount,BulletRegistry.AttackMode.Norm,true,false,true,0,-1,result,origin.plant_transfer_branch(false))
	append_transfer(receipt,result)
	return true

## [param receipt] 原目标真实回执，[param transferred] 独立受击份额。保持旧单一承伤字段，不把别人损失算给原目标。
static func append_transfer(receipt: Variant,transferred: Dictionary) -> void:
	if not receipt is Dictionary or transferred.is_empty():
		return
	if not receipt.has("transferred_hits"):
		receipt["transferred_hits"]=[]
	receipt.transferred_hits.append(transferred)

## A live shell fully redirects each original host hit at twice raw capacity.
## The original host is claimed once; the independent shell branch is not recursively routed.
static func transfer_shell(victim: HpComponentPlant,primary: int,mode: BulletRegistry.AttackMode,drop: bool,sfx: bool,extra_drop: bool,bonus: int,cap: int,receipt: Variant,scope: CombatHitScope) -> bool:
	if victim.is_damage_immune() or (scope!=null and not scope.allow_plant_transfer):
		return false
	var shell: HpComponentPlant=HpComponentPlant.shell_guard_for(victim.owner_character as Plant000Base)
	if shell==null or shell.shell_transfer_multiplier<=0.0 or shell.is_death:
		return false
	HpComponent.reset_hit_receipt(receipt,victim.owner_character)
	if scope!=null and not scope.try_claim(victim.owner_character):
		return true
	var origin: CombatHitScope=scope if scope!=null else CombatHitScope.for_plant_attack(null)
	var branch: CombatHitScope=origin.plant_transfer_branch(true)
	# Host and shell are two original target identities; a shared area hit may strike both.
	branch._claim_once=false
	var multiplier: float=shell.shell_transfer_multiplier
	var transferred: Dictionary={}
	shell._receive_plant_hit(roundi(primary*multiplier),mode,drop,sfx,extra_drop,roundi(bonus*multiplier),-1 if cap<0 else roundi(cap*multiplier),transferred,branch)
	append_transfer(receipt,transferred)
	return true