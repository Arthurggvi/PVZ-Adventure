## 图鉴里的钟楼陈列窗。单独取景，复用实战肩胛、六次折返和所有眼睑，不创建战斗会话。
extends Node2D

## 暗廊尽头的一重擒纵机构。
const Arch := preload("res://scripts/adventure/clock_tower/eternity/archivolt.gd")
## 飞行总谱，与实战共用招式编号和六次往返时长。
const Flight := preload("res://scripts/adventure/clock_tower/eternity/flight.gd")

## 陈列镜头跟随体轴，飞越屏幕的行程压缩到画框内。翼骨和眼球仍由真实时序驱动。
class Specimen extends Flight:
	## [param pixel] 是原实战航线的投影位置，[param seconds] 是陈列时间。
	func stage(pixel: Vector2,seconds: float) -> void:
		var offset := pixel-home # 相对首领在七行上方的停驻点。
		var s := size/(1.09 if diving else 2.27) # 飞行时镜头跟随，保留近大远小。
		var shift := Vector3(3.67*tanh(offset.x*.003),-3.28*tanh(offset.y*.0026),.0) # 追踪过程中留下少许位移。
		if diving:
			shift = Vector3((pixel.x-711.)*.009,(401.-pixel.y)*.009,.0)
		var orientation := Basis(Vector3.BACK,roll)*Basis(Vector3.UP,bank)*Basis(Vector3.RIGHT,incline) # 三副翼与实战采用共同的体轴。
		root.transform = Transform3D(orientation.scaled(Vector3.ONE*s),shift)
		lens = root.transform.affine_inverse()*observer
		pose(seconds)

## 固定画框的两倍采样，兼容详情页的独立视口。
const SIZE := Vector2i(390,300)
## 竖向经过整座门环的虚拟镜头。
var lens := Camera3D.new()
## 立体首领，仅属于这一个详情页。
var bird: Specimen
## 最后一层塔门，倒行时与齿轮一起逆转。
var arch: Arch
## 以实战密度场驱动天光，不读取正在进行中的战场。
var mist := ShaderMaterial.new()
## 当前章的招式。
var verse := Flight.Song.REST
## 上一帧到展示开始的总秒数。
var total := 9.
## 该招式已演示的秒数。
var age := .0
## 到这一秒停止本次演示，仍保留待机。
var end := .0
## 灰烬反应独立于四式。
var backward := false
## 当前为坠落阶段。
var winter := false
## 环架走过的秒数，回拨以后保留偏移。
var wheel := .0

## 使用一个带深度缓冲的局部空间。相机关停和纹理释放随预览一起发生。
func _ready() -> void:
	var glass := SubViewport.new() # 外层图鉴只渲染二维画布，内层保留三维深度。
	glass.size = SIZE*2
	glass.own_world_3d = true
	glass.gui_disable_input = true
	glass.transparent_bg = true
	glass.msaa_3d = Viewport.MSAA_2X
	glass.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(glass)
	var veil := ColorRect.new() # 与战斗镜头相同的体云。
	veil.size = Vector2(SIZE)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mist.shader = preload("res://shaders/adventure/clock_tower/incense.gdshader")
	var density := Image.create_from_data(256,256,false,Image.FORMAT_RG8,Flight.BANK.get_meta(&"density")) # 微型展柜也保持真实体积遮挡。
	mist.set_shader_parameter("slice",ImageTexture.create_from_image(density))
	veil.material = mist
	add_child(veil)
	var image := Sprite2D.new() # 对准图鉴画框左上角。
	image.centered = false
	image.texture = glass.get_texture()
	image.scale = Vector2.ONE*.5
	add_child(image)
	var nave := Node3D.new() # 陈列空间不进入战场的摄影视口。
	glass.add_child(nave)
	nave.add_child(lens)
	lens.fov = 32.
	lens.make_current()
	arch = Arch.new(nave,1,false)
	arch.root.position = Vector3(.0,.0,-4.37)
	arch.root.scale = Vector3.ONE*1.124
	bird = Specimen.new(nave)

## [param phase] 按实战阶段选择穹顶日光或坠井余烬。
func tune(phase: int) -> void:
	winter = phase==2
	mist.set_shader_parameter("apse",true)
	mist.set_shader_parameter("optic",Vector4(.43,.36,1.,1. if winter else .0))
	play_horarium("")

## [param id] 与图鉴数据使用同一稳定名称。空值回到待机。
func play_horarium(id: String) -> void:
	set_process(true)
	age = .0
	backward = id=="reverse"
	end = .0
	verse = Flight.Song.REST
	match id:
		"chime":
			verse = Flight.Song.CHIME
			end = 3.5
		"glare":
			verse = Flight.Song.GLARE
			end = 6.
		"zenith":
			verse = Flight.Song.ZENITH
			end = 6.5
		"flight":
			verse = Flight.Song.FLIGHT
			bird.chart(winter)
			end = Flight.DEPART+bird.period*6.+1.74
		"reverse":
			end = 1.123
	_process(.0)

## [param delta] 只推进本体。碰撞、屏幕震动、植株状态和全局音响都留在关卡里。
func _process(delta: float) -> void:
	total += delta
	age += delta
	if age>=end:
		verse = Flight.Song.REST
		backward = false
	var back := 1.-smoothstep(.0,1.123,age) if backward else .0 # 同一秒里的机械倒旋。
	wheel += delta*(1.-8.*back)
	var azimuth := .177*sin(total*.182) # 侧移观察眼窝、覆羽和外翼的前后关系。
	var target := Vector3(.0,-.38,.0) # 略低的观察中心，留出翼梢。
	var camera := Vector3(.0,.351,37.11).rotated(Vector3.UP,azimuth) # 在门轴之前的小弧上观察。
	lens.look_at_from_position(camera,target,Vector3.UP)
	bird.observer = camera
	bird.conduct(total,verse,age,delta,Vector2(679.,436.),5. if winter else -1.,back)
	mist.set_shader_parameter("motion",Vector4(total,bird.charge,back,bird.away))
	arch.resume(wheel,bird.charge*.493,1. if winter else .0)
