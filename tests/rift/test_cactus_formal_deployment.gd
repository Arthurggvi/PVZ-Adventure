## 正式仓库与原生触屏。覆盖白天四星圣盾快装、泳池单槽荆棘两次玩家报告。
extends Node
## 单次查看允许的尺寸通知上限。仅用来让回归测试在旧版的重排循环中安全报错。
const RESIZE_LIMIT := 32

## 两种装配的失败断言总数，非零时让进程失败。
var fails: int=0
## 实际完成的成功断言总数。
var passes: int=0

## 让验证节点跨正式战场换场存活，并在备战暂停时继续接收帧。
func _ready() -> void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

## 按 [param label] 记录 [param ok]，返回原结果供前置失败时提前结束。
func check(ok: bool,label: String) -> bool:
	if ok:
		passes+=1
		print("PASS ",label)
	else:
		fails+=1
		printerr("FAIL ",label)
	return ok

## 等待 [param n] 个渲染帧，让输入回执和布局进入稳定状态。
func _frames(n: int=3) -> void:
	for i: int in n: # 当前帧序号。
		await get_tree().process_frame

## 在 [param build] 中按 [param kind] 和 [param id] 发放卡片，返回可持久化身份。
## [param slots] 为弹槽数，[param limit] 为词条上限，[param affixes] 为实际附魔。
func _card(build: RiftBuildState,kind: String,id: String,slots: int,limit: int,affixes: Array) -> String:
	var table: Dictionary=build.catalog.bases if kind=="base" else build.catalog.projectiles # 对应类别的正式定义表。
	var entry: Dictionary={"kind":kind,"definition":id,"stars":0,"affix_limit":limit,"affixes":affixes,"score":RiftRarity.instance_score(table[id],slots,limit)} # 冻结构筑数据，星级另行提升。
	if kind=="base":
		entry["slot_count"]=slots
		entry["fire_strategy"]="serial"
	var uid: String=build.inventory.grant_frozen(entry) # 后续装备和部署沿用同一实例。
	if kind=="base": build.initialize_slots(uid)
	return uid

## 在 [param view] 的逻辑坐标 [param at] 注入触点，[param pressed] 区分按下与松手。
func _touch(view: Viewport,at: Vector2,pressed: bool) -> void:
	var e:=InputEventScreenTouch.new() # 使用第零指和窗口坐标。
	e.index=0
	e.position=view.get_final_transform()*at
	e.pressed=pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

## 将 [param view] 的同一触点从 [param from] 拖到 [param to]，两端均为视口逻辑坐标。
func _move(view: Viewport,from: Vector2,to: Vector2) -> void:
	var e:=InputEventScreenDrag.new() # 位置和位移各自经过视口缩放。
	e.index=0
	e.position=view.get_final_transform()*to
	e.relative=view.get_final_transform().basis_xform(to-from)
	Input.parse_input_event(e)
	Input.flush_buffered_events()

## [param rt] 松手后应只投影 [param uid] 的预览，再在落点显示详情。[param emulate] 为真时还会生成模拟鼠标事件。
## 旧版浮签在同一帧中反复切换宽度，超过上限时主动收签并让断言失败。
func _check_drop_inspection(rt: RiftBattleRuntime, uid: String, emulate: bool) -> void:
	var hud: RiftBattleHud = rt._panel # 正式战场的查看与卡栏宿主。
	var tip := hud._tip # 本场共用的真实阅读控件。
	var changes := [0] # 观察同一次展示期间的尺寸通知。
	var watch := func(): # 仅用于阻断测试中的无限重排。
		changes[0] += 1
		if changes[0] == RESIZE_LIMIT:
			tip.dismiss()
	tip.resized.connect(watch)
	await _frames(5)
	check(rt._preview._markers.has(uid) and not hud._touch_session.active() and rt._effects.program.plants.is_empty(),"real touch presentation "+str(emulate))
	check(hud._header.roster.token_for(uid) == null and not hud._header.roster._held, "source token released and removed")
	if emulate:
		check(bool(Global.global_game_state.adventure_state.tutorial_steps.get("rift_deploy",false)),"formal first deployment tutorial persisted")
	var point := hud._port.cell_center(hud._build.cell_for(uid)) # 松手所在的真实地块中心。
	var touch := not emulate or DisplayServer.get_name() != "headless" # 图形窗口的鼠标由系统控制，改用原生长按。
	var path := "long press" if touch else "emulated hover" # 区分自动悬停与主动查看。
	var detail := RiftBattlePlantInfo.for_uid(hud._port, uid) # 当前部署身份的真实弹槽、星级与词条。
	if touch:
		_touch(hud.get_viewport(), point, true)
	var deadline := Time.get_ticks_msec() + 1800 # 等待真实交互门槛和低频采样，不主动调用浮签。
	while changes[0] < RESIZE_LIMIT and Time.get_ticks_msec() < deadline:
		# 实体鼠标可同时悬停在其他卡片上，不得把先弹出的卡栏说明当成棋盘长按已生效。
		if tip.visible and tip._source_card == detail.detail and (not touch or hud._pointer._consumed):
			break
		await get_tree().process_frame
	await _frames(4)
	var rect := tip.get_global_rect() # 初次排版后继续停留，防止跨帧来回伸缩。
	var stable: int = changes[0] # 正文动画不需要改变外框。
	await _frames(6)
	tip.resized.disconnect(watch)
	check(changes[0] < RESIZE_LIMIT and changes[0] == stable and tip.get_global_rect() == rect, path + " layout settles")
	check(tip.visible and tip._source_card == detail.detail and (not touch or hud._pointer._consumed) and rect.has_area() and hud.get_viewport_rect().encloses(rect), path + " shows equipped card inside viewport")
	if touch:
		_touch(hud.get_viewport(), point, false)

## [param hud] 同一浮签从 [param uid] 的长卡片切到 [param enemy] 的短说明，触屏阅读不得拖动地块。
func _check_reading(hud: RiftBattleHud, uid: String, enemy: Zombie000Base) -> void:
	var tip := hud._tip # 玩家悬停、长按和滚动共用同一实例。
	var view := hud.get_viewport() # 通过真实触屏输入分发，不直接调用阅读控制器。
	var bounds := hud.get_viewport_rect() # 在中间和右下两个锚点验证可见范围。
	var cell := hud._build.cell_for(uid) # 翻阅长文前的阵型。
	var data := RiftBattlePlantInfo.for_uid(hud._port, uid) # 保留实际卡片，增加需要自动换行的长文。
	data.body = "装备详情\n" + "当前弹槽已装入寒冰豌豆，首击由圣盾抵消。".repeat(32)
	hud._inspect(data, Rect2(bounds.get_center(), Vector2(16,16)))
	await _frames(5)
	var bar := tip._scroll.get_v_scroll_bar() # 滚动范围与实际排版后的正文高度一致。
	check(tip.visible and tip._long and bar.visible and bar.max_value > bar.page and bounds.encloses(tip.get_global_rect()), "long card scrolls inside viewport")
	var from := tip._scroll.get_global_transform_with_canvas() * (tip._scroll.size * 0.6) # 从正文中部向上滑动。
	var to := from - Vector2(0,48) # 逻辑像素位移。
	_touch(view,from,true)
	_move(view,from,to)
	_touch(view,to,false)
	await _frames(2)
	check(tip._scroll.scroll_vertical > 0 and hud._build.cell_for(uid) == cell and not hud._touch_session.active(), "touch scroll keeps formation")
	tip._scroll.scroll_vertical = ceili(bar.max_value)
	await _frames(2)
	check(absf(tip._body.get_global_rect().end.y - tip._scroll.get_global_rect().end.y) <= 1.0, "last wrapped line reachable")
	hud._inspect(hud._port.enemy_info(enemy), Rect2(bounds.end - Vector2(22,22), Vector2(16,16)))
	await _frames(5)
	check(tip.visible and not tip._long and not bar.visible and not tip._card.visible and tip._scroll.scroll_vertical == 0, "short enemy detail clears previous card and scroll")
	check(tip.mouse_filter == Control.MOUSE_FILTER_IGNORE and bounds.encloses(tip.get_global_rect()), "short detail fits corner and passes input")
	tip.dismiss()

## 只允许在隔离档运行，任一装配失败即输出失败状态。
func _run() -> void:
	if not check(OS.get_user_data_dir().contains("rift-cactus-formal-audit"),"isolated profile"):
		get_tree().quit(2); return
	if not check(Global.start_profile_services(),"profile services"):
		get_tree().quit(2); return
	Global.save_service.stop_autosave()
	await _battle(true)
	if fails == 0:
		await _battle(false)
	print("CACTUS_FORMAL_RESULT passes=",passes," failures=",fails)
	get_tree().quit(int(fails>0))

## [param shield] 为真时使用八容量白天关，另一局保留七容量泳池对照。每局独占首次部署教学。
func _battle(shield: bool) -> void:
	print("LOADOUT ", "shield" if shield else "thorns")
	var user: String="rift-cactus-%d"%Time.get_ticks_usec() # 每局使用独立玩家，不继承上一局的教学进度。
	if not check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"isolated actual profile"):
		get_tree().quit(2); return
	Global.global_game_state.adventure_state.quests.facts["rift_layer"]=true
	var rules: RiftRunRules=load(RiftModeAccess.RULES) # 正式入口当前使用的旅程规则。
	var repo:=RiftRunRepository.new(rules) # 负责整局持久化及回读。
	if not check(repo.is_formal(),"formal entry"):
		get_tree().quit(2); return
	var state: RiftRunState=repo.create() # 完成真实起手选择后替换为报告中的库存。
	while state!=null and state.is_starter_draft():
		state=repo.transact(str(state.data.run_id),int(state.data.revision),RiftRunFlow.choose_starter.bind(RiftStartProfile.offer_id(state.data.starter_offers[0])))
	if not check(state!=null,"committed starter"):
		get_tree().quit(2); return
	var build:=RiftBuildState.new(rules.build_catalog,false,int(state.data.seed)) # 只在本局发放指定卡片。
	build.capacity_limit=8 if shield else 7
	var tall: String # 两次报告的高坚果位置不同。
	var cactus: String # 当前局唯一的单槽仙人掌身份。
	if shield:
		cactus = _card(build,"base","cactus",1,1,[{"id":"classic_shield","quality":0}])
		check(build.inventory.set_stars(cactus,4),"four star shield cactus")
		tall = _card(build,"base","tallnut",0,0,[])
		_card(build,"base","pea",1,0,[])
		_card(build,"base","lob_probe",3,0,[])
		_card(build,"projectile","pea",0,0,[])
	else:
		tall = _card(build,"base","tallnut",0,0,[])
		cactus = _card(build,"base","cactus",1,1,[{"id":"classic_thorns","quality":0}])
	var ammo: String=_card(build,"projectile","ice_pea",0,0,[]) # 两组均装入唯一弹槽。
	if not check(not tall.is_empty() and not cactus.is_empty() and not ammo.is_empty() and build.try_equip(cactus,0,ammo),"exact inventory and equipped ice"):
		get_tree().quit(2); return
	if not check(int(build.inventory.loadout_capacity(cactus,build.sockets(cactus)).total)==5,"combined capacity five"):
		get_tree().quit(2); return
	state.build=build
	if not check(repo._persist(state),"persist and decode exact inventory"):
		get_tree().quit(2); return
	state=repo.current()
	if not check(state!=null,"decoded saved build"):
		get_tree().quit(2); return
	build=state.build
	var catalog: RiftBuildCatalog=build.catalog # 存档回读后的敌人和词条定义。
	var encounter:=RiftEncounterDefinition.new() # 白天即刻待命路障，泳池保留原延时出怪。
	encounter.encounter_id=&"test.formal.cactus"
	encounter.auto_lily=not shield
	encounter.enemies=[{"species":3 if shield else 1,"lane":3 if shield else 0,"offset":0,"time":0.0 if shield else 40.0,"tier":"base","affixes":[]}]
	encounter=encounter.freeze(7,catalog.enemy_threat,catalog.enemy_affixes)
	var map_name := "adventure_01_day" if shield else "adventure_03_pool" # 正式地形和原生地块。
	var level: ResourceLevelData=load("res://resources/level_date_resource/mode_adventure/%s.tres" % map_name).duplicate(true) # 只改关卡副本。
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	var bridge:=RiftRunBattleBridge.new(repo,state) # 验证正式档案与战斗的绑定。
	var policy:=RiftBattlePolicy.new(build,encounter,null,Callable(),RiftModeAccess.PLAY_SCENE,bridge) # 由原生主场景创建备战运行时。
	level.battle_policy=policy
	Global.game_para=level
	if not check(get_tree().change_scene_to_file(Global.main_scene_registry.MainScenesMap[level.game_sences])==OK, "open registered battle scene"):
		get_tree().quit(2); return
	var deadline: int=Time.get_ticks_msec()+30000 # 进场与过渡共用的毫秒截止时间。
	while (not is_instance_valid(policy._runtime) or not policy._runtime._entry_ready) and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	var rt: RiftBattleRuntime=policy._runtime # 本场阵型、预览与开战实体的宿主。
	if not check(is_instance_valid(rt) and rt._prepared and rt._panel is RiftBattleHud,"real formal HUD without replacement"):
		get_tree().quit(2); return
	var hud: RiftBattleHud=rt._panel # 从正式界面读取卡片与按钮的触点。
	var transition: Node=rt._game.get_node_or_null("SceneTransition") # 转场结束后才能派发首个触点。
	while is_instance_valid(transition) and transition.busy and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	await _frames(5)
	var view: Viewport=hud.get_viewport() # 触屏坐标换算使用同一视口。
	var prior: bool=Input.emulate_mouse_from_touch # 触屏路径验证结束后恢复原设置。
	var cell: PlantCell=rt._game.board.cell_at(Vector2i(3 if shield else 0,1)) # 与目标敌人同行的部署地块。
	var target: Vector2=rt._port.cell_center(cell.cell_id) # 松手及后续悬停的视口位置。
	if shield:
		var bag: Control = hud._header.quick_button # 真实工具栏的背包触点。
		var point := bag.get_global_transform_with_canvas() * (bag.size * 0.5) # 视口中的按钮中心。
		_touch(view,point,true)
		_touch(view,point,false)
		await _frames(5)
		check(hud._quick.visible and hud._quick._uid == cactus and build.sockets(cactus) == [ammo] and int(build.snapshot(cactus).stars) == 4, "open real quick equip with saved ice and four stars")
	for emulate: bool in [true,false]: # 原生触点和触摸模拟鼠标都只能部署一次。
		Input.emulate_mouse_from_touch=emulate
		var token: RiftBattleToken=hud._header.roster.token_for(cactus) # 每次撤回后重新获取卡栏节点。
		if not check(is_instance_valid(token),"cactus token "+str(emulate)):
			get_tree().quit(2); return
		var source: Vector2=token.get_global_transform_with_canvas()*(token.size*.5) # 从卡片中心起拖。
		_touch(view,source,true)
		await _frames(1)
		_move(view,source,target)
		await _frames(2)
		_touch(view,target,false)
		check(build.cell_for(cactus)==cell.cell_id and build.used_capacity()==5,"atomic ledger "+str(emulate))
		check(not rt._preview._markers.has(cactus) and rt._port._deploy_flush_pending,"presentation outside input stack "+str(emulate))
		await _check_drop_inspection(rt,cactus,emulate)
		if shield:
			check(rt._port.deploy(tall,rt._game.board.cell_at(Vector2i(0,2))) and build.used_capacity()==8,"exact capacity with tallnut")
			check(rt._port.recall(tall),"recall tallnut")
			hud._quick.dismiss()
		else:
			check(not rt._port.deploy(tall,rt._game.board.cell_at(Vector2i(0,2))) and build.used_capacity()==5,"capacity rejects additional tallnut")
		check(rt._port.recall(cactus),"recall")
		await get_tree().create_timer(.30).timeout
		await _frames(3)
	Input.emulate_mouse_from_touch=prior
	# 同帧事务只投影最终格，绝不能创建中间格的临时实体。
	var second: PlantCell=rt._game.board.cell_at(Vector2i(2,2)) # 同帧合并后仅该位置应有预览。
	check(rt._port.deploy(cactus,cell) and rt._port.recall(cactus) and rt._port.deploy(cactus,second),"same-frame deploy recall move")
	check(rt._port._deploy_receipts.size()==1 and rt._effects.program.plants.is_empty(),"coalesced pure receipts")
	await _frames(5)
	var marker: Node2D=rt._preview._markers.get(cactus) # 与正式开战的活体区分。
	check(is_instance_valid(marker) and marker.get_parent()==second and build.cell_for(cactus)==second.cell_id,"only final visual cell")
	if shield:
		await _check_reading(hud,cactus,rt._game.zombie_manager.all_zombies_1d.front())
	# 开战和最后一次移动处于同一输入批；旧阶段回执只能失效，不得重新创建预览。
	check(rt._port.deploy(cactus,cell) and rt._port._deploy_flush_pending,"unpresented move before start")
	rt._start()
	var plant: Plant000Base=rt._effects.program.living(cactus) # 开战后在最终格生成的原生仙人掌。
	check(rt._is_fighting() and plant is Plant027Cactus and plant.plant_cell==cell,"native cactus on start")
	if is_instance_valid(plant):
		var hp: HpComponentPlant=plant.hp_component as HpComponentPlant # 观察真实受击结算和反伤比例。
		if shield:
			var enemy: Zombie000Base = rt._game.zombie_manager.all_zombies_1d.front() # 正式待命后已解冻的路障。
			var initial: int = hp.curr_hp # 两次等额伤害只有首次被圣盾抵消。
			plant.be_hit_from(10,enemy,BulletRegistry.AttackMode.Norm)
			check(hp.curr_hp == initial,"first hit shielded")
			plant.be_hit_from(10,enemy,BulletRegistry.AttackMode.Norm)
			check(hp.curr_hp == initial-10,"second hit applied")
		else:
			check(is_instance_valid(hp) and hp.reflects_damage and is_equal_approx(hp.reflect_damage_fraction,.25),"thorns unchanged")
	await _frames(5)
	check(rt._preview._markers.is_empty() and rt._port._deploy_receipts.is_empty(),"no obsolete presentation after start")
	rt._game.queue_free()
	await _frames(5)
