## 天井裂开的光照。掠入的侧光抛下真实羽影，月食反打在弧形羽背与湿润的角膜上。
extends RefCounted

## 从甲板的大视口投影到右舷。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 前景副相机随翼层隔离，蜘蛛只接受自己的井口灯。
const MASK := 1<<18
## 七印接受同一束日光，开场镜头与掠翼特写不会带上它们。
const SEALS := 1<<14
## 有实影的侧上方长窗。
var window := DirectionalLight3D.new()
## 钟面另一侧透入的强反光。
var eclipse := DirectionalLight3D.new()
## 在主相机空间下的投影光源，默认从偏左上方射入。
var location := Vector2(.45,.196)
## 以实际演奏时间平滑窗影，和玩家的帧率解耦。
var last_sample := .0
## 远景镜头和当前井口的中心点。
var rear: Camera3D
## 入场时的天文盘。
var rose: Node3D
## 坠落中的另一侧光源。
var abyss: Node3D
## 透射光的强度由光源的实际夹角决定。
var energy := 1.
## 原生战斗像素中的可见矩形，交给与机台共用的偏轴镜头。
var bounds := Rect2(Vector2.ZERO,Deck.VIEW)

## [param space] 为机体所属的空间。光源单独挂载，避免受翼根的反射变换影响。
func _init(space: Node3D) -> void:
	for lamp: DirectionalLight3D in [window,eclipse]: # 仅作用在六翼世界内。
		lamp.layers |= MASK
		lamp.light_cull_mask = MASK|SEALS
		lamp.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		lamp.light_specular = .0
		space.add_child(lamp)
	window.shadow_enabled = true
	window.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	window.directional_shadow_max_distance = 99.
	window.directional_shadow_pancake_size = 27.
	window.shadow_bias = .021
	window.shadow_normal_bias = .526
	window.shadow_blur = 1.47
	window.shadow_reverse_cull_face = false
	window.light_color = Color(1.,.879,.761)
	eclipse.light_color = Color(.973,.746,.481)

## [param camera] 是井筒镜头，[param ring] 为主钟月食，[param pit] 是井底深渊。
func bind(camera: Camera3D,ring: Node3D,pit: Node3D) -> void:
	rear = camera
	rose = ring
	abyss = pit

## 以 [param origin] 的世界坐标为中心，按 [param now] 的两侧摆幅与 [param fall] 的光位变化确定主光。
## [param power] 是眼球释放的微弱照明，[param collapse] 为离场时的退光。
func expose(origin: Vector3,now: float,fall: float,power: float,collapse: float) -> void:
	var follow := 1.-exp(-11.38*maxf(.0,now-last_sample)) # 与上一帧之间跨过的光照响应比例。
	last_sample = now
	var aim := Vector2(701.,102.) # 图鉴沿用高侧光，实战取天井的真实投影。
	var center := Vector2(.23,.06) # 肩部的受光中心。
	var frame := Basis.IDENTITY # 图鉴模型在本地坐标下。
	if is_instance_valid(rear):
		frame = Deck.camera().basis
		center = (Deck.project(origin)-bounds.position)/bounds.size
		var source := abyss if fall>.562 else rose # 旧天光到深渊的过渡由光晕跟随。
		if is_instance_valid(source) and not rear.is_position_behind(source.global_position):
			location = location.lerp((rear.unproject_position(source.global_position)/rear.get_viewport().get_visible_rect().size).clamp(Vector2(.17,-.113),Vector2(.9,.731)),follow)
		aim = location*Deck.VIEW
	var difference := aim/Deck.VIEW-center # 光源相对瞳心的偏移。
	var golden := Vector3(-.739+.027*sin(now*.261)+.431*difference.x,.585+.061*cos(now*.394),.443+.036*sin(now*.396)) # 斜穿翅根的上层长窗光。
	var rim := Vector3(difference.x*2.586,.286-difference.y*1.321,-.757) # 从背后擦过飞羽的逆光。
	var aperture := 1.-smoothstep(5.724,6.434,now) if rear!=null else .0 # 穹顶的固定长窗，向上穿过表盘边缘。
	var lock := smoothstep(2.341,3.609,now)*(1.-smoothstep(3.936,4.543,now)) # 停针前最后一次遮光。
	if aperture>.0:
		golden = golden.lerp(Vector3(-.733-.18*lock,.697,.409-.39*lock),aperture)
		rim = rim.lerp(Vector3(.394,.416,-.841),aperture)
	if rear==null:
		golden = Vector3(-.768,.531,.534)
		rim = Vector3(.677,.569,-.728)
	window.global_basis = Basis.looking_at((-(frame*golden)).normalized(),Vector3.UP)
	eclipse.global_basis = Basis.looking_at((-(frame*rim)).normalized(),Vector3.UP)
	energy = (1.-.854*collapse)*(.849+.024*sin(now*.871)+.114*power)
	window.light_energy = 1.24*energy*(1.-aperture*(.097+.791*lock))
	eclipse.light_energy = (1.16+.313*fall)*energy*(1.-aperture*.23)
	window.light_color = Color("ffefe4").lerp(Color("ebf3ff"),fall)
	eclipse.light_color = Color("ffd198").lerp(Color("ffdaad"),fall)

## 场景和图鉴在不同的视口里，随各自的模型独立释放。
func clear() -> void:
	for lamp: DirectionalLight3D in [window,eclipse]: # 上级场景已退出时不必重复释放。
		if is_instance_valid(lamp):
			lamp.queue_free()
