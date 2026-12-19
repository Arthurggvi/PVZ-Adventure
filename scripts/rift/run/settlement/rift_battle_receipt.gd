## 单场奖励的只读记录器。随一次仓库候选事务创建，只有仓库成功落盘后才发布回执。
extends RefCounted
class_name RiftBattleReceipt

## 战果纯数据，不保存游戏节点、纹理或可变库存。
var _data: Dictionary = {}
## 入账前的原卡星级，稳定 UID 区分同品种的多次实际抽取。
var _stars: Dictionary = {}
## 奖励阶段之间上次观察到的真实余额（此时尚未推进房间）。
var _sun: int = 0
var _xp: int = 0
## 入账前书目数，合法战果只向原书目追加。
var _book_count: int = 0
## 结算前原始容量和常驻胜利收入。
var _capacity: int = 0
var _bonus: int = 0
## 本次已签贷款的剩余次数和每次实际还款。
var _loan_left: int = 0
var _loan_amount: int = 0

## [param state] 原仓库候选，[param victory] 真实战果，[param boss] 本场房间类型。
func begin(state: RiftRunState, victory: bool, boss: bool) -> void:
	_sun = int(state.data.sun)
	_xp = int(state.data.xp)
	_capacity = state.build.capacity_limit
	_bonus = int(state.data.bonus_sun)
	_book_count = state.data.books.size()
	var loan: Dictionary = state.data.get("event_contracts", {}).get("loan", {}) # 入场时实际签署的分期。
	_loan_left = int(loan.get("left", 0))
	_loan_amount = int(loan.get("amount", 0))
	var ids: Array[String] = state.build.base_ids() # 两类永久 UID 共用同一结算前索引。
	ids.append_array(state.build.projectile_ids())
	for uid: String in ids:
		_stars[uid] = int(state.build.inventory.card(uid).stars)
	_data = {"victory":victory, "boss":boss, "floor":int(state.data.floor), "room":int(state.data.room),
		"room_kind":str(state.room_definition().kind), "lives_before":int(state.data.lives),
		"sun_before":_sun, "xp_before":_xp, "xp":0, "xp_parts":{"room":0,"bundle":0},
		"sun_parts":{"room":0,"field":0,"bounty":0,"interest":0,"bundle":0,"contract_income":0,"repayment":0}}

## [param state] 已实际兑现经典奖励，[param classic] 来源战斗的已校验击杀账。
func after_classic(state: RiftRunState, classic: Dictionary) -> void:
	var earned: int = int(state.data.sun) - _sun # 经典经济只入账赏金与利息。
	_data.sun_parts.bounty = int(classic.get("bounty", 0))
	_data.sun_parts.interest = earned - int(_data.sun_parts.bounty)
	_sun = int(state.data.sun)

## [param state] 已入账本房基础奖励，[param field_sun] 同一提交中的真实战场收益。
func after_room_reward(state: RiftRunState, field_sun: int) -> void:
	_data.sun_parts.field = field_sun
	_data.sun_parts.room = int(state.data.sun) - _sun - field_sun
	_data.xp_parts.room = int(state.data.xp) - _xp
	_sun = int(state.data.sun)
	_xp = int(state.data.xp)

## [param state] 随机奖励已实际发放。此刻记录经验，之后的推进/升级不参与本场获得量。
func after_bundle(state: RiftRunState) -> void:
	_data.sun_parts.bundle = int(state.data.sun) - _sun
	_data.xp_parts.bundle = int(state.data.xp) - _xp
	_data.xp = int(_data.xp_parts.room) + int(_data.xp_parts.bundle)
	_sun = int(state.data.sun)

## [param state] 已成功落盘的同一候选，终局主档奖励在仓库发布阶段生成。
func committed(state: RiftRunState) -> Dictionary:
	var loan: Dictionary = state.data.get("event_contracts", {}).get("loan", {}) # 观察本次胜利实际消耗的合同期数。
	if _data.victory and _loan_left > 0 and int(loan.get("left", 0)) < _loan_left:
		_data.sun_parts.repayment = -_loan_amount
	_data.sun_parts.contract_income = int(state.data.sun) - _sun - int(_data.sun_parts.repayment)
	_data["sun_after"] = int(state.data.sun)
	_data["sun"] = int(state.data.sun) - int(_data.sun_before)
	_data["xp_after"] = int(state.data.xp)
	_data["lives_after"] = int(state.data.lives)
	_data["terminal"] = state.data.phase == RiftRunState.FINISHED
	_data["end_reason"] = str(state.data.result)
	_data["next_phase"] = str(state.data.phase)
	_data["capacity_delta"] = state.build.capacity_limit - _capacity
	_data["bonus_sun_delta"] = int(state.data.bonus_sun) - _bonus
	_data["payout"] = state.data.get("payout_receipt", {}).duplicate(true) if bool(_data.terminal) else {}
	_data["cards"] = []
	_data["upgrades"] = []
	var ids: Array[String] = state.build.base_ids() # 只返回确实增加的实例或改变过星级的本体。
	ids.append_array(state.build.projectile_ids())
	for uid: String in ids:
		var card: Dictionary = state.build.inventory.card(uid) # 完整的规范化卡实例。
		if not _stars.has(uid):
			_data.cards.append(_item(state.build, uid, card))
		elif int(card.stars) != int(_stars[uid]):
			var change: Dictionary = _item(state.build, uid, card) # 本场实际发生的原卡成长。
			change.merge({"from_stars":int(_stars[uid]), "to_stars":int(card.stars)})
			_data.upgrades.append(change)
	_data["books"] = []
	var catalog: RiftAffixCatalog = state.build.catalog.affix_catalog # 本局真实书目和品质目录。
	for index: int in range(_book_count, state.data.books.size()):
		var book: Dictionary = state.data.books[index] # 不去重，每次实际发放均占一项。
		var id: String = str(book.id) # 实际书目身份。
		var grade: int = int(book.quality) # 内部档位从零起。
		_data.books.append({"id":id, "quality":grade, "grades":catalog.quality_count(id),
			"name":str(catalog.definition_for(id).name), "label":catalog.book_label(book),
			"detail":str(RiftAssemblyAffix.describe(catalog, book, "").plain), "score":catalog.book_score(id, grade), "icon_key":"book"})
	return _data

## [param build] 已持久化构筑，[param uid] 稳定身份，[param card] 库存中该实例的完整记录。
static func _item(build: RiftBuildState, uid: String, card: Dictionary) -> Dictionary:
	return {"uid":uid, "kind":str(card.kind), "definition":str(card.definition), "name":RiftCardText.name_for(build, card),
		"icon_key":RiftUiArt.card_key(build, card), "score":int(card.score), "stars":int(card.stars),
		"detail":RiftCardText.detail(build, card, true), "instance":card}
