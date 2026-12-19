## 局内背包回归：生产发放、完整快照切换、分页和实际装配行。仅在隔离用户目录执行。
extends Node

const Interior = preload("res://scripts/rift/ui/production/rift_satchel_inventory.gd")
var passed: int = 0
var failed: int = 0

func _ready() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("RIFT_INVENTORY FAIL ", label)
	return ok

func _clone(state: RiftRunState) -> RiftRunState:
	return RiftRunState.decode(state.rules, JSON.parse_string(JSON.stringify(state.to_dict())))

func _grant(state: RiftRunState, count: int, scope: String) -> bool:
	return RiftRewardBundle.apply(state, [
		{"op":"draw_cards","kind":"base","count":count},
		{"op":"draw_cards","kind":"projectile","count":count},
		{"op":"draw_catalog_books","count":count}], scope, "level")

func _fresh(rules: RiftRunRules) -> RiftRunState:
	var state: RiftRunState = RiftRunState.create(rules, SaveProfileIdentity.create_uid(), 19)
	while state != null and state.is_starter_draft():
		if not RiftRunFlow.choose_starter(state, RiftStartProfile.offer_id(state.data.starter_offers[0])):
			return null
	return state

## 直接枚举真实列表节点，而非用第二套库存模拟显示结果。
func _visible_rows(view: RiftInventoryView, kind: String) -> Array:
	var rows: Array = []
	for row: Node in view._collection._list.get_children():
		if row.has_meta("assembly_detail"):
			var model: Dictionary = row.get_meta("assembly_detail")
			if model.get("kind") == kind:
				rows.append(model.index if kind == "book" else model.uid)
	return rows

func _ids(state: RiftRunState, kind: String) -> Array:
	return range(state.data.books.size()) if kind == "book" else state.build.inventory.ids(kind)

func _pages(view: RiftInventoryView, state: RiftRunState, kind: String) -> void:
	view._switch(kind)
	var collection: RiftAssemblyCollection = view._collection
	var expected: Array = _ids(state, kind)
	for sort_mode: int in range(4):
		collection._sort_button.select(sort_mode)
		collection._sort_button.item_selected.emit(sort_mode)
		var seen: Array = []
		var models_ok: bool = true
		for page: int in range(expected.size() + 1):
			var rows: Array = _visible_rows(view, kind)
			seen.append_array(rows)
			for row: Node in collection._list.get_children():
				var model: Dictionary = row.get_meta("assembly_detail", {})
				if model.get("kind") != kind:
					continue
				var correct: Dictionary = RiftAssemblyModel.book(state, int(model.index)) if kind == "book" else RiftAssemblyModel.card(state.build, str(model.uid), view._owners)
				models_ok = models_ok and model == correct
			if collection._next.disabled:
				break
			collection._move(1)
			await get_tree().process_frame
		check(seen.size() == expected.size() and expected.all(func(id): return seen.count(id) == 1), "all unique rows " + kind + " sort " + str(sort_mode))
		check(models_ok, "row facts " + kind + " sort " + str(sort_mode))
		check(collection._pager.text.begins_with(str(expected.size()) + " · "), "actual total " + kind)
		if sort_mode == 0:
			var latest: Array = expected.duplicate()
			latest.reverse()
			check(seen == latest, "recent first " + kind)
		elif sort_mode == 3:
			check(seen == expected, "acquisition order " + kind)
	collection._sort_button.select(0)
	collection._sort_button.item_selected.emit(0)

func _layout(original: RiftRunState, compact: bool) -> void:
	var state: RiftRunState = _clone(original)
	var view := Interior.new()
	view.size = Vector2(1336, 752)
	add_child(view)
	view.setup_run(state, compact)
	view.fit_satchel()
	await get_tree().process_frame
	for kind: String in ["base", "projectile", "book"]:
		await _pages(view, state, kind)
	view._switch("base")
	check(view._collection._page == 0, "category starts at recent page")
	view._switch("book")
	var old_books: Array = state.data.books.duplicate(true)
	var old_cards: Dictionary = state.build.inventory.to_dict()
	var changed: RiftRunState = _clone(state)
	check(_grant(changed, 3, "new-rewards"), "grant next snapshot")
	changed.data.revision += 1
	changed = _clone(changed)
	if not check(changed != null, "decode next snapshot"):
		view.queue_free()
		return
	check(view.update_run(changed), "accept complete snapshot")
	check(view._source == view._collection._source and view._state == changed and view._build == changed.build, "single binding identity")
	check(state.data.books == old_books and state.build.inventory.to_dict() == old_cards, "previous snapshot unmodified")
	check(_visible_rows(view, "book")[0] == changed.data.books.size() - 1, "new books appear first")
	check(view._detail._model == RiftAssemblyModel.book(changed, changed.data.books.size() - 1), "inspector uses latest book")
	await _pages(view, changed, "book")
	await _pages(view, changed, "base")
	await _pages(view, changed, "projectile")
	view._switch("book")
	view._select_item(0)
	var removed: RiftRunState = _clone(changed)
	removed.data.books.remove_at(0)
	removed.data.revision += 1
	check(view.update_run(removed) and view._book == removed.data.books.size() - 1, "consumed book invalidates old index")
	check(view._detail._model == RiftAssemblyModel.book(removed, view._book), "inspector reconciled")
	var empty: RiftRunState = _clone(removed)
	empty.data.books.clear()
	empty.data.revision += 1
	check(view.update_run(empty), "empty book snapshot")
	check(_visible_rows(view, "book").is_empty() and view._detail._model.is_empty() and view._book == -1, "no ghost books")
	check(view._collection._pager.text == "0 · 1/1", "empty count")
	var unrelated: RiftRunState = _fresh(original.rules)
	check(not view.update_run(unrelated) and view._state == empty, "reject different Run")
	check(not view.update_run(changed) and view._state == empty, "reject stale revision")
	view.queue_free()
	await get_tree().process_frame

func _battle(state: RiftRunState) -> void:
	var view := RiftInventoryView.new()
	add_child(view)
	view.setup_battle(state.build, state.build.base_ids()[0])
	check(view._state == null and view._build == state.build, "battle build only")
	check(not view._collection._tabs.has("book") and view._uid == state.build.base_ids()[0], "battle explicit base and no books")
	view._switch("book")
	check(view._kind == "base", "battle rejects absent category")
	check(not view.update_run(state), "battle rejects Run rebind")
	view.queue_free()
	await get_tree().process_frame

## 正式入口负责把仓库成功提交的整份快照传给正在打开的背包。
func _host(state: RiftRunState, production: bool) -> void:
	var host: RiftRunView = RiftProgressView.new() if production else RiftRunView.new()
	add_child(host)
	host.setup()
	host.render(state, false)
	host.show_inventory()
	if not check(is_instance_valid(host._inventory), "host opens actual inventory"):
		host.queue_free()
		return
	var opened: RiftInventoryView = host._inventory
	if production:
		await get_tree().create_timer(0.65).timeout
		check(opened._gesture.enabled,"satchel opening grants interaction only after landing")
	opened._switch("book")
	var next: RiftRunState = _clone(state)
	check(_grant(next, 1, "host-reward"), "host new inventory facts")
	next.data.revision += 1
	host.render(next, false, "", RiftCheckpointRead.Kind.UNAVAILABLE, true)
	check(host._inventory == opened and opened._state == next and opened._build == next.build, "host retains and rebinds existing view")
	check(opened._collection._order.size() == next.data.books.size(), "host new book count")
	host.queue_free()
	await get_tree().process_frame

func _run() -> void:
	if not OS.get_user_data_dir().contains("pvz-rift-inventory-test"):
		printerr("RIFT_INVENTORY refuses non-isolated directory")
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var rules: RiftRunRules = load(RiftModeAccess.RULES)
	var state: RiftRunState = _fresh(rules)
	if not check(state != null and _grant(state, 13, "dense"), "production reward bundle"):
		get_tree().quit(1)
		return
	state = _clone(state)
	if not check(state != null, "initial JSON checkpoint"):
		get_tree().quit(1)
		return
	for compact: bool in [false, true]:
		await _layout(state, compact)
	await _battle(state)
	await _host(_clone(state), false)
	await _host(_clone(state), true)
	print("RIFT_INVENTORY_RESULT passed=", passed, " failed=", failed)
	get_tree().quit(0 if failed == 0 else 1)
