## 单颗投射物的过火引爆预算：直击与溅射对同一承伤者只兑现最高权重，换形保留账本。
extends RefCounted

## 一次直接有效伤害对应的标准引爆贡献。
const DIRECT_WEIGHT: float = 1.0
## 范围溅射只兑现四分之一引爆贡献。
const SPLASH_WEIGHT: float = 0.25
## 已反弹弹体的引爆贡献折半；与命中类型独立。
const REFLECTED_WEIGHT: float = 0.5
## 同一冲击合并代伤后，只为实际承伤者兑现一次附魔。伤害标签与引爆权重彼此独立。
class Contact:
	## 本次直击、溅射和反弹中最高的引爆权重。
	var weight: float = 0.0
	## 已在生命结算中响应过的伤害类型，避免灼火重复触发火焰溅射反应。
	var hit_tags: int = 0

## 已实际兑现的目标身份及最高权重，仅由本颗弹体持有。
var _credited: Dictionary[int, float] = {}

## [param receipt] 必须来自实际生命结算；零伤、重复命中不授予过火状态。
static func valid_receipt(receipt: Variant) -> bool:
	return receipt is Dictionary and int(receipt.get("actual_loss", 0)) > 0 \
		and not receipt.get("duplicate_hit", false) and is_instance_valid(receipt.get("recipient"))

## [param splash] 为溅射而非原生直击；[param reflected] 表示同一弹体已完成反弹。
static func weight(splash: bool, reflected: bool) -> float:
	return (SPLASH_WEIGHT if splash else DIRECT_WEIGHT) * (REFLECTED_WEIGHT if reflected else 1.0)

## [param target_id] 为实际承伤者；[param requested] 是本次最高资格。返回尚未兑现的增量，不重复计数。
func consume(target_id: int, requested: float) -> float:
	var previous: float = _credited.get(target_id, 0.0) # 已兑现权重。
	if requested <= previous:
		return 0.0
	_credited[target_id] = requested
	return requested - previous

## [param receipt] 为真实生命回执，[param contacts] 为本次冲击的承伤身份集合。
## 按 [param requested] 合并引爆权重；[param tags] 让代伤分支继承本次伤害类型。
static func collect(receipt: Variant, contacts: Dictionary[int, Contact], requested: float, tags: int = 0) -> void:
	if not receipt is Dictionary:
		return
	tags |= int(receipt.get("hit_tags", 0))
	for child: Dictionary in receipt.get("transferred_hits", []): # 生命路由可报告多个实际承伤者。
		collect(child, contacts, requested, tags)
	if not valid_receipt(receipt):
		return
	var recipient: Character000Base = receipt.get("recipient") as Character000Base # 最终承担损失的实体。
	if is_instance_valid(recipient):
		var identity: int = recipient.get_instance_id() # 护卫与原碰撞者分别记账。
		if not contacts.has(identity):
			contacts[identity] = Contact.new()
		var contact: Contact = contacts[identity] # 只保存数值，不持有目标节点。
		contact.weight = maxf(contact.weight, requested)
		contact.hit_tags |= tags

## [param infusion] 为已离手的冻结强化；[param ledger] 由同一逻辑弹持有。
## [param contacts] 一次实际冲击的去重结果；不同冲击的引爆权重也不能重复兑现。
static func settle(infusion: RefCounted, ledger: RefCounted, contacts: Dictionary[int, Contact]) -> void:
	if infusion == null:
		return
	for identity: int in contacts: # 每次同步施效前重新核对活体及战局。
		if not infusion.shot.is_active():
			return
		if not is_instance_id_valid(identity):
			continue
		var recipient := instance_from_id(identity) as Character000Base # 前一次附魔可能已清除后续承伤者。
		if is_instance_valid(recipient):
			var contact: Contact = contacts[identity] # 往返命中各自触发灼火，只有引爆词条按整弹去重。
			var delta: float = ledger.consume(identity, contact.weight) if ledger != null else 0.0 # 本弹尚未兑现的权重。
			infusion.after_hit(recipient, delta, contact.hit_tags)
