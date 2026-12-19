## 从嘉宾家里往外看的铜猫眼。视孔里的来客是刚才闯入的真实演员，另一扇门后才是丑小狸。
## 镜头只借一个世界坐标，不挪角色，不在物理回调中重挂碰撞体。
extends Node2D

## 现成近景摄影棚，和封盖镜头的眼珠与唇片配准相同。
const Shutter := preload("res://scripts/adventure/carnival/shutter.gd")
## 铜镀层与包厢上的星光。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 双扇门的右半扇。左半扇透出真实相机。
var wing := Shutter.new()
## 失守判定那一刻的胸口位置，世界坐标。
var _heart := Vector2.ZERO
## 以身高定焦，让小鬼、普通演员和巨人各自填满铜圈。
var _width := 508.0
## 铜圈在电影宽银幕上的位置，按实际光轴投影。
var _center := Vector2.ZERO
## 猫眼里像的来源。取景时先对准真实演员，再把圆孔偏移到门板上。
var _source := Vector2.ZERO
## 圈内净空半径，单位为电影像素。
var _radius := 288.0
## 铜片的偏转，随敲门再震一次。
var _turn := 0.0
## 从金属边上扫过的高光。
var _glint := 0.0
## 猫眼推近时，移开演员面前的帷幕、同行群众和隔壁的车。只在这数秒保留原色。
var _wings: Dictionary[CanvasItem,Color] = {}
## 侧幕的场灯每格刷新 modulate，单独保留它自己的画笔透明度。
var _box: CanvasItem
## 退场时归还侧幕原先的透明度。
var _opacity := 1.0

## 喊话人从右边的门框后露出脸，画板不参与暂停和跳过的命中。
func _ready() -> void:
	wing.size = Vector2(1060,930)
	wing.pivot_offset = Vector2(0,465)
	wing.rotation = 0.127
	add_child(wing)
	hide()

## 只在门口登记一次 [param actor]。进镜时从 [param balcony] 的幕边穿过，不挪动任何人的脚点。
func identify(actor: Zombie000Base, balcony: CanvasItem) -> void:
	_box = balcony
	_opacity = _box.self_modulate.a
	var body := 213.0 if actor is Zombie024Gargantuar else (84.0 if actor is Zombie025Imp else 135.0) # 以鞋底作基准。
	var cheek := 0.055 if actor is Zombie024Gargantuar else 0.108 # 登台演员普遍向左探肩。巨人背物，肩宽较大。
	_heart = actor.global_position-Vector2(cheek,0.576)*body
	_width = body*3.43

## [param prop] 在家门镜头里会挡住来客的脸。只记第一次出现在取景框时的颜色，不动节点树。
func aside(prop: CanvasItem) -> void:
	if is_instance_valid(prop) and not _wings.has(prop):
		_wings[prop] = prop.modulate

## 牙琴闭合或中途跳过时一次还原。恢复到谢幕全景时，两侧包厢还要替抢戏的人鼓掌。
func restore() -> void:
	if is_instance_valid(_box):
		_box.self_modulate.a = _opacity
	_box = null
	for prop: CanvasItem in _wings: # 离场的演员可能在最后一帧失效。
		if is_instance_valid(prop):
			prop.modulate = _wings[prop]
	_wings.clear()

## 进入下一条前关闭两扇门。摄影机和舞台仍由导播统一复位。
func clear() -> void:
	hide()
	wing.clear()

## [param approach] 从一比一的战场收紧到来客，[param knock] 为门板余震，[param push] 为最后一口的前冲。
## [param center] 是留给来客的正中机位比例。敲门时独占正中，探头时斜门把他顶到左边。
## 返回真实战斗相机的光心和横向视野。相机始终收在场内，偏心镜负责二次构图。
func focus(approach: float, knock: float, push := 0.0, center := 0.0) -> Vector3:
	var field := lerpf(1600.0,_width*(1.0-0.177*push-0.085*knock),approach) # 极短焦距下演员贴近门缝。
	var half := Vector2(0.5,0.28125)*field # 实景取景窗的两个半径。
	var mark := _heart+Vector2(0.204*field,-1.5*knock) # 右边留给插进来的脸。
	var aim := Vector2(800,450).lerp(mark,approach).clamp(half,Vector2(1600,900)-half) # 尊重战场实际外沿。
	_source = Vector2(800,450)+(_heart-aim)*(1600.0/field)
	var set_in := smoothstep(0.43,0.989,approach) # 等铜圈开始遮住侧台再推向镜头中线。
	var offset := Vector2(16,-9)*knock # 门环每次向内回击，投影只动一半的行程。
	_center = _source.lerp(Vector2(449.0+351.0*center,450.0)+offset,set_in)
	_radius = lerpf(1560.0,287.0+14.0*center,1.0-pow(1.0-approach,2.91))+9.0*knock+63.0*push
	_turn = 0.56*(1.0-approach)+0.026*knock-0.14*push
	_glint = absf(knock)
	var transparency := 1.0-smoothstep(0.073,0.62,approach) # 刚出发时还能看到整座剧场，绕进门缝以后只透出来客。
	if is_instance_valid(_box):
		_box.self_modulate.a = _opacity*transparency
	for prop: CanvasItem in _wings: # 这段收光不影响场内地板和正在对焦的演员。
		if is_instance_valid(prop):
			prop.modulate.a = _wings[prop].a*transparency
	show()
	queue_redraw()
	return Vector3(aim.x,aim.y,field)

## 返回归一化孔心，供现场鱼眼对准刚才锁定的演员。
func center_uv() -> Vector2:
	return _center/Vector2(1600,900)

## 归一化成片孔心至战场原像的位移，以及玻璃上的渐变强度。不会把远处的实景挪出战斗取景范围。
func lens() -> Vector3:
	var offset := (_source-_center)/Vector2(1600,900) # 只通过偏心镜改变视线，不改角色坐标。
	return Vector3(offset.x,offset.y,1.0-smoothstep(315.0,805.0,_radius))

## [param cel] 为右侧近景，[param pose] 是倍率、倾斜与鱼眼强度，[param eye] 指向门外或观众。
## [param vowel] 和 [param frame] 分别来自唇线和摄影表。[param open] 从右边拉开一扇斜门。
func admit(cel: StringName, pose: Vector3, eye: Vector2, vowel: int, frame: int, open: float) -> void:
	wing.position = Vector2(868.0+810.0*(1.0-open),-35.0)
	wing.look = eye
	var center := Vector2(0.61,0.53) if cel==&"breakroom" else Vector2(0.59,0.542) # 眼睛和唇心位于台口以内。
	wing.expose(cel,center,pose,vowel,frame)

## 黄铜孔盖在反光时留下三束细线，掠过摄影机时仍透出画面中央。
## [param from] 至 [param to] 按弧度取值，[param add] 为距内环的宽度，[param weight] 为线宽，[param color] 为漆色。
func _rim(from: float, to: float, add: float, weight: float, color: Color) -> void:
	draw_arc(_center,_radius+add,from+_turn,to+_turn,maxi(9,ceili((to-from)*23)),color,weight,true)

## 里层的深色遮口和金圈在同一视轴，内侧不盖住演员。最后才让右扇门越过外沿。
func _draw() -> void:
	if _radius>1478.0:
		return
	_rim(0,TAU,1030.0,2064.0,Color("190818"))
	_rim(0,TAU,161.0,217.0,Color("230b1e"))
	_rim(0,TAU,82.0,46.0,Color("300f22"))
	_rim(0,TAU,29.0,98.0,Color("110713"))
	_rim(0,TAU,18.0,31.0,Color("884036"))
	_rim(0,TAU,19.0,23.0,Color("361328"))
	_rim(0,TAU,3.0,8.0,Color("e58e58"))
	_rim(0,TAU,42.0,2.5,Color("b66d45"))
	for side: int in [0,1]: # 上下两处相反的掠射亮面。
		var t := PI*side+0.193 # 两束灯之间留大段暗部。
		_rim(t,t+1.36,6,3.4,Color("ffdf99"))
		_rim(t+0.23,t+0.75,28,7.0,Color("e1a157"))
		_rim(t+0.35,t+0.56,29,3.0,Color("fff4cf"))
		_rim(t-1.06,t-0.29,31,4.2,Color("cc5161"))
		var pin := _center+Vector2.from_angle(PI*side+_turn-0.162)*(_radius+19.0) # 门栓的槽口。
		draw_circle(pin,9.6,Color("ca754d"),true,-1.0,true)
		draw_line(pin+Vector2(-4,5),pin+Vector2(4,-5),Color("501021"),3.8,true)
		Art.gleam(self,_center+Vector2.from_angle(t+_turn+0.43)*(_radius+23.0),14.0+24.0*_glint)
	if wing.visible:
		var start := wing.position+Vector2(0,465) # 斜门外侧的黑缝和压金木边。
		var v := Vector2.DOWN.rotated(wing.rotation)*535 # 延伸至遮幅外。
		draw_line(start-v,start+v,Color("100718"),34.0,true)
		draw_line(start-v,start+v,Color("c3553d"),15.0,true)
		draw_line(start-v,start+v,Color("ffe3a2"),6.0,true)
