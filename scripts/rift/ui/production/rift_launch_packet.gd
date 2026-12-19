## 原样片的单一内卡与分层封套；无逐帧节点，无运行时栅格烘焙。
extends Control
class_name RiftLaunchPacket

const W: float=594.0
const H: float=650.0
const L: float=-297.0
const T: float=-325.0
const TEAR: float=-266.0
var config: RiftLaunchConfig
var sealed: bool=true
var hover: float=0
var tear: float=0
var tension: float=0
var release: float=0
var extract: float=0
var enter: float=0
var _front: Texture2D
var _back: Texture2D
var _card: Texture2D
var _top: Texture2D
var _shadow: Texture2D
var _tab: Texture2D
var _fibers: PackedFloat32Array

func setup(profile: RiftLaunchConfig,is_sealed: bool) -> void:
	config=profile
	sealed=is_sealed
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	_card=RiftLaunchConfig.texture("card")
	if sealed:
		_front=RiftLaunchConfig.texture("front")
		_back=RiftLaunchConfig.texture("back")
		_top=RiftLaunchConfig.texture("top")
		_shadow=RiftLaunchConfig.texture("shadow")
		_tab=RiftLaunchConfig.texture("tab")
		_fibers=RiftLaunchRibbon.edge()

func pose(h: float,p: float,t: float,r: float,x: float,e: float) -> void:
	hover=h
	tear=p
	tension=t
	release=r
	extract=x
	enter=e
	queue_redraw()

func origin() -> Vector2:
	return config.packet_center-Vector2(0,hover*config.hover_lift)

func angle() -> float:
	return config.packet_angle+hover*config.hover_rotation

func pack_point(point: Vector2) -> Vector2:
	return origin()+(point*config.packet_scale).rotated(angle())

func _draw() -> void:
	if config==null or _card==null: return
	draw_set_transform(origin(),angle(),Vector2.ONE*config.packet_scale)
	if sealed:
		_draw_sleeve()
	else:
		if enter<=0: _draw_card(Vector2(0,14))
	if enter>0:
		var e: float=1-pow(1-clampf(enter,0,1),3)
		var start: Vector2=pack_point(Vector2(0,T+35-config.card_travel+304) if sealed else Vector2(0,14))
		var center: Vector2=start.lerp(RiftLaunchConfig.DESIGN*.5,e)
		var zoom: float=lerpf(config.packet_scale,config.final_zoom,e)
		draw_set_transform(center,lerpf(angle(),0,e),Vector2.ONE*zoom)
		_draw_card(Vector2.ZERO)
	draw_set_transform(Vector2.ZERO)

func _draw_card(center: Vector2) -> void:
	var rect:=Rect2(center-Vector2(286,304),Vector2(572,608))
	draw_rect(Rect2(rect.position+Vector2(4,8),rect.size),Color(.07,.07,.045,.23))
	draw_texture_rect(_card,rect,false)

func _draw_sleeve() -> void:
	var y: float=extract*config.sleeve_travel
	if _shadow!=null: draw_texture_rect(_shadow,Rect2(-372,-400+y,744,800),false,Color(1,1,1,1))
	if _back!=null: draw_texture_rect(_back,Rect2(-301,-330+y,602,660),false)
	if enter<=0: _draw_card(Vector2(0,T+35+304-config.card_travel*extract))
	var offset:=Vector2(0,y)
	if _front!=null:
		if tear<.002:
			draw_texture_rect(_front,Rect2(Vector2(L,T)+offset,Vector2(W,H)),false)
		else:
			_draw_front(offset)
	if _top!=null and tear<.999:
		var cut: float=W*tear
		draw_texture_rect_region(_top,Rect2(L+cut,T+y,W-cut,59),Rect2(cut,0,W-cut,59))
	for i: int in range(0,58):
		var x: float=L+14+W*tear+i*10
		if x>=W*.5-12: break
		draw_line(Vector2(x,TEAR+y),Vector2(x+3,TEAR+y),Color(.337,.373,.282,.47),.8,true)
	if tear>.002:
		var torn:=PackedVector2Array()
		var stop: float=L+W*tear
		var x: float=L
		while x<stop:
			torn.append(Vector2(x,_serrated(x)+4+extract*12+y))
			x+=4
		torn.append(Vector2(stop,_serrated(stop)+4+extract*12+y))
		if torn.size()>1: draw_polyline(torn,Color(1,.98,.886,.9),1.2,true)
	if tear<.015 and _tab!=null:
		var pull: Vector2=config.tab_pull*tension
		draw_texture_rect(_tab,Rect2(Vector2(L-24,T+y)+pull,Vector2(30,66)),false)
	if tear>.002 and release<.995:
		# Ribbon moves with the paper body; the artwork itself is never stretched.
		draw_set_transform(origin()+Vector2(0,y*config.packet_scale).rotated(angle()),angle(),Vector2.ONE*config.packet_scale)
		RiftLaunchRibbon.draw(self,tear,release,_fibers,config.ribbon_segments)

func _draw_front(offset: Vector2) -> void:
	var stop: float=L+W*tear
	var vertices:=PackedVector2Array()
	var x: float=L
	while x<stop:
		vertices.append(Vector2(x,_serrated(x)+3+extract*12))
		x+=4
	vertices.append(Vector2(stop,_serrated(stop)+3+extract*12))
	if tear<.999:
		vertices.append(Vector2(stop,T))
		vertices.append(Vector2(W*.5,T))
	vertices.append(Vector2(W*.5,H*.5))
	vertices.append(Vector2(L,H*.5))
	var uv:=PackedVector2Array()
	var points:=PackedVector2Array()
	for v: Vector2 in vertices:
		uv.append((v-Vector2(L,T))/Vector2(W,H))
		points.append(v+offset)
	draw_polygon(points,PackedColorArray([Color.WHITE]),uv,_front)

func _serrated(x: float) -> float:
	return RiftLaunchRibbon.serrated(x,_fibers)
