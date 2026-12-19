## 乱流备战复审：使用真实目录、原生报价、触点入口及实际冻伤结算。
extends RefCounted
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")

static func geometry(rt: RiftBattleRuntime,land: PlantCell,water: PlantCell) -> Dictionary:
	var report: Dictionary={"cards":0,"cases":0,"mismatches":[],"rejected":[]}
	var build: RiftBuildState=rt._build
	for id: String in build.catalog.bases:
		var slots: int=RiftBaseTraits.MIN_SLOTS if RiftBaseTraits.shoots(build.catalog.bases[id]) else 0
		var uid: String=Fixture.card(build,"base",id,[],slots)
		if uid.is_empty():
			report.rejected.append(id)
			continue
		report.cards+=1
		for cell: PlantCell in [land,water]:
			var quote: RiftCombatPlacement=rt._deployment.quote(uid,cell)
			var actual: RiftCombatPlacement=rt._deployment.prepare(uid,cell)
			report.cases+=1
			if (quote==null)!=(actual==null):
				report.mismatches.append({"id":id,"cell":str(cell.cell_id),"quote":quote!=null,"prepare":actual!=null})
			elif quote!=null and (quote._core.plant!=null or quote._core.slot!=actual._core.slot or (quote._support==null)!=(actual._support==null)):
				report.mismatches.append({"id":id,"cell":str(cell.cell_id),"reason":"different geometry"})
		build.consume_base(uid)
	return report

## 从真实源的 GUI 按下和全局触点入口送入事件；不调用投放目标代替源。
static func raw_drag(hud: RiftBattleHud,token: RiftBattleToken,at: Vector2,cancel: bool=false,second: RiftBattleToken=null) -> Dictionary:
	if not is_instance_valid(token):
		return {"error":"no token"}
	var previous: bool=Input.emulate_mouse_from_touch
	Input.emulate_mouse_from_touch=false
	var down:=InputEventScreenTouch.new()
	down.index=0
	down.pressed=true
	down.position=token.size*.5
	token._gui_input(down)
	var exclusive: bool=true
	if is_instance_valid(second):
		var extra:=InputEventScreenTouch.new()
		extra.index=1
		extra.pressed=true
		extra.position=second.size*.5
		second._gui_input(extra)
		exclusive=second._touch<0
	var drag:=InputEventScreenDrag.new()
	drag.index=0
	drag.position=at
	drag.relative=at-token.get_global_transform_with_canvas()*down.position
	token._input(drag)
	var started: bool=hud._touch_session.active()
	var dragging_source: bool=token._dragging and token._raw_drag
	var release:=InputEventScreenTouch.new()
	release.index=0
	release.position=at
	release.pressed=false
	release.canceled=cancel
	token._input(release)
	token._input(release) # 重复释放不得再次提交。
	var result: Dictionary={"started":started,"source":dragging_source,"exclusive":exclusive,"drag_left":hud._touch_session.active(),"native_drag":hud.get_viewport().gui_is_dragging(),"point_meta":hud.get_viewport().has_meta(&"rift_touch_drag_point"),"press_released":not hud._touch_session.blocked_for(hud._pointer)}
	if hud._touch_session.active(): hud._touch_session.cancel()
	Input.emulate_mouse_from_touch=previous
	return result

static func touch(hud: RiftBattleHud,uid: String,target: PlantCell,cancel: bool=false,second_uid: String="") -> Dictionary:
	var result: Dictionary=raw_drag(hud,hud._header.roster.token_for(uid),hud._port.cell_center(target.cell_id),cancel,hud._header.roster.token_for(second_uid) if not second_uid.is_empty() else null)
	result["placed"]=hud._build.cell_for(uid)==target.cell_id
	return result

static func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*.5)

## 真实棋盘触点从植物移动到另一个格；释放由源捕获。
static func board_drag(hud: RiftBattleHud,from: PlantCell,target: PlantCell) -> bool:
	var pointer: RiftBattlePointer=hud._pointer
	var at: Vector2=hud._port.cell_center(target.cell_id)
	var down:=InputEventScreenTouch.new()
	down.index=0
	down.pressed=true
	down.position=pointer.get_global_transform_with_canvas().affine_inverse()*hud._port.cell_center(from.cell_id)
	pointer._gui_input(down)
	var drag:=InputEventScreenDrag.new()
	drag.index=0
	drag.position=at
	pointer._input(drag)
	var started: bool=pointer._touch_drag
	var release:=InputEventScreenTouch.new()
	release.index=0
	release.position=at
	release.pressed=false
	pointer._input(release)
	return started and pointer._touch_id<0 and not hud._touch_session.blocked_for(hud._header)

## 真实战斗中启动寒冰菇、观察目标计时器，而非只读取出生配置。
static func ice(rt: RiftBattleRuntime,uid: String,zombie: Zombie000Base) -> Dictionary:
	var cell: PlantCell=rt._game.board.cell_at(Vector2i(1,2))
	if not rt._port.deploy(uid,cell):
		return {"placed":false}
	var before: int=zombie.hp_component.get_all_hp()
	for i: int in range(100):
		await rt.get_tree().physics_frame
		if not is_instance_valid(zombie): return {"placed":true,"target":false}
		if zombie.hp_component.get_all_hp()<before:
			var timer: Timer=zombie.all_timer.get(Character000Base.E_TimerType.IceFreeze) as Timer
			return {"placed":true,"freeze":timer.time_left if is_instance_valid(timer) else 0.0,"damage":before-zombie.hp_component.get_all_hp()}
	return {"placed":true,"freeze":0.0,"damage":0}
