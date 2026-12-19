## 把选中的实物从原货位送至灯下。只驱动位置和尺寸，玩家旋转与购买衔接保留原姿态。
extends RefCounted

## 在单个实物上登记进托动作，成交时从当下位置接手。
const MOVE:=&"rift_shop_arrival"
## 补货复用原有木面、纸张拟音和声部上限。
const SOUND:=preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 单件从松开托座到消失在近桌沿之外的时间，单位秒。
const SPILL_SECONDS: float=.59
## 新货从柜台外滑到止条处的时间，单位秒。
const DEAL_SECONDS: float=.40

## [param world] 柜台，[param obj] 正在移动的实物，[param finish] 目标变换，[param seconds] 实际时长。
## [param arc] 回旋路径的高点，[param done] 实物到位后的可选回调。调用可接续中途姿态。
static func travel(world: RiftPhysicalStage,obj: RiftPhysicalObject,finish: Transform3D,seconds: float,arc: Vector3,done: Callable=Callable()) -> Tween:
	stop(obj)
	var from: Transform3D = obj.transform # 连续切换从当前真实位置和朝向出发。
	var track := obj.create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT) # 实物先离托，再平稳收住。
	obj.set_meta(MOVE,track)
	track.tween_method(_glide.bind(obj,from,finish,arc),0.0,1.0,seconds)
	if done.is_valid():
		track.tween_callback(done)
	world.request_layout_update(seconds+.04)
	return track

## [param progress] 归一化行程，[param obj] 当前真实商品，[param from] 起点，[param finish] 终点，[param arc] 离桌弧线。
static func _glide(progress: float,obj: RiftPhysicalObject,from: Transform3D,finish: Transform3D,arc: Vector3) -> void:
	var pose: Transform3D = from.interpolate_with(finish,progress) # 真实基向量同步转动、缩放与位移。
	pose.origin += arc*sin(PI*progress)
	obj.transform = pose

## [param world] 正式柜台，[param pieces] 仍登记在旧货架上的实物和价签。返回整批清台共用的轨道。
static func spill(world: RiftPhysicalStage,pieces: Array[Dictionary]) -> Tween:
	if pieces.is_empty(): return null
	var track:=world.create_tween().set_parallel(true).set_ignore_time_scale(true) # 全部实物共用一条轨道和同一个布局视口。
	var last: float=0.0 # 固定机位仅在真正有货物越过桌沿时更新。
	SOUND.contact(world,"plate_slide",.53)
	for piece: Dictionary in pieces: # 原件在各自的真实落脚点接到力，前排先掉下去。
		var obj: RiftPhysicalObject=piece.obj # 拿已打开的书时也保留当前开度开始下落。
		var from: Transform3D=obj.transform # 已从悬停或搬运轨道接手。
		var place: Vector2=world.screen(from.origin) # 依照各列在同一个木沿上找到出口。
		var column: int=int(piece.index)%3 # 每列略错开，让牌从彼此旁边落下。
		var x: float=place.x-30.0+float(column-1)*39.0 # 轻推朝玩家一侧并向左落。
		var edge: Transform3D=world.shop_table.surface_at(Vector2(x,739)) # 和真实木沿共用深度。
		var lip: Vector3=world.point(Vector2(x,638),edge.origin.z+1.32) # 先越过厚桌沿，再落向镜头下方。
		var end: Vector3=world.point(Vector2(x-46,1116),edge.origin.z+2.68) # 最后一帧的整个物件离开画面。
		var offset: float=.114*(1.0-clampf((place.y-210.0)/364.0,0.0,1.0))+float(column)*.023 # 近排、后排与中央托盘依几何深度错开。
		var top: float=obj.opening # 抓取的书封被自身惯性带着合起，开度从当前值续接。
		track.tween_method(_spill_piece.bind(obj,from,lip,end,column,top),0.0,1.0,SPILL_SECONDS).set_delay(offset)
		track.tween_property(piece.ticket,"modulate:a",0.0,.14).set_delay(offset+.10)
		track.tween_callback(obj.hide).set_delay(offset+SPILL_SECONDS)
		last=maxf(last,offset+SPILL_SECONDS)
	world.request_layout_update(last+.04)
	return track

## [param progress] 本件归一化下落时间，[param obj] 真实旧件，[param from] 起落姿态，[param lip] 越沿控制点，[param end] 离屏点，[param column] 出口列，[param opened] 原书封开度。
static func _spill_piece(progress: float,obj: RiftPhysicalObject,from: Transform3D,lip: Vector3,end: Vector3,column: int,opened: float) -> void:
	var time: float=progress*progress*(1.60-.60*progress) # 松开时在托面上减速起步，出桌沿后顺着惯性加速。
	var lift: Vector3=from.origin+Vector3(-.21,.67,.53) # 边缘先挑起，不会切进原托座。
	var angular: float=1.76 if obj.is_book else 2.56 # 厚书滚转慢，轻纸在离桌后多翻半圈。
	obj.basis=from.basis*Basis.from_euler(Vector3(angular*time,(float(column)-1.18)*.53*time,-.29*time))
	obj.position=from.origin.bezier_interpolate(lift,lip,end,time)
	if opened>.0: obj.set_opening_silent(opened*(1.0-smoothstep(.16,.70,progress)))

## [param world] 布局相机，[param rest] 新货实际落座姿态，[param index] 冻结货位。返回从左侧准备入画的真实姿态。
static func delivery_origin(world: RiftPhysicalStage,rest: Transform3D,index: int) -> Transform3D:
	var pixel: Vector2=world.screen(rest.origin) # 后排和近排分别从柜台同高度入画。
	var side: Vector2=Vector2(-135-float(index%3)*33.0,pixel.y-54.0) # 新品从画幅之外依序推入。
	var tilt:=Basis.from_euler(Vector3(-.39,-.57,-.16)) # 刚递进来的书口和卡边先接住灯光。
	return Transform3D(rest.basis*tilt,world.point(side,rest.origin.z-.44))

## [param world] 正式柜台，[param pieces] 已装配在屏外的新件与落座姿态。返回同一张布局视口上的补货轨道。
static func deal(world: RiftPhysicalStage,pieces: Array[Dictionary]) -> Tween:
	if pieces.is_empty(): return null
	var track:=world.create_tween().set_parallel(true).set_ignore_time_scale(true) # 同批依次滑入，只有一条时间线唤醒柜台。
	var rows: Dictionary={} # 每排第一次接触才播声，安静保留后续每件的小回弹。
	var last: float=0.0 # 让纸脚、价签和阴影同时写入最后一帧。
	for i: int in pieces.size(): # 已售槽不占用轨道，也不会闪出价格。
		var piece: Dictionary=pieces[i] # 同样的实物最后可由玩家继续拿取和翻看。
		var obj: RiftPhysicalObject=piece.obj # 新品没有独立的二维影像替身。
		var dest: Transform3D=piece.rest # 同一轮廓和承面用于真正购物。
		var start: Transform3D=obj.transform # 搬货期间已经在屏幕左侧准备好。
		var arc: Vector3=dest.origin+Vector3(-1.46,.48,.21) # 最后一个弧线在止条前收住。
		var lag: float=float(i)*.065 # 不挡住先到货品的名称和封面。
		var row: int=floori(float(piece.index)/3.0) # 声音按承面行数错开，不随重复贴图叠加。
		track.tween_method(_deal_piece.bind(obj,start,dest,arc),0.0,1.0,DEAL_SECONDS).set_delay(lag)
		if not rows.has(row):
			rows[row]=true
			track.tween_callback(SOUND.contact.bind(world,"book_collect" if obj.is_book else "paper_feed",.50)).set_delay(lag+DEAL_SECONDS)
		track.tween_method(_seat_piece.bind(obj,dest),0.0,1.0,.145).set_delay(lag+DEAL_SECONDS)
		track.tween_property(piece.ticket,"modulate:a",1.0,.15).set_delay(lag+DEAL_SECONDS-.023)
		last=lag+DEAL_SECONDS+.145
	world.request_layout_update(last+.045)
	return track

## [param progress] 本件入画行程，[param obj] 新件，[param from] 初始姿态，[param rest] 实际纸脚，[param arc] 台布上方的收势点。
static func _deal_piece(progress: float,obj: RiftPhysicalObject,from: Transform3D,rest: Transform3D,arc: Vector3) -> void:
	var time: float=progress*(2.0-progress) # 入画干脆，在挡条前柔和减速。
	obj.transform=from.interpolate_with(rest,smoothstep(.12,1.0,progress))
	obj.position=from.origin.bezier_interpolate(from.origin+Vector3(1.28,.48,.48),arc,rest.origin,time)

## [param progress] 极短的落座回弹时间，[param obj] 新件，[param rest] 真正落脚姿态。
static func _seat_piece(progress: float,obj: RiftPhysicalObject,rest: Transform3D) -> void:
	var flex: float=sin(PI*progress)*(1.0-progress) # 纸卡比书封多抖一下，最终完全归还真实托座。
	var angle: float=-.077 if obj.is_book else -.145 # 倒角依次掠过桌灯，脚底贴住原止条。
	var basis: Basis=rest.basis*Basis(Vector3.RIGHT,angle*flex) # 以卡脚为支点而非从中心漂浮。
	obj.transform=Transform3D(basis,rest.origin+(basis.y-rest.basis.y)*RiftPhysicalLight.PAPER_HALF_HEIGHT)

## [param world] 三维台面，[param obj] 新的中央实物，[param origin] 可见原货位，[param height] 货架上的设计像素高。
static func arrive(world: RiftPhysicalStage,obj: RiftPhysicalObject,origin: Vector2,height: float) -> void:
	stop(obj)
	var dest:=obj.position # 最终检视托的已投影坐标。
	var size_at_rest:=obj.scale # 实物在灯下的标准尺寸。
	obj.set_meta(RiftPhysicalPose.TRAY,obj.global_position)
	obj.set_meta(RiftPhysicalPose.SCALE,obj.global_basis.get_scale())
	obj.position=world.point(origin)
	obj.scale=Vector3.ONE*height/336.0
	var track:=obj.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT) # 物体沿台面进入检视托，末段放缓。
	obj.set_meta(MOVE,track)
	track.tween_property(obj,"position",dest,.23)
	track.tween_property(obj,"scale",size_at_rest,.23)
	world.wake(.3)

## [param obj] 正在成交的实物，从当前姿态和位置接续；原进场补间不得追到飞行物上。
static func stop(obj: RiftPhysicalObject) -> void:
	if obj==null or not obj.has_meta(MOVE): return
	var track: Tween=obj.get_meta(MOVE) # 只取消本件，其他新选择可继续入托。
	if track!=null: track.kill()
	obj.remove_meta(MOVE)
	obj.remove_meta(RiftPhysicalPose.TRAY)
	obj.remove_meta(RiftPhysicalPose.SCALE)

## [param world] 已成交柜台，[param done] 到布局机位后继续原收购轨迹；提前成交会先撤掉入托补间。
static func prepare_sale(world:RiftPhysicalStage,done:Callable)->void:
	var obj:=world.get_object("trade_main") # 保留实体当前比例、翻面角度及书封开度。
	stop(obj)
	world.stop_inspect()
	if obj and world.director.is_close:
		var settle:=obj.create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT) # 朝右侧收购口卸去握持力。
		settle.tween_property(obj,"position",obj.position+Vector3(.048,-.064,-.025),.18)
		settle.tween_property(obj,"rotation:z",obj.rotation.z-.025,.18)
	world.director.exit(done)
