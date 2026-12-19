## 右银幕后的小隔间。带走话筒的兔子还兼任导播，关掉画面以后才能抓到它在按重放。
extends Node2D

## 银幕后侧同一条弧形木板上的砌口。
const CENTER := Vector2(1192,217)
## 上台视锥。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 臂章、纸灯和敷色工具。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 耳机、捧腹、两爪和蹿起来的四张原画。
var _cel := load("res://assets/adventure/carnival/rush/producer.webp") as Texture2D
## 拆机时两根断线先晃，玻璃着地后再开窗。
var age := 0.0
## 电闸打开的秒数。
var live := 0.0
## 窗框开启量。最后五格拉死。
var gate := 0.0
## 最后一场小品时钟，负数为在打。
var finale := -1.0
## 录音盘和反拍手势取本帧的唱片位置。
var beat := 0.0
## 破防时带头鼓倒掌。
var gloat := false
## 投影机接电比例，决定导播按键和左盘弧灯的状态。
var throwing := 0.0
## 话筒落下时钻到控台后面；退场时重新露头。
var dodge := 0.0
## 真实柜体从头顶落下时，以它的底框遮住机房和两截吊索。
var _wipe := ShaderMaterial.new()

## 机房先于备用屏出现。初始材质放行整个画面。
func _ready() -> void:
	_wipe.shader = preload("res://scripts/character/zombie_boss/carnival/occlusion.gdshader")
	material = _wipe

## [param stage] 提供机位、唱片和右屏断点。[param dt] 为幕台实秒，跟观众共用一个时钟。
func cue(stage: Node, dt: float) -> void:
	# 备用机的下边框经过机房时才把隔间遮住。侧台近景不让门板穿过玻璃。
	visible = stage.feeds.torn==1 and stage.feeds.spare<stage.feeds.FALL
	if not visible:
		age = 0.0
		live = 0.0
		return
	age += dt
	beat = stage.band.needle.beat
	var operator_laughs: bool = stage.acts.seats.left>0.0 or stage.acts.seats.snicker<1.07 # 正在起哄。
	finale = stage.clock if stage.reel==&"exit" else -1.0
	if stage.red_show==null:
		throwing = 0.0
		dodge = 0.0
	if stage.acts.title!=&"ban" or stage.acts.number.shattered:
		if live<=0.0:
			stage.band.fx(&"clack",-12.3,0.69)
		live += dt
	gate = smoothstep(0.14,0.72,live)*(1.0-smoothstep(3.91,4.10,finale))
	gloat = operator_laughs if finale<0 else finale<3.53
	var room: Node = stage.house.room # 门框离舞台口约半个台阶。
	position = room.project(Plan.lift(CENTER,0.79))
	var edge: Vector2 = room.project(Plan.lift(CENTER+Vector2(156,0),0.79)) # 让推轨时的门框跟着内景缩放。
	scale = Vector2.ONE*(edge-position).length()/156.0
	rotation = (edge-position).angle()
	if stage.feeds.spare>=0.0:
		_mask_edge(stage)
	queue_redraw()

## 从 [param stage] 刚曝光的三维柜体求前框下沿；近景横摇时，吊线也跟着一段一段被挡住。
func _mask_edge(stage: Node) -> void:
	var panel: RefCounted = stage.house.relay._fittings[1] # 砸下去的始终是右屏。
	var plane: Basis = panel._pane # 真正的柜面和边框宽度。
	var bottom := -0.5-13.0/plane.y.length() # 玻璃下缘再往外十三个单位，取铜条内沿。
	var camera: Node = stage.house.room # 投影相对剧院根节点。
	var mount: Transform3D = panel._body.transform # 包括下坠、歪斜和吊架震动。
	var local := transform.affine_inverse() # 画笔在机房本地空间。
	var a: Vector2 = local*camera.project(mount*(plane*Vector3(-0.45,bottom,0))) # 内侧端点。
	var b: Vector2 = local*camera.project(mount*(plane*Vector3(0.45,bottom,0))) # 外侧端点。
	var normal := Vector2(a.y-b.y,b.x-a.x).normalized() # 只保留朝地板的一侧。
	_wipe.set_shader_parameter(&"edge",Vector3(normal.x,normal.y,-normal.dot(a)))

## 失去吊重的插头绕 [param side] 那一端的固定点衰减摆动。
func _cut_wire(side: int) -> void:
	var root := Vector2(154.0*side,-190) # 两端悬索留下的黑影。
	var span := 104.0 if side<0 else 151.0 # 一长一短。
	var swing := (0.53*exp(-0.99*age)+0.022)*sin(age*(6.4-0.62*side))*side # 断面弹起后错相摆动。
	var cord := Vector2.DOWN.rotated(swing+side*0.097) # 透视中的垂线。
	var plug := root+cord*span # 接头。
	draw_line(root,plug,Color("0b0712"),4.9,true)
	draw_line(root+Vector2(1.2,0),plug+Vector2(1.2,0),Color("794035"),1.0,true)
	draw_line(plug,plug+cord*11,Color("160d18"),10,true)
	draw_line(plug+cord*8,plug+cord*11,Color("cb643b"),10,true)
	draw_line(plug+cord*11,plug+cord*18,Color("f8b85b"),3.2,true)
	if age<1.67 and fposmod(age*11.0+side*0.21,1.0)<0.48:
		var spark := plug+cord*18 # 三拍就停，战斗里不保留破碎细光。
		Art.gleam(self,spark,10.0,Color("fff2bd"))
		for i: int in 4: # 垂向短电弧。
			var ray := Vector2.DOWN.rotated(sin(34.0*age+1.9*i)*1.4) # 两到四根亮丝。
			draw_line(spark+ray*6,spark+ray*(14+8*sin(13*age+i)),Color("ffcd59"),1.5,true)

## 两台盘带机的转轴。[param side] 为左右侧；暂停重放后转盘惯性空转。
func _spool(side: int) -> void:
	var core := Vector2(104*side,-1) # 电唱机的银边筒芯。
	var idle := sin(beat*PI)*0.07 # 进带与收带速度微差。
	draw_circle(core,29,Color("0a0712"),true,-1,true)
	draw_circle(core,25.5,Color("75494a"),true,-1,true)
	draw_circle(core,25,Color("de9055"),false,1.35,true)
	draw_circle(core,17,Color("c46c40"),false,1.0,true)
	for i: int in 5: # 铝盘上的五枚透孔。
		var p := core+Vector2.from_angle(beat*PI*0.25+i*TAU/5.0+side*idle)*14.8 # 每八拍一圈。
		draw_circle(p,6.2,Color("1c0e1a"),true,-1,true)
	draw_circle(core,4.3,Color("ffcb89"),true,-1,true)
	draw_circle(core,2.1,Color("380618"))

## 小隔间与放映用脚灯同色，音响大笑时克制性地亮跳一下。
func _operator() -> void:
	var alarm := finale>=3.53 or dodge>0.38 # 发现镜头在拍自己。
	var in_lens := finale>=3.29 # 摆在台前的半秒。
	var lift := clampf((finale-3.53)/0.14,0,1) # 一惊，直立，再蹲回工作台。
	var pose := 3 if alarm else (1 if gloat else (0 if fposmod(beat,8)<2 else 2)) # 点按、仰笑、装乖、吃惊。
	var pop := 4.0*lift*(1.0-lift)*13.0 if alarm else (1.0+sin(beat*PI*2.0))*(3.8 if gloat else 1.2) # 起跳强度。
	var top := Vector2(-58+9*dodge,-60-pop+21*smoothstep(3.88,4.06,finale)+42*dodge) # 滑到桌下。
	var rect := Rect2(top,Vector2(116,116+pop*0.21-42*dodge)) # 只在形变极值保持两格。
	var size := _cel.get_size()*0.5 # 每格含少量透明边。
	var tint := Color("fffada") if in_lens else (Color("ffd7be") if gloat else Color("dda499")) # 不跟左图争亮。
	var crop := Rect2(Vector2(pose%2,pose>>1)*size+Vector2(1,1),size-Vector2(3,3)) # 透底 atlas。
	draw_texture_rect_region(_cel,rect,crop,tint)
	if alarm and finale<3.88:
		for i: int in [-1,1]: # 兔耳两侧纸片似的惊跳符号。
			var a := Vector2(i*48,-35-pop) # 锐角指向耳机。
			draw_colored_polygon(PackedVector2Array([a,a+Vector2(16*i,-22),a+Vector2(24*i,-12)]),Color("fff4b7"))

## 实木窗口、幕后的两个放映盘、调音板与门把。盒体塌下来才允许关门。
func _draw() -> void:
	draw_rect(Rect2(-154,-76,308,158),Color("080614a0"))
	draw_rect(Rect2(-148,-75,296,149),Color("501328"))
	draw_rect(Rect2(-147,-74,294,147),Color("b25a3d"),false,2)
	draw_rect(Rect2(-141,-69,282,135),Color("100816"))
	if gate>0:
		Art.halo(self,Vector2(0,-5),111,Color("da363650"))
		if finale>=3.31:
			var shutter := smoothstep(3.91,4.08,finale) # 反打灯与卷帘同时熄灭。
			var surprise := 1.0-smoothstep(3.53,3.77,finale) if finale>=3.53 else 0.0 # 白热的那一格先照到墙。
			Art.halo(self,Vector2(0,-8),104,Color(1.0,0.33+0.47*surprise,0.11,0.76*(1.0-shutter)))
		for side: int in [-1,1]: # 两块镜像的铝盘与回流带。
			_spool(side)
			draw_line(Vector2(97*side,-51),Vector2(111*side,-51),Color("84392b"),3)
		if throwing>0.0:
			Art.halo(self,Vector2(-104,-1),58,Color(1.0,0.45,0.09,throwing*0.97))
			draw_circle(Vector2(-104,-1),11,Color(1.0,0.94,0.8,throwing))
		_operator()
		draw_colored_polygon(PackedVector2Array([Vector2(-139,51),Vector2(-81,28),Vector2(81,28),Vector2(139,51)]),Color("51172b"))
		draw_rect(Rect2(-138,50,276,20),Color("270c1c"))
		draw_rect(Rect2(-138,49,276,2),Color("e2864b"))
		for j: int in 6: # 四个推子与两个监听键。
			var pin := Vector2(-77+j*15,40) # 桌面看起来只是两个亮面。
			draw_line(pin+Vector2(4,-8),pin-Vector2(4,-8),Color("210e23"),4,true)
			var knob := pin+Vector2(-2,4)*sin(beat*1.5+j*0.66) # 摸鱼时机器还在工作。
			draw_line(knob-Vector2(4,0),knob+Vector2(4,0),Color("b37652"),3,true)
		Art.oval(self,Vector2(33,40),Vector2(13,4.8),Color("0e0a17"))
		Art.oval(self,Vector2(33,37),Vector2(10,4.3),Color("f7353a"))
		Art.oval(self,Vector2(33,36),Vector2(9.5,2.7),Color("ffd083"))
		draw_line(Vector2(61,40),Vector2(78,40),Color("ab4c36"),4.0)
	var latch := lerpf(64,-70,gate) # 拉下来的红漆木卷帘。
	if gate<1.0:
		draw_rect(Rect2(-140,-70,280,latch+71),Color("401120"))
		for j: int in 9: # 卷帘在上沿叠好。
			var seam := latch-15*j # 木条边缘的暗缝。
			if seam< -70:
				break
			draw_rect(Rect2(-140,seam,280,2),Color("240813"))
			draw_rect(Rect2(-138,seam-1.3,276,1.3),Color("792234"))
		draw_line(Vector2(-12,latch-8),Vector2(12,latch-8),Color("df975c"),4.5)
	draw_line(Vector2(-146,-69),Vector2(146,-69),Color("220914"),7)
	draw_line(Vector2(-150,70),Vector2(150,70),Color("9a4b38"),4)
	draw_line(Vector2(-152,75),Vector2(152,75),Color("290914"),6)
	var light := Vector2(0,-75) # 只留一盏录制灯。
	draw_circle(light,10.0,Color("170716"),true,-1,true)
	if gate>0:
		Art.halo(self,light,27,Color("ff382ac7"))
	draw_circle(light,6.2,Color("ffb69c") if gate>0 else Color("730d24"),true,-1,true)
	for side: int in [-1,1]: # 索子在更近的一道景片上。
		_cut_wire(side)
