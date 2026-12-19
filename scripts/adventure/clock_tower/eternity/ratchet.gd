## 逆向走时的实物倒影。用入口同一副表圈和天使的十三齿擒纵，把三秒沿角膜逐齿扣回。
extends "res://scripts/adventure/clock_tower/eternity/rig.gd"

## 钟面投影跟随承台的镜头标定。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 让逆走用的齿盘和旋针都接到同一束斜光。
const GLINT := preload("res://shaders/adventure/clock_tower/ratchet.gdshader")
## 逆行时每个分度都把刚刚散出的石英收回到铜槽。
const Crystal := preload("res://scripts/adventure/clock_tower/eternity/prisms.gd")
## 针尖上的三轮六十刻闪点，只在表盘出现时绘制。
var chips := ShaderMaterial.new()
## 引擎内十二分度外框的半径。
const RIM := 11.92
## 表圈后的十三齿轮。每次啮合一齿，外刻度前的针相应逆行一秒。
var drive: MeshInstance3D
## 唯一的实心指针。
var hand: MeshInstance3D
## 十三支外侧晷针沿铜槽滑入，不跟着内轮空转。
var latches: Array[MeshInstance3D] = []
## 指针的高光不被表圈的残影淹没。
var brass := ShaderMaterial.new()
## 承台背后的大翼可透过面圈，右舷投影在原有的印座轴线上。临镜飞翼总在其前。
const DEPTH := 52.37

## 在 [param parent] 上复用现有硬表面构件，保留镂空和错层。受击判定与机芯时间均不由此处控制。
func _init(parent: Node3D) -> void:
	super(parent)
	surface.shader = GLINT
	brass.shader = GLINT
	brass.set_shader_parameter("needle",true)
	brass.render_priority = 2
	put(root,"epoch")
	drive = put(root,"thirteen",Vector3(.0,.0,.679))
	hand = put(root,"hourhand",Vector3(.0,.0,1.124))
	hand.material_override = brass
	for i: int in range(13): # 嵌入一圈向内的止动爪。
		latches.append(put(root,"gnomon"))
	var shower := MultiMeshInstance3D.new() # 三次走时共用一批棱晶，直接在顶点着色器里计算归位。
	shower.multimesh = MultiMesh.new()
	shower.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	shower.multimesh.use_custom_data = true
	shower.multimesh.mesh = Crystal.crystal()
	shower.multimesh.instance_count = 180
	shower.multimesh.custom_aabb = AABB(Vector3(-103.,-103.,-47.),Vector3(206.,206.,94.))
	chips.shader = preload("res://shaders/adventure/clock_tower/retrace.gdshader")
	chips.render_priority = 1
	shower.material_override = chips
	shower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i: int in range(180): # 每一齿只收回一组散开的六十刻。
		shower.multimesh.set_instance_transform(i,Transform3D.IDENTITY)
		shower.multimesh.set_instance_custom_data(i,Color(float(i%60),float(i/60),.0,1.))
	root.add_child(shower)
	root.hide()

## 受击位置 [param focus] 固定于主眼或右舷印座。[param elapsed] 以秒给出上弦至停驻的时间，
## [param teeth] 由擒纵的真实转角换算。[param outside] 表示真身已飞离，锁定更靠右的印座。
func expose(focus: Vector2,elapsed: float,teeth: float,outside: bool) -> void:
	root.visible = elapsed>=.0 and elapsed<1.218
	if not root.visible:
		return
	var camera := Deck.camera() # 直接反投影到真实的观察轴上。
	var distance := 44.653 if outside else DEPTH # 归轴时略微突出右舷导轨，近处的实体依然可以遮住下侧。
	var center := camera*(Vector3(focus.x-711.,400.-focus.y,-Deck.FOCAL)*(distance/Deck.FOCAL)) # 光心固定在受击那一帧。
	var seat := 1.-smoothstep(.0,.241,elapsed) # 向内落座的短促行程。
	var leaving := smoothstep(.953,1.227,elapsed) # 第三齿扣住才收回金属件。
	var tilt := Basis(Vector3.UP,-.438-.39*seat)*Basis(Vector3.RIGHT,.193+.173*seat) # 偏轴反照，避免正面投影压平厚度。
	var scale := (144. if outside else 213.)*distance/(Deck.FOCAL*RIM) # 圆心在甲板上时避开相邻种植区。
	scale *= (1.+.617*seat)*(1.-.701*leaving*leaving)
	root.transform = Transform3D((camera.basis*tilt).scaled(Vector3.ONE*scale),center)
	var tooth := fposmod(elapsed/.319,1.) # 挡爪在扣住时轻微回弹。
	var impulse := sin(PI*tooth*2.)*exp(-5.163*tooth) if elapsed<.957 else .0 # 转动停止后机构不再继续抖动。
	var angle := teeth*TAU/13. # 每一齿推进一个真实齿距。
	drive.basis = Basis(Vector3.BACK,angle-.037*impulse).scaled(Vector3.ONE*3.146)
	var spoke := Basis(Vector3.BACK,-PI*.5+(teeth-3.)*TAU/60.-.028*impulse) # 只沿内轮走，瞳心仍可清楚看见。
	hand.transform = Transform3D(spoke*Basis.from_scale(Vector3(1.778,2.838,2.719)),spoke*Vector3(7.063,.0,1.127))
	for i: int in range(latches.size()): # 各个晷针先从破口外面归位，再按齿顶轨迹径向收放。
		var a := TAU*i/13.+PI*.5 # 每个止动爪所在的径向。
		var axis := Vector3(cos(a),sin(a),.0) # 框上的槽只容许径向行程。
		var lag := .118*(1.-sin(a)) # 上侧的金针在一次上弦中先落座。
		var free := 1.-smoothstep(lag,.351+lag,elapsed) # 弧外散开的相位。
		var rise := .436*(1.-cos(teeth*TAU)) # 经过齿顶先退开，正点落锁。
		var at := axis*(11.643+rise+free*6.415)+Vector3.BACK*(.797+free*2.334) # 回锁时不穿过表面。
		var frame := Basis(Vector3.BACK,a)*Basis(Vector3.RIGHT,free*.941) # 轴向倾倒先于径向位移完成。
		latches[i].transform = Transform3D(frame.scaled(Vector3.ONE*1.527),at)
	var timing := Vector3(elapsed,teeth,float(outside)) # 数字沿表圈显出，收束随针尖熄灭。
	surface.set_shader_parameter("epoch",timing)
	brass.set_shader_parameter("epoch",timing)
	chips.set_shader_parameter("epoch",timing)
