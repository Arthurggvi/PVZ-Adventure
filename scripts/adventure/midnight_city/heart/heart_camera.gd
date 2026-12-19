## 不日城的同场长镜头。只移动主视口，不挪动判定脚点，也不切换场景或替换真人。
extends CanvasLayer

## 车队使用的战场画幅，真实视口偏差由 [method _travel] 统一处理。
const FRAME:=Vector2(1422.,800.)
## 城市舞台的原生骨架。
const Rig:=preload("heart_pose.gd")
## 暂借第十九个可见层，白幕只曝光当下仍存活的演员及其姿势。
const CAST_BIT:=1<<18
## 回到战场、登车、半血结晶和最后一灯。
enum Shot { BOARD, DEBUT, CROWN, EXIT }
## 镜头的背板拷贝。只在光圈动画中启用。
var copy:=BackBufferCopy.new()
## 暗角、瞬时强光与上下遮幅。
var lens:=ColorRect.new()
## 伸缩灯墙，永远位于人物之后，立交桥之前。
var wall:=ColorRect.new()
## 车上表演层，继承世界的光照和真实遮挡。
var rigging:=Node2D.new()
## 按照实际仪式投射到衣领、帽带和双手的光。
var rim:=ShaderMaterial.new()
## 前景雨滴、飞溅与退场竖向的最后一盏灯。
var spray:=ColorRect.new()
## 主视口；与新闻底片、三维城市和角色棚的子视口严格分离。
var screen:Viewport
## 借用前的原始主画布变换。
var original:=Transform2D.IDENTITY
## 是否正在拍摄，重新进入时重新取样原有画布。
var borrowed:=false
## 仅本场人物。
var rig:Rig
## 帽子和墨镜有独立的抛物线和角速度。
var props:Array[Sprite2D]=[]
## 直接读取战斗画布的覆盖率，只有白幕的一秒钟需要额外渲染。
var matte:SubViewport
## 借过可见层的同画布节点，结束白幕或离树时精确归还。
var cast_members:Array[CanvasItem]=[]
## 摄影机是否处于低特效模式。
var reduced:=false
## 当前舞台镜头。
var shot:=Shot.BOARD
## 镜头局部时间，单位秒。
var age:=0.
## 此时重拍包络。
var kick:=0.
## 环境真实秒数。
var clock:=0.
## 最近一帧可用的城市新闻。
var video:Texture2D


## 将 [param source] 放在 [param host] 已有的战场里，不新增演员或世界。镜头是唯一的屏幕空间节点。
func setup(host:Node,source:Rig) -> void:
	name="CityHeartCamera"
	layer=51
	host.add_child(self)
	screen=get_viewport()
	rig=source
	copy.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)
	_surface(self,lens,preload("iris.gdshader"))
	_set_light(lens,&"performer",source.studio.get_texture())
	rim.shader=preload("edge_of_light.gdshader")
	host.add_child(rigging)
	rigging.name="RisingMarquee"
	rigging.top_level=true
	rigging.z_as_relative=false
	rigging.z_index=25
	rigging.visibility_layer=2
	_surface(rigging,wall,preload("proscenium.gdshader"))
	wall.size=Vector2(608.,296.)
	wall.position=Vector2(-304.,-251.)
	_set_light(wall,&"portrait",source.studio.get_texture())
	_surface(rigging,spray,preload("curtain.gdshader"))
	spray.z_as_relative=false
	spray.z_index=351
	spray.size=wall.size
	spray.position=wall.position
	for prop: Sprite2D in source.accessories: # 借用原角色实际佩戴的礼帽与墨镜。
		var piece:=Sprite2D.new() # 礼帽和墨镜各走一条弧线。
		piece.texture = prop.texture
		piece.z_as_relative=false
		piece.z_index=339
		piece.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		props.append(piece)
		rigging.add_child(piece)
	_board()


## 创建独立的 [param program] 材质，将 [param item] 置于 [param parent]；所有幕布不接收输入。
func _surface(parent:Node,item:ColorRect,program:Shader) -> void:
	var mat:=ShaderMaterial.new() # 每场独用，不写全局 Uniform。
	mat.shader=program
	item.material=mat
	item.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(item)


## 设置 [param item] 的 [param key] 为 [param value]。
func _set_light(item:CanvasItem,key:StringName,value:Variant) -> void:
	(item.material as ShaderMaterial).set_shader_parameter(key,value)


## 将 [param live] 新闻回送到左、右副屏。无采样能力时留出暗位。
func broadcast(live:Texture2D) -> void:
	if live!=video:
		video=live
		_set_light(wall,&"has_video",is_instance_valid(video))
		_set_light(wall,&"live",video)


## 在 [param a] 至 [param b] 打开，[param c] 至 [param d] 落幕。
func _window(a:float,b:float,c:float,d:float) -> float:
	return smoothstep(a,b,age)*(1.-smoothstep(c,d,age))


## 收起灯墙、撤掉镜头材质，普通战斗没有全屏拷贝或镜头偏移。
func _board() -> void:
	release()
	copy.hide()
	lens.hide()
	rigging.hide()
	rig.actor.material=rig.ink


## 归还视口；中断、返回地图及离开场景均安全。
func release() -> void:
	_clear_cast()
	if borrowed:
		if is_instance_valid(screen):
			screen.global_canvas_transform=original
		borrowed=false
		transform=Transform2D.IDENTITY


## [param feet] 是演员脚下的物理锚点，[param zoom] 是相机倍率，[param seat] 是希望锚点落到的画布像素。
## 全部世界画布一起移动，桥、桨叶和雨丝依旧先后经过镜头。屏幕边界外不采样。
func _travel(feet:Vector2,zoom:float,seat:Vector2) -> void:
	if not borrowed:
		original=screen.global_canvas_transform
		borrowed=true
	var size:=screen.get_visible_rect().size # 真实窗口小数误差一并计入。
	var shift:=(seat*size/FRAME-(screen.canvas_transform*feet)*zoom).clamp(size*(1.-zoom),Vector2.ZERO) # 限制在已渲染的城市内。
	var push:=Transform2D(0.,Vector2.ONE*zoom,0.,shift) # 所有参与合成的真实场景层共同推轨。
	screen.global_canvas_transform=original*push
	transform=push.affine_inverse()
	lens.size=size


## 摘镜时把同一套配饰从头骨上的原画位置抛出，由雨中逆风卷入远处。
func _shed() -> void:
	var delta := age - Rig.CHANGEOVER # 服装与道具在同一帧交接。
	for i:int in props.size(): # 礼帽向后，百叶镜向前。
		var piece := props[i] # 每件道具保留独立的飞行弧线。
		piece.visible = shot == Shot.CROWN and rig.bare and delta >= 0. and delta < .94
		if piece.visible:
			var prop := rig.accessories[i] # 隐藏后仍随原来的头骨读出佩戴位置。
			var worn := rig.deck_point(prop.to_global(prop.get_rect().get_center())) # 投影到揭面时的世界坐标。
			var d := delta * (1.19 if i == 0 else 1.54) # 墨镜比礼帽更快被甩出。
			var drift := Vector2((122. if i == 0 else -98.) * d, (-81. if i == 0 else -52.) * d + 149. * d * d) # 舞台局部像素。
			var ratio := prop.global_transform.x.length() * Rig.SCALE / rigging.scale.x # 道具离身前后尺寸连续。
			piece.position = rigging.to_local(worn) + drift
			piece.rotation = prop.global_rotation + d * (2.4 if i == 0 else -3.13)
			piece.scale = Vector2.ONE * ratio * (1. + .12 * d)
			piece.modulate = Color(.85, .9, .96, 1. - smoothstep(4.63, 5.08, age))


## 按照关节更新灯墙跟焦及甲板投影。[param feet] 为脚点，[param gaze] 为真实眼部坐标。
func _mount(feet:Vector2,gaze:Vector2) -> void:
	rigging.global_position=feet
	rigging.scale=Vector2.ONE*(Rig.SCALE/.209)
	rigging.show()
	var level:=0. # 升降屏的物理展开程度。
	var stage_rim:=0. # 衣物背光，白幕时逐渐构成剪影。
	match shot:
		Shot.DEBUT:
			level=_window(.73,2.45,5.22,6.68)
			stage_rim=level
		Shot.CROWN:
			level=_window(.34,2.29,4.06,5.02)
			stage_rim=_window(1.59,2.16,6.27,7.)
		Shot.EXIT:
			stage_rim=_window(.06,.86,3.88,4.29)
	var local:=(gaze-feet)/rigging.scale # 头、灯和后墙均以鞋底为原点。
	for surface:ColorRect in [wall,spray]: # 台口两面之间是实际战斗中的白爵士。
		_set_light(surface,&"scene",shot)
		_set_light(surface,&"t",age)
		_set_light(surface,&"clock",clock)
		_set_light(surface,&"focus",local)
		_set_light(surface,&"strength",level)
		_set_light(surface,&"kick",kick)
		_set_light(surface,&"reduced",float(reduced))
	wall.visible=level>.001
	var head:=rig.skull # 服装合成图中的头部骨骼，水痕从这里沿眼角滑落。
	rim.set_shader_parameter(&"head",Vector4(head.origin.x,head.origin.y,head.get_rotation(),head.x.length()))
	rim.set_shader_parameter(&"scene",shot)
	rim.set_shader_parameter(&"clock",clock)
	rim.set_shader_parameter(&"t",age)
	rim.set_shader_parameter(&"kick",kick)
	rim.set_shader_parameter(&"wet",rig.bare)
	rim.set_shader_parameter(&"weight",stage_rim)
	rim.set_shader_parameter(&"visibility",rig.presence)
	rim.set_shader_parameter(&"live",video)
	rim.set_shader_parameter(&"has_video",is_instance_valid(video))
	rig.actor.material=rim
	_shed()


## 为 [param actors] 的可见身体和白爵士主体借用曝光层。灯架、影子、子弹与倒下后的飞散物留在原场景。
func expose_cast(actors:Array) -> void:
	_clear_cast()
	_mark_chain(rig.actor)
	for actor:Character000Base in actors: # 抓取被暂停的这一个姿势，不在后续帧重扫战场。
		if is_instance_valid(actor) and is_instance_valid(actor.body) and not actor.is_death:
			_mark_chain(actor.body)
			_mark_children(actor.body)


## [param image] 到当前画布之间的祖先也要通过引擎的可见性检查，保留它们已有的其它位。
func _mark_chain(image:CanvasItem) -> void:
	var cursor:Node=image # 穿过逻辑容器，遇到其它画布或视口时停止。
	while cursor!=null and not cursor is Viewport and not cursor is CanvasLayer:
		if cursor is CanvasItem:
			var item:=cursor as CanvasItem # 祖先可能被多株植物共享。
			if (item.visibility_layer&CAST_BIT)!=0:
				break
			item.visibility_layer|=CAST_BIT
			cast_members.append(item)
		cursor=cursor.get_parent()


## 将 [param part] 内仍在显示的服装、植物和肢体放进同一块胶片，不进入其它视口。
func _mark_children(part:Node) -> void:
	for child:Node in part.get_children(): # 只沿角色原生身体树向下。
		if child is Viewport or child is CanvasLayer:
			continue
		if child is CanvasItem:
			var item:=child as CanvasItem # 不曝光角色身下的阴影和地面贴片。
			if not item.visible or item.name==&"_ground":
				continue
			if (item.visibility_layer&CAST_BIT)==0:
				item.visibility_layer|=CAST_BIT
				cast_members.append(item)
		_mark_children(child)


## 准确撤回借用位，保留期间发生的其它可见性变更。
func _clear_cast() -> void:
	for item:CanvasItem in cast_members: # 强退或回到选关时角色可能先离树。
		if is_instance_valid(item):
			item.visibility_layer&=~CAST_BIT
	cast_members.clear()


## [param amount] 大于零时让当前战斗画布投下剪影。雨、甲板和灯具不属于演员覆盖率。
func _expose(amount:float) -> void:
	if amount<.001:
		if age>2.39 and shot==Shot.CROWN and not cast_members.is_empty():
			_clear_cast()
		if is_instance_valid(matte):
			matte.render_target_update_mode=SubViewport.UPDATE_DISABLED
		return
	if not is_instance_valid(matte):
		matte=SubViewport.new()
		matte.name="ActorSilhouettes"
		matte.transparent_bg=true
		matte.size=Vector2i(FRAME)
		matte.disable_3d=true
		matte.gui_disable_input=true
		matte.canvas_cull_mask=CAST_BIT
		add_child(matte)
		RenderingServer.viewport_attach_canvas(matte.get_viewport_rid(),screen.world_2d.canvas)
		_set_light(lens,&"actor_mask",matte.get_texture())
	var ratio:=FRAME/screen.get_visible_rect().size # 主画布与遮罩的分辨率比。
	matte.global_canvas_transform=Transform2D(0.,ratio,0.,Vector2.ZERO)*screen.global_canvas_transform*screen.canvas_transform
	matte.render_target_update_mode=SubViewport.UPDATE_ALWAYS


## [param frame] 的演出时间为 [param at]，雨幕时钟为 [param seconds]。[param focus] 为真人眼睛，
## [param strength] 来自底鼓和演员动作，只有过场进入长镜头。
func direct(frame:int,at:float,seconds:float,focus:Vector2,strength:float) -> void:
	if frame==Shot.BOARD:
		if borrowed:
			_board()
		return
	shot=frame
	age=at
	clock=seconds
	kick=strength
	var feet:=rig.deck_point(Rig.FEET) # 始终以实际鞋底推镜。
	var seat:=feet # 反求世界画布在屏幕上的位置。
	var aperture:=0. # 上下遮幅。
	var iris:=0. # 焦深随镜头推进，演员同平面的雨点、落脚处始终保留细节。
	var flash:=0. # 大幅爆闪仅在揭面和死亡瞬间出现。
	var zoom:=1. # 真实画布倍率，不改变演员在场上的尺寸。
	var quiet:=0. # 聚焦时的四角衰减。
	var paper:=0. # 白幕。
	var shake:=0. # 反打瞬态。
	match shot:
		Shot.DEBUT:
			aperture=_window(.0,.51,6.17,7.04)
			var enter:=_window(.78,3.17,4.94,6.95) # 跟拍入场，从路面推到抬手。
			var salute:=_window(2.74,3.74,4.03,4.86) # 抬臂时再靠近半步。
			zoom+=2.43*enter+.76*salute
			seat=feet.lerp(Vector2(828.,658.),enter)+Vector2(-26.,115.)*salute
			iris=.49*enter+.13*salute
			quiet=aperture*.39
			flash=.13*exp(-absf(at-2.365)*17.)
			shake=.53*exp(-absf(at-2.365)*11.)
		Shot.CROWN:
			aperture=_window(.0,.62,6.25,7.24)
			paper=_window(.24,1.48,1.72,2.39)
			var rise:=_window(1.47,2.86,5.61,6.74) # 从白色战场的剪影推向真实演员。
			var look:=_window(4.04,4.81,5.31,6.09) # 睁眼反打，依旧是同一个角色。
			iris=.34*rise+.64*look
			zoom+=2.68*rise+6.22*look
			seat=feet.lerp(Vector2(756.,680.),rise)
			var reveal:=2.2848 if reduced else 9.90*.209/Rig.SCALE # 揭面后按可用镜头倍率回推脚点，简化模式也保留胸口与眼睛。
			seat=seat.lerp(Vector2(709.,349. if reduced else 392.)+(feet-focus)*reveal,look)
			flash=_window(4.035,4.18,4.36,4.92)
			shake=.69*exp(-absf(at-6.19)*8.)
			quiet=.84*_window(4.33,4.85,5.84,6.83)
		Shot.EXIT:
			aperture=_window(.04,.49,4.31,5.51)*.71
			var lean:=_window(.09,2.37,3.82,5.59) # 原道旁轻微靠近，始终看得到旁车、水迹和空下来的路。
			var drift:=smoothstep(.11,3.01,age) # 保留车辆行进时的惯性，灯灭后不向角色追焦。
			iris=_window(.23,1.76,4.04,5.48)
			zoom+=2.36*lean
			seat=feet.lerp(Vector2(943.-45.*drift,512.+38.*drift),lean)
			flash=.32*(1.-smoothstep(.016,.19,at))
			quiet=.27*_window(.12,1.38,3.91,5.35)
			shake=.29*exp(-at*11.)
	# 常态按墓地下游的画幅布置；特写按全身构图，避免帽檐和鞋底被裁断。
	zoom*=lerpf(1.,.209/Rig.SCALE,smoothstep(1.,3.29,zoom))
	if reduced:
		zoom=1.+minf(1.76,zoom-1.)*.73
		shake=0.
		flash*=.18
	_travel(feet,zoom,seat)
	_mount(feet,focus)
	_expose(paper)
	copy.show()
	lens.show()
	var to_film:=screen.global_canvas_transform*screen.canvas_transform # 摄影机变换叠加战场画布的原始缩放。
	var frame_size:=screen.get_visible_rect().size # 适配不同窗口下的归一化焦平面。
	var corner:=(to_film*rig.deck_point(Vector2.ZERO))/frame_size # 透明画布左上角。
	var span:=(to_film*rig.deck_point(Vector2(Rig.SIZE)))/frame_size-corner # 同屏演员矩形，随鞋跟和抬升同步。
	_set_light(lens,&"booth",Vector4(corner.x,corner.y,span.x,span.y))
	_set_light(lens,&"focus",to_film*focus/frame_size)
	_set_light(lens,&"glass",Vector4(0. if reduced else iris,quiet,paper,shake))
	_set_light(lens,&"curtain",aperture)
	_set_light(lens,&"tick",seconds)
	_set_light(lens,&"flash",flash)


## 任何退出路径都归还主视口。
func _exit_tree() -> void:
	if is_instance_valid(screen) and is_instance_valid(matte):
		RenderingServer.viewport_remove_canvas(matte.get_viewport_rid(),screen.world_2d.canvas)
	release()
