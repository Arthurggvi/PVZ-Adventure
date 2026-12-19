## 首次引导真实页面验收。使用隔离仓库，不打开或修改玩家存档。
extends Node
const Guide = preload("res://scripts/ladder/ui/ladder_intro_guide.gd")
const Progress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
const Catalog = preload("res://scripts/adventure/tutorial/journey_guide_catalog.gd")
const SCENE = preload("res://scenes/ladder/ladder_page.tscn")
var checks: int = 0
var failures: int = 0
var saves: int = 0
var save_ok: bool = true
var _wallet: GlobalGameState
var _repo: LadderRepository
var _page: Control
var _capture: String = ""

func _ready() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("INTRO_FAIL ",label)

func persist() -> bool:
	saves+=1
	return save_ok

func _run() -> void:
	if not OS.get_user_data_dir().contains("ladder-intro-test"):
		get_tree().quit(2)
		return
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			_capture=arg.trim_prefix("--capture=")
	_wallet=GlobalGameState.new()
	var state: AdventureState = _wallet.adventure_state
	var inventory := AdventureInventoryService.new(state)
	inventory.add_card(2,0)
	var time: Callable = func():return 1796350000
	_repo=LadderRepository.new(_wallet,inventory,func():return true,persist,time,time)
	var snapshot: Dictionary = _repo.view()
	check(Guide.pending(state,snapshot),"new player pending")
	state.tutorial_steps[Progress.SAIL_TO_LADDER]=true
	check(Guide.pending(state,snapshot),"map hint independent")
	state.tutorial_steps["adventure_guides_disabled"]=true
	check(not Guide.pending(state,snapshot),"global opt out")
	state.tutorial_steps.erase("adventure_guides_disabled")
	var visited: Dictionary = snapshot.duplicate(true)
	visited.used=1
	check(not Guide.pending(state,visited),"prior challenge grandfathered")
	check(Catalog.text("ladder").contains("5积分") and not Catalog.text("ladder").contains("100积分"),"live shop price")
	_page=SCENE.instantiate()
	add_child(_page)
	await get_tree().process_frame
	_page._repo=_repo
	_page._read_data()
	_page._show_floor(1,false)
	while _page._transition.busy:
		await get_tree().process_frame
	_page._present_intro(_wallet,persist)
	var guide: Control = _page._intro
	check(is_instance_valid(guide) and guide._step==0 and not _page._can_interact(),"real page blocked by intro")
	check(guide._target_for.call(0)==_page._attempts,"first target")
	await _settle("01_attempts")
	# Clicking the real underlying start while the lesson is active must not enter battle.
	_page._enter()
	check(not _page._routing and _repo.view().used==0,"no challenge consumed")
	guide._next.pressed.emit()
	check(guide._step==1 and guide._target_for.call(1)==_page._detail.reward_metric(),"real points target")
	check(guide._art.points==100,"actual current floor reward")
	await _settle("02_points")
	# Explicit task navigation can deliver its floor without moving keyboard focus out of modal.
	check(_page.is_navigation_ready() and _page.focus_floor(1),"task target still locatable")
	guide._next.pressed.emit()
	check(guide._step==2 and guide._target_for.call(2)==_page._wallet,"real shop target")
	await _settle("03_shop")
	check(saves==0,"no premature write")
	guide._next.pressed.emit()
	await get_tree().create_timer(0.25,true,false,true).timeout
	check(state.tutorial_steps.get(Progress.LADDER_PAGE_GUIDE,false),"completed saved")
	check(saves==1 and not Guide.pending(state,_repo.view()),"shown once")
	check(_page._can_interact() and not is_instance_valid(_page._intro),"input restored")
	check(_repo.view()==snapshot,"economy unchanged")
	# Save failure restores state and releases input; next visit may show again.
	state.tutorial_steps.erase(Progress.LADDER_PAGE_GUIDE)
	save_ok=false
	_page._present_intro(_wallet,persist)
	guide=_page._intro
	guide._skip.pressed.emit()
	await get_tree().create_timer(0.25,true,false,true).timeout
	check(not state.tutorial_steps.get(Progress.LADDER_PAGE_GUIDE,false) and Guide.pending(state,_repo.view()),"save failure rollback")
	check(_page._can_interact(),"save failure no input trap")
	# Reduced motion still presents exactly three steps; skip records completion.
	save_ok=true
	_page._present_intro(_wallet,persist)
	guide=_page._intro
	guide._reduced=true
	guide.retarget()
	check(guide._art.progress==1.0 and guide._opacity==1.0,"reduced motion static")
	guide._skip.pressed.emit()
	await get_tree().process_frame
	check(state.tutorial_steps.get(Progress.LADDER_PAGE_GUIDE,false) and _page._can_interact(),"skip saved")
	_page.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_repo=null
	inventory=null
	state=null
	_wallet.free()
	_wallet=null
	print("INTRO_RESULT ",JSON.stringify({"checks":checks,"failed":failures,"saves":saves,"capture":_capture}))
	get_tree().quit(0 if failures==0 else 1)

func _settle(name: String) -> void:
	await get_tree().create_timer(1.15,true,false,true).timeout
	if not _capture.is_empty() and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		var err: Error = img.save_png(_capture.path_join(name+".png"))
		print("INTRO_CAPTURE ",name," ",err," ",img.get_size())
