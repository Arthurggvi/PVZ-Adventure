## 观看相机在固定房间中换机位。演出、检视与世界锚点独立，手势可直接截停补间。
extends Node
class_name RiftCommerceCameraDirector

## 可打断的结果观察窗走完，不再占用库存或交易锁。
signal presentation_settled
## 当前 WORK 已交接给独立近景视口，包括匹配退镜的准备段。
var is_close:bool=false
## 房内固定视角：同一房间内各工具沿用同一机位，缩短匹配转场。
var reduced_motion:bool=false
## 每条命令在进出料方向不翻转的前提下选择角度；值为偏航、俯角、取景距离。
const SHOTS:Dictionary={
	"upgrade":Vector3(-11,25,8.45),"fusion":Vector3(-8,19,9.8),
	"enchant":Vector3(-9,21,9.65),"extract":Vector3(15,15,8.7),
	"upgrade_book":Vector3(-15,18,8.9),"upgrade_affix":Vector3(-15,18,8.9),
	"reroll":Vector3(-7,20,9.65)}
## 当前镜头补间，抓取与切换时只取消这条轨。
var _track:Tween
## 独立于换机位的短反冲，不抢占看牌拖拽与退镜时间线。
var _kick: Tween
## 已成型结果的短观察计时器。
var _tail:Tween
## 匹配退镜后需要执行的已成交交接。
var _handoffs:Array[Callable]=[]
## 退镜中仅保存最新一次选物；不保存付款操作。
var _selection:Callable
## 正在退回总览，打断时先交接付费实物。
var _exiting:bool=false
## 记住最后的工件地点，用于切换固定观看模式。
var _target:Vector3
## 当前工位身份，连续选择不必先离开近景。
var _shot:String=""
## 正在与真实书页联动的检视物，换货或其它镜头立即解除。
var _framed_book:WeakRef
## 所属舞台；无任何仓储引用。
var _stage:Control

## [param stage] 房间舞台。只驱动其独立近景相机。
func build(stage:Control)->void:
	_stage=stage

## [param subject] 当前工件，[param shot_id] 检视、出售或真实工序名。机位不会附着在物件上。
func enter(subject:Node3D,shot_id:String)->void:
	if is_instance_valid(subject): focus(subject.global_position,shot_id)

## [param anchor] 工件世界中心，[param shot_id] 机位，[param book_command] 显式书本操作时与封板缓动配合。
func focus(anchor:Vector3,shot_id:String,book_command:bool=false)->void:
	if after_match(focus.bind(anchor,shot_id,book_command)) or _stage.is_grabbing(): return
	_exiting=false
	_framed_book=null
	cancel_tail()
	if not is_close:
		is_close=true
		_stage.closeup.switch(true)
	_target=anchor
	_shot=shot_id
	var center:Vector3=anchor # 只用于取景，轨道、物料、工具坐标保持世界固定。
	var shop:bool=_stage.room_kind=="shop" # 两个房间保留各自中央大小与侧架位置。
	var shot:=Vector3(-8,8,12.42) if shop else Vector3(-11,11,8.55) # 侧过灯下的纸边，让落脚和桌面前沿留在同一画幅。
	var pixel:=Vector2(1042,353) if shop else Vector2(645,435) # 固定价格及抽屉不随画面缩放。
	if shot_id=="trade":
		shot=Vector3(-8,8,12.2)
		pixel=Vector2(1042,300)
	elif SHOTS.has(shot_id) and is_instance_valid(_stage.closeup.site):
		center=_stage.closeup.site.anchor("work")
		shot=SHOTS[shot_id]
		if shot_id in ["fusion","enchant","reroll"]: center.x-=.30
		pixel=Vector2(635,387)
	if reduced_motion and not shop:
		center=_stage.closeup.site.anchor("work")+Vector3(0,.36,.39) if is_instance_valid(_stage.closeup.site) else anchor
		shot=Vector3(-6,18,9.1)
		pixel=Vector2(645,435)
	elif reduced_motion:
		shot.x=-5.0
		shot.y=7.0
	var seconds:float=.11 if reduced_motion else (.46 if book_command else (.29 if shop else .21)) # 商店用短促收势让轮廓留在同一光位。
	if shot_id in ["inspect","trade"]:
		var key:String=("trade_main" if shot_id=="trade" else "shop_main") if shop else "forge_main" # 只跟随当前托盘或砧台的主物。
		var obj:RiftPhysicalObject=_stage.get_object(key) # 给折角或已展开的成书选择实际宽幅。
		if obj and obj.is_book:
			_target=obj.get_meta(RiftPhysicalPose.TRAY,anchor)
			_move(_book_lens(obj,_target,shot_id,RiftPhysicalPose.opening(obj),true),1.0,seconds)
			return
	_move(_compose(center,pixel,shot),1.0,seconds)

## [param obj] 当前检视书。开始联动，但保持此刻镜头与书的真实姿态；固定机位自行过渡一次。
func book_view(obj:RiftPhysicalObject)->bool:
	if _exiting or _stage.is_grabbing(): return false
	var shop:bool=_stage.room_kind=="shop" # 铁匠和商店都有纸面检视，开局选择不接入书房视角。
	var trade:bool=shop and obj==_stage.get_object("trade_main") # 只跟随当前交易托架的实物。
	if not trade and obj!=_stage.get_object("shop_main" if shop else "forge_main"): return false
	var anchor:Vector3=obj.get_meta(RiftPhysicalPose.TRAY,obj.global_position) # 用本件送到检视托时的目的位置。
	var shot_id:String="trade" if trade else "inspect" # 两处价签在各自的固定画布位置。
	if not is_close and RiftPhysicalPose.opening(obj)<=0.: return false
	if reduced_motion:
		focus(anchor,shot_id,true)
		return false
	cancel_tail()
	if not is_close:
		is_close=true
		_stage.closeup.switch(true)
	if _track: _track.kill()
	_framed_book=weakref(obj)
	_target=anchor
	_shot=shot_id
	return true

## [param obj] 真实书籍，[param dt] 帧秒数。返回是否仍需要为当前书补相机帧。
func follow_book(obj:RiftPhysicalObject,dt:float)->bool:
	if not _framed_book or _framed_book.get_ref()!=obj or _exiting or not is_close: return false
	var lens:Camera3D=_stage.closeup.camera # 上一次真实呈现的机位是本次收势的起点。
	var opening:float=smoothstep(.10,.98,obj.opening) # 书幅开始增宽时，镜头才开始让出新的阅读空间。
	var goal:=_book_lens(obj,_target,_shot,opening,false) # 以本帧实际书页和转腕方向取景。
	var mix_amount:float=1.-exp(-19.*dt) # 连续跟拍，不为每一帧重新创建补间。
	var overlay:float=_stage.closeup.amount # 底图覆盖和近景使用同一根轨道。
	var near:bool=lens.position.distance_squared_to(goal.origin)<.000013 and lens.basis.z.dot(goal.basis.z)>.999998 and overlay>.998 # 收镜后允许睡眠。
	lens.transform=goal if near else lens.transform.interpolate_with(goal,mix_amount)
	_stage.closeup.blend(1.0 if near else lerpf(overlay,1.,mix_amount))
	return not near

## [param obj] 实体书，[param anchor] 调度方的真实检视落点，[param shot_id] 机位，[param opened] 取景宽幅，[param predicted] 是否预测翻面。
func _book_lens(obj:RiftPhysicalObject,anchor:Vector3,shot_id:String,opened:float,predicted:bool)->Transform3D:
	var shop:bool=_stage.room_kind=="shop" # 房间台沿决定左右读页的位置。
	var trade:bool=shot_id=="trade" # 交易版面在普通检视位的上方。
	var center:Vector3=anchor # 锻后抬起时按目标检视点取景，工件尚未抵达也不会留在床位。
	var shot:=Vector3(-8,8,12.2 if trade else 12.42) if shop else Vector3(-11,11,8.55) # 闭合时保留封面的斜侧角度。
	var pixel:=Vector2(1042,300. if trade else 353.) if shop else Vector2(645,435) # 书封不挡原生价格和按钮。
	if reduced_motion:
		shot=Vector3(-5,7,14.7 if trade else 15.4) if shop else Vector3(-6,18,10.4)
		pixel.x=1018. if shop else 611.
	else:
		center+=RiftPhysicalPose.spread(obj,predicted)*opened
		shot.z=lerpf(shot.z,(13.18 if trade else 13.02) if shop else 9.68,opened)
		pixel.x=lerpf(pixel.x,993. if shop else 639.,opened)
		pixel.y=lerpf(pixel.y,328. if shop else 402.,opened)
	return _compose(center,pixel,shot)

## [param center] 工件，[param pixel] 成像中心像素，[param shot] 偏航俯仰（度）与距离。返回观看变换。
func _compose(center:Vector3,pixel:Vector2,shot:Vector3)->Transform3D:
	var yaw:=deg_to_rad(shot.x) # 视线保持和场内进出料相同的左右方向。
	var pitch:=deg_to_rad(shot.y) # 俯角变动不改床架倾角。
	var back:=Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch)) # 相机 +Z 轴指向观察者。
	var basis:=Basis.looking_at(-back,Vector3.UP) # 右/上轴同时用于构图偏移。
	var half_y:float=tan(deg_to_rad(_stage.camera.fov*.5))*shot.z # 固定 FOV，对应焦平面半高。
	var aspect:float=_stage.DESIGN.x/_stage.DESIGN.y # 与布局视口恒等。
	var offset:=Vector2((pixel.x/_stage.DESIGN.x*2-1)*aspect,1-pixel.y/_stage.DESIGN.y*2)*half_y # 主物保持指定像素位置。
	return Transform3D(basis,center+back*shot.z-basis.x*offset.x-basis.y*offset.y)

## [param to] 世界终点，[param blend_to] 真实桌面覆盖，[param seconds] 真实秒数。
func _move(to:Transform3D,blend_to:float,seconds:float)->void:
	if _track: _track.kill()
	var from:Transform3D=_stage.closeup.camera.transform # 从已经显示的相机开始，无跳回。
	var amount:float=_stage.closeup.amount # 中途切换时背景也接续当前值。
	_track=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_track.tween_method(_sample.bind(from,to,amount,blend_to),0.0,1.0,seconds)
	_stage.wake(seconds+.055)

## [param t] 补间进度，[param a] 起点，[param b] 终点，[param u] 当前背景，[param v] 目标背景。
func _sample(t:float,a:Transform3D,b:Transform3D,u:float,v:float)->void:
	_stage.closeup.camera.transform=a.interpolate_with(b,t)
	_stage.closeup.blend(lerpf(u,v,t))

## [param shove] 镜头局部轴上一次接触的力度，单位为世界长度。只在实际近景及自动镜头开启时使用。
func impact(shove: Vector2) -> void:
	if not is_close or reduced_motion or _exiting or _stage.is_grabbing(): return
	var lens: Camera3D = _stage.closeup.camera # 改取景偏移而不改锁定在工件上的机位。
	var previous := Vector2(lens.h_offset, lens.v_offset) # 连续齿扣从上一拍余量接入。
	if _kick != null and _kick.is_valid(): _kick.kill()
	_kick = create_tween()
	_kick.tween_method(_shiver.bind(previous, shove), 0.0, 1.0, .145)
	_stage.wake(.17)

## [param t] 一次反冲的进度，[param previous] 进入时的余量，[param shove] 主冲击方向。
func _shiver(t: float, previous: Vector2, shove: Vector2) -> void:
	var elapsed: float = maxf(0.0, t - .10) # 起音后即到峰值，然后只剩一回小反弹。
	var envelope: float = smoothstep(0.0, .10, t) * pow(1.0 - t, 2.0) * cos(elapsed * TAU * 1.26) # 连续衰减，不振动菜单文字。
	var offset: Vector2 = previous * (1.0 - smoothstep(0.0, .46, t)) + shove * envelope # 不依赖固定帧率。
	_stage.closeup.camera.h_offset = offset.x
	_stage.closeup.camera.v_offset = offset.y

## 离开近景、直接拖抓或开启固定镜头时清掉余震。
func _quiet_lens() -> void:
	if _kick != null and _kick.is_valid(): _kick.kill()
	if not is_instance_valid(_stage.closeup.camera): return
	_stage.closeup.camera.h_offset = 0.0
	_stage.closeup.camera.v_offset = 0.0

## 手指抓住工件后停止所有自主取景，保留当前投影；未交接的已成交退镜仍要完成。
func yield_to_drag()->void:
	cancel_tail()
	if not permits_grab(): return
	_exiting=false
	_quiet_lens()
	if _track: _track.kill() # 连同旧镜头结束回调撤销，原画与实台保持当前混合值。

## 有收料回调的退镜一旦开始，新触点只能去固定界面，不再抓取这件已成交的实物。
func permits_grab()->bool:
	return _handoffs.is_empty()

## [param intent] 最近一次检视或选物动作。付费交接期间延后实物换架，返回真表示本轮由交接点接手。
func after_match(intent:Callable)->bool:
	if _handoffs.is_empty(): return false
	_selection=intent
	return true

## [param enabled] 房内保留的固定镜头偏好；当前机位从现有姿态连续调整。
func fixed_view(enabled:bool)->void:
	if reduced_motion==enabled: return
	reduced_motion=enabled
	if enabled: _quiet_lens()
	if is_close and not _exiting and not _stage.is_grabbing(): focus(_target,_shot)

## [param done] 已匹配到布局后再续接原姿态抛料。没有近景则立即完成。
func exit(done:Callable=Callable())->void:
	_framed_book=null
	cancel_tail()
	_selection=Callable() # 主动退出或打开另一面板应取消旧选物意图。
	if _exiting and (not _handoffs.is_empty() or not done.is_valid()):
		if done.is_valid(): _handoffs.append(done)
		return
	if not is_close:
		if done.is_valid(): done.call()
		return
	_exiting=true
	_quiet_lens()
	if done.is_valid(): _handoffs.append(done)
	_move(_stage.camera.transform,0.0,.18 if done.is_valid() else (.11 if reduced_motion else .20))
	_track.tween_callback(_finish_exit)

## 只在退镜自然到达相同投影后移交付费实物，然后安装最新选物。
func _finish_exit()->void:
	if not _exiting: return
	var callbacks:=_handoffs # 先取走整批成交回调，重入不会取得第二次。
	var selection:=_selection # 仅最新一次检视意图值得兑现。
	_handoffs=[]
	_selection=Callable()
	_exiting=false
	if _track: _track.kill()
	is_close=false
	_stage.closeup.switch(false)
	for callback:Callable in callbacks: # 同一个匹配点可以托付各自独立的一次性回执。
		if callback.is_valid(): callback.call()
	if selection.is_valid(): selection.call()

## [param seconds] 可中断观察时长；不会延长已完成工序的输入锁。
func observe(seconds:float=.35)->void:
	cancel_tail()
	_tail=create_tween()
	_tail.tween_interval(maxf(.001,seconds))
	_tail.tween_callback(presentation_settled.emit)

## 选择新物、抓取或离开时取消旧观察的回调。
func cancel_tail()->void:
	if _tail: _tail.kill()
	_tail=null
