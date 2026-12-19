## 真实主档、最大批量购买和回滚；仅在隔离测试用户目录运行。
extends RefCounted
const Fault = preload("res://tests/support/save_disk_fault.gd")
const Fixture = preload("res://tests/rift/event_rework_fixture.gd")

static func _submit(repo: RiftRunRepository, state: RiftRunState, op: Callable) -> RiftRunState:
	return repo.transact(str(state.data.run_id), int(state.data.revision), op)

## 仅加速测试房间定位和余额，实际购买、加工、战果均走生产事务。
static func _position(state: RiftRunState, room: int) -> bool:
	state.data.room = room
	state.data.sun = 1000000
	state.refresh_route()
	return true

static func _room(repo: RiftRunRepository, state: RiftRunState, room: int, kind: String) -> RiftRunState:
	state = _submit(repo, state, _position.bind(room))
	if state == null: return null
	for id: String in state.data.route:
		if state.rules.kind_of(id) == kind or (kind == "combat" and RiftRunRules.is_combat(state.rules.kind_of(id))):
			return _submit(repo, state, RiftRunFlow.select_room.bind(id))
	return null

static func _prepare_equipment_fixture(state: RiftRunState) -> bool:
	var count: int=state.build.base_ids().filter(func(uid): return not state.build.sockets(uid).is_empty()).size()
	for _index: int in range(maxi(0,2-count)):
		if Fixture.card(state.build,"base","pea",[],4).is_empty(): return false
	return true

static func run(suite: Node, rules: RiftRunRules) -> RiftRunState:
	if not suite.check(Global.start_profile_services(),"profile services"):
		return null
	Global.save_service.stop_autosave()
	var user: String = "rift-stock-audit-%d" % Time.get_ticks_usec()
	if not suite.check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"real isolated profile"):
		return null
	var repo := RiftRunRepository.new(rules)
	var state: RiftRunState = repo.create()
	if not suite.check(state!=null,"repo create"): return null
	while state.is_starter_draft():
		state = _submit(repo,state,RiftRunFlow.choose_starter.bind(RiftStartProfile.offer_id(state.data.starter_offers[0])))
		if not suite.check(state!=null,"starter committed"): return null
	state = _room(repo,state,3,"shop")
	if not suite.check(state!=null,"guaranteed shop"): return null
	var path: String = Global.save_service._get_save_game_path()
	var backup: String = path+SaveFileStore.BACKUP_SUFFIX
	var before: Dictionary = state.to_dict()
	var disk: String = FileAccess.get_sha256(path)
	for qty: Variant in [0,-1,100,1.5,true]:
		suite.check(_submit(repo,state,RiftRunFlow.room_action.bind("buy",{"slot":0,"quantity":qty}))==null,"reject malformed qty "+str(qty))
	suite.check(repo.current().to_dict()==before and FileAccess.get_sha256(path)==disk,"invalid purchase unchanged")
	if suite.check(Fault.install(backup),"inject purchase IO failure"):
		var rejected: RiftRunState = _submit(repo,state,RiftRunFlow.room_action.bind("buy",{"slot":0,"quantity":99}))
		suite.check(rejected==null and repo.current().to_dict()==before and FileAccess.get_sha256(path)==disk,"99-item IO rollback")
		suite.check(Fault.remove(backup),"restore backup path")
	var initial: Dictionary = {"base":state.build.base_ids().size(),"projectile":state.build.projectile_ids().size(),"book":state.data.books.size()}
	var totals: Dictionary = {"base":0,"projectile":0,"book":0}
	for slot: int in rules.commerce.slots(1).size():
		var offer: Dictionary = RiftShopStock.item(state,slot)
		var old: RiftRunState = state
		var category: String = str(offer.record.kind) if offer.kind=="card" else "book"
		var expected: Dictionary = offer.record
		var existing: Array = state.build.inventory.ids(category) if category!="book" else []
		var prior_books: int = state.data.books.size()
		state = _submit(repo,state,RiftRunFlow.room_action.bind("buy",{"slot":slot,"quantity":99}))
		if not suite.check(state!=null,"max buy slot "+str(slot)): return null
		totals[category] += 99
		if category=="book":
			suite.check(state.data.books.size()==prior_books+99 and state.data.books.slice(prior_books).all(func(book):return book==expected),"99 identical books retained")
		else:
			var gained: Array = state.build.inventory.ids(category).filter(func(uid):return not existing.has(uid))
			suite.check(gained.size()==99 and gained.all(func(uid):return state.build.inventory.card(uid)==expected),"99 independent frozen cards "+category)
		suite.check(int(state.data.sun)==int(old.data.sun)-99*int(offer.price),"exact deduction")
		var frozen: Dictionary = state.to_dict()
		suite.check(_submit(repo,old,RiftRunFlow.room_action.bind("buy",{"slot":slot,"quantity":99}))==null,"stale double submit rejected")
		suite.check(_submit(repo,state,RiftRunFlow.room_action.bind("buy",{"slot":slot,"quantity":1}))==null,"same generation sold slot rejected")
		suite.check(repo.current().to_dict()==frozen,"no duplicate or partial grant")
	suite.check(state.build.base_ids().size()==int(initial.base)+int(totals.base) and state.build.projectile_ids().size()==int(initial.projectile)+int(totals.projectile) and state.data.books.size()==int(initial.book)+int(totals.book),"bulk totals")
	print("BULK_PURCHASE ",JSON.stringify(totals))
	var frozen: Dictionary = state.to_dict()
	suite.check(Global.reload_session_for_current_user(),"actual disk reload")
	suite.check(not repo.is_bound(),"old repo revoked")
	repo=RiftRunRepository.new(rules)
	state=repo.current()
	if not suite.check(state!=null and state.to_dict()==frozen,"disk exact 594 purchases"): return null
	# 同一弹药在两个基座间迁移、出售基座后弹药必须仍在背包。
	var bases: Array[String] = state.build.base_ids().filter(func(uid): return not state.build.sockets(uid).is_empty())
	# 六个真实货位可能恰好全是无弹槽品种。594 件已完成独立对账；
	# 若缺少装配测试前置条件，仅在隔离测试档通过正式仓库添加合法冻结基座。
	if bases.size()<2:
		state=_submit(repo,state,_prepare_equipment_fixture)
		if not suite.check(state!=null,"isolated equipment fixture committed"): return null
		bases=state.build.base_ids().filter(func(uid): return not state.build.sockets(uid).is_empty())
	var ammo: String = state.build.projectile_ids()[0]
	if suite.check(bases.size()>=2,"two slotted bases"):
		for target: String in bases.slice(0,2):
			state=_submit(repo,state,RiftRunFlow.equip.bind(target,0,ammo))
			if not suite.check(state!=null,"equip transfer"): return null
			var owners: Dictionary = RiftAssemblyModel.owner_map(state.build)
			suite.check(owners.has(ammo) and owners[ammo].base==target and state.build.inventory.has_card(ammo,"projectile"),"exclusive equipped ownership")
		var old_count: int=state.build.projectile_ids().size()
		state=_submit(repo,state,RiftRunFlow.room_action.bind("sell_card",{"target":bases[1]}))
		if not suite.check(state!=null,"sell equipped base"): return null
		suite.check(state.build.projectile_ids().size()==old_count and state.build.inventory.has_card(ammo,"projectile") and not RiftAssemblyModel.owner_map(state.build).has(ammo),"selling base returns ammo")
	# 保留同名同品质书的其余副本。
	var prior: Array=state.data.books.duplicate(true)
	prior.remove_at(0)
	state=_submit(repo,state,RiftRunFlow.room_action.bind("sell_book",{"book":0}))
	if not suite.check(state!=null and state.data.books==prior,"sell exactly one book"): return null
	state=_submit(repo,state,RiftRunFlow.leave_room)
	if not suite.check(state!=null,"leave merchant"): return null
	var rich: RiftRunState=state
	state=_room(repo,state,7,"blacksmith")
	if not suite.check(state!=null,"guaranteed forge"): return rich
	var choice: Dictionary={}
	for uid: String in state.build.base_ids()+state.build.projectile_ids():
		for index: int in state.data.books.size():
			var args: Dictionary={"target":uid,"book":index,"affix":-1}
			if not RiftForgePlan.quote(state,"enchant",args).is_empty():
				choice=args
				break
		if not choice.is_empty(): break
	if suite.check(not choice.is_empty(),"find compatible enchant"):
		var books: Array=state.data.books.duplicate(true)
		var book: Dictionary=books.pop_at(int(choice.book))
		var target: String=str(choice.target)
		var affix_index: int=state.build.inventory.card(target).affixes.size()
		state=_submit(repo,state,RiftRunFlow.room_action.bind("enchant",choice))
		if not suite.check(state!=null and state.data.books==books and state.build.inventory.card(target).affixes[affix_index]==book,"install exact book"): return rich
		state=_submit(repo,state,RiftRunFlow.room_action.bind("extract",{"target":target,"affix":affix_index}))
		if not suite.check(state!=null and state.data.books.size()==books.size()+1 and state.data.books.back()==book,"extract returns exactly one book"): return rich
	state=_submit(repo,state,RiftRunFlow.leave_room)
	if not suite.check(state!=null,"leave forge"): return rich
	state=_room(repo,state,8,"combat")
	if not suite.check(state!=null,"real combat room"): return rich
	var receipt:=RiftBattleReceipt.new()
	var old_cards: int=state.build.base_ids().size()+state.build.projectile_ids().size()
	var old_books: int=state.data.books.size()
	var facts: Dictionary={"elapsed_ms":1000,"total":100,"destroyed":100,"ended_at":int(Time.get_unix_time_from_system())}
	var result: RiftRunState=_submit(repo,state,RiftRunFlow.settle_battle.bind(true,state.build.to_dict(),0,{},facts,receipt))
	if not suite.check(result!=null,"actual battle settlement committed"): return rich
	var report: Dictionary=receipt.committed(result)
	suite.check(report.cards.size()==result.build.base_ids().size()+result.build.projectile_ids().size()-old_cards and report.books.size()==result.data.books.size()-old_books,"battle receipt equals saved delta")
	suite.check(_submit(repo,state,RiftRunFlow.settle_battle.bind(true,state.build.to_dict(),0,{},facts))==null,"duplicate victory rejected")
	var final: Dictionary=result.to_dict()
	suite.check(Global.reload_session_for_current_user(),"cold reload after battle")
	var loaded: RiftRunState=RiftRunRepository.new(rules).current()
	suite.check(loaded!=null and loaded.to_dict()==final,"all transaction inventory persisted")
	return rich
