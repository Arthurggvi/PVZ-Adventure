## 页边的真实卡牌和书封。借用起手的固定相机、印面与落桌光影。
extends Control

## 实物和它的影子均已落稳，纸页可以开放下一次操作。
signal settled

## 和发牌共用按平台有界加载的门面，只有当前陈列持有素材。
const ResourceBatch := preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 同一舞台两种设计分辨率之间的像素换算。
const SCALE: float = RiftRouteConfig.DESIGN.x/RiftPhysicalStage.DESIGN.x
## 最多在前景摊开三件，纸上的回执仍完整列出所有得失。
const MAX_ON_DESK: int = 3
## 独立的左侧陈列带：完整避开上方照片与右侧纸页。只裁切真正的画布底边。
const CROP := Rect2(38,441,497,369)
## 稳定的三个实际座位（舞台坐标）；先居中，再左右补齐。不移动已落桌的实物。
const SEATS: Array[Vector2] = [Vector2(385,798),Vector2(185,798),Vector2(585,798)]
const OBJECT_HEIGHT: float=170.0
const SEAT_META: StringName=&"event_display_seat"
## 进桌、离桌和相邻实物的时间差，单位秒。
const ARRIVAL: float = .57
const DEPARTURE: float = .46
const STAGGER: float = .065
## 实物层一次按需建立，桌上没有卡和书时也不会常刷视口。
var _stage: RiftPhysicalStage
## 快速回到上一步时，接住还没有落稳的实物。
var _motion: Tween
## 投在照片、纸和桌面上的软影与路线纸牌共用同一张纹理。
var _paper_shadow: Texture2D
## 当前一批实际材质，换页时取消且丢弃其迟到的结果。
var _batch: ResourceBatch
## 只允许本次陈列继续卸料，防止旧素材回填新的事件。
var _revision: int = 0

## [param facts] 经原实物描述器生成的印面。按实例原位更新，不仿造新卡。
func present(facts: Array[Dictionary]) -> void:
	_cancel_batch()
	if facts.is_empty():
		if _stage!=null and not _stage.objects.is_empty():
			_arrange(facts)
		return
	var revision: int = _revision # 本次加载完成时可能已离开这段书页。
	var visible_facts: Array[Dictionary] = facts.slice(0,MAX_ON_DESK) # 没有出现在实体区的条目不加载大型纹理。
	var paths := PackedStringArray() # 同材质的纹理在加载门面自动去重。
	for item: Dictionary in visible_facts: # 按实际稀有度及已有镶嵌准备。
		paths.append_array(RiftPhysicalInk.display_resources(item))
	var batch := ResourceBatch.new() # 这份引用保留到所有模型持有自己的纹理。
	_batch = batch
	if batch.start(paths,1800)==OK:
		while batch.poll()==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
			if revision!=_revision:
				return
	if _stage==null:
		_stage = RiftPhysicalStage.new()
		_stage.set_room_kind("starter")
		add_child(_stage)
		_stage.setup(CROP.size)
		_stage.position = CROP.position*SCALE
		_stage.scale = Vector2.ONE*SCALE
		_paper_shadow = RiftRouteConfig.texture("shadow")
		await get_tree().process_frame
		if revision!=_revision:
			return
	var plates: Array[Texture2D] = [] # 裁画合版和新建模型使用相邻帧；安装后由该物件持有。
	var typeface: SystemFont = RiftPhysicalInk.lettering_font() # 排版后的字形保留到实际印到实物为止。
	for item: Dictionary in visible_facts: # 书没有独立合成正片。
		typeface.get_string_size(str(item.title),HORIZONTAL_ALIGNMENT_LEFT,-1,RiftPhysicalInk.LETTERING_PIXELS)
		await get_tree().process_frame
		if revision!=_revision:
			return
		var plate: Texture2D = _stage.prepare_print(item) # 命中房间印版时不重新取图。
		if plate!=null:
			plates.append(plate)
			await get_tree().process_frame
			if revision!=_revision:
				return
	_arrange(visible_facts)
	_batch = null

## 是否仍在准备素材或落桌，纸页据此延后开放操作。
func is_presenting() -> bool:
	return _batch!=null or (_motion!=null and _motion.is_running())

## 立即撤回未交付的陈列资源；已有物件保留最后可见姿态。
func _cancel_batch() -> void:
	_revision += 1
	if _batch!=null:
		_batch.abandon()
		_batch = null

## 关闭时不再接收后台纹理。
func _exit_tree() -> void:
	_cancel_batch()

## [param facts] 本次已经备好印刷的实物。撤除与进场在同一座位上绝不并发。
func _arrange(facts: Array[Dictionary]) -> void:
	if _motion!=null and _motion.is_running():
		_motion.kill()
	var retired: Array=_stage.objects.keys()
	for item: Dictionary in facts:
		retired.erase(str(item.identity))
	if retired.is_empty():
		_arrive(facts)
		return
	_motion=create_tween().set_parallel(true).set_ignore_time_scale(true)
	for index: int in retired.size():
		_slide_out(_stage.get_object(retired[index]),index)
	var duration: float=DEPARTURE+STAGGER*(retired.size()-1)
	_motion.tween_method(_refresh_shadow,0.0,1.0,duration)
	_motion.chain().tween_callback(_after_departure.bind(retired,facts,_revision))
	_stage.wake(duration+.035)

## 待撤物件已经完全越过屏幕底边；此时才能把座位交给新物件。
func _after_departure(retired: Array,facts: Array[Dictionary],revision: int) -> void:
	for key: String in retired:
		_stage.remove_object(key)
	queue_redraw()
	_motion=null
	if revision!=_revision:
		return
	_arrive(facts)

## 保留仍然可见的物件与座位。新物件只能选实际空座，横向不会穿过其他物件。
func _arrive(facts: Array[Dictionary]) -> void:
	_motion=create_tween().set_parallel(true).set_ignore_time_scale(true)
	var used: Array[int]=[]
	for object: RiftPhysicalObject in _stage.objects.values():
		used.append(int(object.get_meta(SEAT_META)))
	var arrivals: int=0
	for item: Dictionary in facts:
		var key: String=str(item.identity)
		var previous: RiftPhysicalObject=_stage.get_object(key)
		if previous!=null:
			var seat: int=int(previous.get_meta(SEAT_META))
			_seat(key,item,seat,0.0)
			continue
		var seat: int=0
		while seat in used:
			seat+=1
		assert(seat<SEATS.size())
		used.append(seat)
		_seat(key,item,seat,STAGGER*arrivals)
		arrivals+=1
	var duration: float=ARRIVAL+STAGGER*maxi(0,arrivals-1) if arrivals>0 else .26
	_motion.tween_method(_refresh_shadow,0.0,1.0,duration)
	_motion.chain().tween_callback(_remove.bind([]))
	queue_redraw()
	_stage.wake(duration+.035)

## 物件中心始终在自己的纵向通道。翻腕幅度受相邻座位净空约束。
func _seat(key: String,facts: Dictionary,seat: int,delay: float) -> void:
	var previous: RiftPhysicalObject=_stage.get_object(key)
	var at: Vector2=SEATS[seat]/SCALE-CROP.position
	var resting:=Vector3(-.025,-.045,[-.035,.025,-.025][seat])
	var object: RiftPhysicalObject=_stage.set_object(key,facts,at,OBJECT_HEIGHT)
	object.set_meta(SEAT_META,seat)
	if previous!=null:
		# 原位更新印面，不重新飞牌；接住可能被撤回的旧入场动作。
		var origin: Vector2=_stage.screen(object.position)
		_motion.tween_method(_land.bind(object,origin,at,object.position.z,object.rotation,resting),0.0,1.0,.24)
		return
	var from: Vector2=_below_table(at.x)
	var tilt: Vector3=resting+Vector3(-.11,.12,-.028)
	object.position=_stage.point(from,.30)
	object.rotation=tilt
	_motion.tween_method(_land.bind(object,from,at,.30,tilt,resting),0.0,1.0,ARRIVAL).set_delay(delay)

## 让包括厚书五金在内的整个实体及软影越过真实屏幕边缘。
func _below_table(x: float) -> Vector2:
	return Vector2(x,CROP.size.y+OBJECT_HEIGHT*.85+40.0)

## 使用屏幕坐标反投影，纵向进出时深度变化不会造成横向漂移。
func _land(progress: float,object: RiftPhysicalObject,from: Vector2,target: Vector2,lift: float,tilt: Vector3,resting: Vector3) -> void:
	var travel: float=1.0-pow(1.0-progress,2.65)
	var settle: float=sin(PI*smoothstep(.69,1.0,progress))
	var at: Vector2=from.lerp(target,travel)+Vector2(0,-2.5)*settle
	object.position=_stage.point(at,lerpf(lift,0.0,travel)+.025*settle)
	object.rotation=tilt.lerp(resting,travel)

## 同一纵向通道退场；到达画外后释放，再允许下一件入场。
func _slide_out(object: RiftPhysicalObject,index: int) -> void:
	var origin: Vector2=_stage.screen(object.position)
	var destination: Vector2=_below_table(origin.x)
	var tilt: Vector3=object.rotation+Vector3(-.08,-.09,.02)
	_motion.tween_method(_depart_object.bind(object,origin,destination,object.position.z,object.rotation,tilt),0.0,1.0,DEPARTURE).set_delay(STAGGER*index)

func _depart_object(progress: float,object: RiftPhysicalObject,origin: Vector2,destination: Vector2,lift: float,rotation: Vector3,tilt: Vector3) -> void:
	var travel: float=progress*progress
	object.position=_stage.point(origin.lerp(destination,travel),lerpf(lift,.30,travel))
	object.rotation=rotation.lerp(tilt,smoothstep(0.0,1.0,progress))

## [param retired] 动作完成后不再出现在本页的身份。
func _remove(retired: Array) -> void:
	for key: String in retired: # 释放对应印版与对象，不留下隐形物件。
		_stage.remove_object(key)
	queue_redraw()
	_motion = null
	settled.emit()

## [param _progress] 动作本帧进度；真实姿态已经由同一时间轴写入物件。
func _refresh_shadow(_progress: float) -> void:
	queue_redraw()

## 阴影画在实体渲染表面之下、纸页之上。静止后保留绘制指令，不再逐帧投影。
func _draw() -> void:
	if _stage==null or _paper_shadow==null:
		return
	for object: RiftPhysicalObject in _stage.objects.values(): # 每张牌或书的影子跟随自己的旋转和离桌高度。
		var lift: float = maxf(0.0,object.position.z) # 舞台深度单位，离桌时软影略展宽。
		var center: Vector2 = (_stage.screen(object.position)+CROP.position)*SCALE # 从窄视口还原到纸页所在桌面。
		var height: float = object.scale.y*336.0*SCALE # 与原卡的实体高度一致。
		var extent: Vector2 = Vector2(.91,1.10)*height*(1.0+lift*.12) # 半透明的圆软边包住卡面和书角。
		draw_set_transform(center+Vector2(18,28)*(1.0+lift*.45),-object.rotation.z)
		draw_texture_rect(_paper_shadow,Rect2(-extent*.5,extent),false,Color(1,1,1,.62-lift*.22))
