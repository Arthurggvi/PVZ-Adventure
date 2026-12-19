## 放映机的后幕。箱体背后实挂褶皱纱幕，先露一双眼，再放刚才的实录，最后换成实况皮影。
extends MeshInstance3D

## 实景平面和原画室。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 实时反拍和事故回放共享一台 2D 机，片门宽为台口的八成。
var gate := SubViewport.new()
## 和舞台原画相同的口型、眼神、受力点。
var shadow := preload("res://scripts/character/zombie_boss/carnival/principal.gd").new()
## 麦克风、绳索等道具沿用演员局部变换，与镜头使用同一实物。
var props := Node2D.new()
## 描在纱幕上的油墨和灯色。
var cloth := ShaderMaterial.new()
## 仅在绘制道具的帧借用当前演出节点，不驱动演出时钟。
var _show: Node
## 本次摔倒的第一格脚底接触画面。
var _land := -1

## 把幕挂在最后一道吊架内侧。频闪和褶皱全在片门后计算，人物只画一次。
func _ready() -> void:
	var roll := QuadMesh.new() # 纵向细分留给重锤带动的波浪，不逐帧生成三角形。
	roll.size = Vector2(2304,538)/0.85
	roll.subdivide_width = 191
	roll.subdivide_depth = 23
	mesh = roll
	position = Plan.lift(Vector2(800,61),0.85)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.size = Vector2i(1280,384)
	gate.disable_3d = true
	gate.transparent_bg = true
	gate.gui_disable_input = true
	gate.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(gate)
	gate.add_child(shadow)
	shadow.add_child(props)
	props.draw.connect(_prop)
	cloth.shader = preload("res://scripts/character/zombie_boss/carnival/proscenium.gdshader")
	cloth.set_shader_parameter(&"gaze",load("res://assets/adventure/carnival/rush/maskoff.webp"))
	cloth.set_shader_parameter(&"plate",gate.get_texture())
	material_override = cloth

## 透明片只取道具，不绘制预警圈、伤害和前景破片。
func _prop() -> void:
	if is_instance_valid(_show) and _show.acts.number!=null and _show.acts.number.handheld:
		_show.acts.number.paint(props,true)

## [param stage] 提供真实跌落记录。[param t] 到第三拍恰好坐到地上，最后一拍被手摇倒回。
## 返回当次胶片曝光。跳过过场时仍使用剧场补拍的同一套记号。
func _fall(stage: Node, t: float) -> Array:
	var tape: Array = stage.feeds.gag # 包含身形、手势与脚底在空中的实际高度。
	if _land<0:
		_land = mini(43,tape.size()-1)
		for i: int in tape.size(): # 第一个落地帧，避免声卡起拍的细小误差。
			if tape[i][0]==&"pratfall1":
				_land = i
				break
	var phase := fposmod(t,6.0) # 三拍坠落、两拍瞪眼、最后一拍倒带。
	var frame := _land*minf(1.0,phase/3.0)+maxf(0.0,phase-3.0)*13.0 # 落地后的伸缩仍沿原格数。
	if phase>=5.0:
		frame = (tape.size()-1)*(6.0-phase)
	return tape[clampi(floori(frame),0,tape.size()-1)]

## [param stage] 为台上当前镜头，[param show] 为灯光和动作表。屏幕未毁时不额外曝光人物。
func project(stage: Node, show: Node) -> void:
	_show = stage
	var beat: float = stage.house.music.beat # 少量漂移只跟随唱片。
	var time: float = show.replay # 砸完屏幕两拍后的胶片时间。
	var t: float = show.hammer # 巨型话筒使用同一瞬间的真实位置。
	var solo := smoothstep(2.92,4.01,t)*(1.0-smoothstep(23.02,23.77,t)) # 从第一次变大到最后一次着地。
	var replay: bool = time>=0.0 and time<11.0 and solo==0.0 and show.dispute<0.0 # 放完两次再换机位。
	var lamp := maxf(solo,smoothstep(-0.01,0.13,time)) # 等实际屏幕销毁后才点亮。
	var punch: float = show.attack # 与下层撞击共享的余震。
	var focus := Vector2(946.0-77.0*show.spread,169.0) # 右侧空场的视觉中心。
	if replay:
		focus.x += 69.0
	if solo>0.0:
		focus.x = lerpf(focus.x,820.0,solo)
	var heat := 1.0-smoothstep(0.02,0.96,absf(time-3.0)) if replay else 0.0 # 第一回丢脸后的停格。
	cloth.set_shader_parameter(&"score",Vector4(beat,punch,show.slam,show.quiet))
	cloth.set_shader_parameter(&"spot",Vector4(focus.x,focus.y,lamp,solo))
	cloth.set_shader_parameter(&"ink",Vector4(show.litho,1.0 if replay else 0.0,heat,show.spread))
	if lamp<=0.0:
		return
	var live: Node = stage.rig.star # 演员原点随所在行和起跳脊线移动。
	var take: Array = _fall(stage,time) if replay and not stage.feeds.gag.is_empty() else stage.feeds._capture() # 回放绝不调用动作采样。
	var pose: StringName = take[0] # 快速切到谢幕时可能已经清场。
	if pose.is_empty():
		return
	var size := lerpf(647.0+39.0*punch,375.0,solo) # 特写绕眼心，皮影给锤头留出摆动范围。
	if replay:
		size = 426.0 if time<6.0 else 635.0
	var turn: float = take[1] # 摔倒时在片面内完成旋转。
	var shape: Vector2 = take[2] # 原画换片的缩放。
	shadow.expose(pose,Vector2.ZERO,size,turn,shape)
	shadow.speak(take[3],take[4],take[5])
	shadow.light(0.82)
	var target := focus-Vector2(160,-54) # 片面左上角对应实际台口的 (160,-54)。
	var center := shadow.eyes # 眼心保留三分之二，两侧头饰可出片。
	if replay:
		var at: Vector2 = take[6] # 实录腾空位移。
		target += Vector2(0.46*at.x,37+clampf(at.y*0.65,-99.0,0.0))
		center = center.lerp(shadow.offset+shadow.region_rect.size*0.5,0.47)
	elif solo>0.0:
		var reach: Vector2 = stage.acts.number.cap-stage.acts.number.hand # 越过肩的麦克风从另一侧落下。
		target.x -= clampf(reach.x*0.47,-136,136)*solo
		target.y += 9*solo
		center = center.lerp(shadow.offset+shadow.region_rect.size*0.5,solo*0.86)
	shadow.position = target-(center*shadow.scale).rotated(turn)
	props.visible = not replay and stage.acts.number!=null and stage.acts.number.handheld
	if props.visible:
		props.transform = live.global_transform.affine_inverse()
		props.queue_redraw()
	gate.render_target_update_mode = SubViewport.UPDATE_ONCE
