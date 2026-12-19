## 手册纸上动作的统一绘制协议。每页有限时间轴，只读真实规则。
extends Control
class_name RiftTutorialDiagram

signal completed
const AREA := Vector2(980,520)
## 图解只加载当前页用到的正式素材。
const Art := preload("res://scripts/rift/ui/tutorial/rift_tutorial_art.gd")
## 需要保留加工前后读数的对照页。
const Study := preload("res://scripts/rift/ui/tutorial/rift_tutorial_study.gd")
## 当前课页的对照，为 null 时仍走原分镜。
var _study: Study
const DURATION: float=4.65
const INK := Color("423c2d")
const BRASS := Color("96734c")
const GREEN := Color("66864c")
const RED := Color("a35a46")
const GOLD := Color("b78c3e")
const BOARD := preload("res://scripts/rift/ui/tutorial/rift_tutorial_diagram_board.gd")
const BUILD := preload("res://scripts/rift/ui/tutorial/rift_tutorial_diagram_build.gd")
const FLOW := preload("res://scripts/rift/ui/tutorial/rift_tutorial_diagram_flow.gd")
## 当前课页与静态印画，仅持有当前页。
var rules: RiftRunRules
var lesson: Array
var art: Array[Texture2D]=[]
## 当前发射课的独立取弹样本，只生成一次，重播沿用同一示例。
var fire_samples: Array=[]
## 成长页采用正式抽取器的一组合法二级候选。
var growth_sample: Array[String]=[]
var time: float=0.0
var font: Font
var _card_stock: Texture2D
var _shadow: Texture2D

## [param source] 真实只读规则，[param page] 课页数据，[param autoplay] 已落桌才开演。
func setup(source: RiftRunRules,page: Array,autoplay: bool=true) -> void:
	rules=source
	lesson=page
	_study = null
	var mode: String = page[1] # 以课型识别对照，标题可独立修改。
	if mode in Study.MODES:
		var sample := Study.new() # 先解析真实数值，可缺省回到通用图解。
		if sample.setup(mode, source):
			_study = sample
	art.clear()
	fire_samples.clear()
	growth_sample.clear()
	if mode=="growth" and source!=null:
		growth_sample=RiftOfferGenerator.levels(source,7,2)
	if mode=="fire":
		for strategy: String in page[3]:
			fire_samples.append(RiftAmmoSelector.preview_groups(strategy,3,2,3))
	if _study == null:
		for key: String in lesson[2]: # 对照自己选择素材，普通分镜继续只持有本页纹理。
			art.append(Art.texture(key))
	font=RiftRouteConfig.font()
	_card_stock=load(Art.CARD_FACE) as Texture2D if _study == null else null
	_shadow=RiftRouteConfig.texture("shadow") if _study == null else null
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	time=0
	set_process(autoplay)
	queue_redraw()

func replay() -> void:
	time=0
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	var duration: float = Study.DURATION if _study != null else DURATION # 对照先停笔，其余分镜继续原时序。
	time=minf(duration,time+delta)
	queue_redraw()
	if time>=duration:
		set_process(false)
		completed.emit()

## [param begin] 秒，[param end] 秒。平滑起落、无瞬间速度跳变。
func ease(begin: float,end: float) -> float:
	return smoothstep(begin,end,time)

## 物件降落的短回弹，只用于同一次接触。
func rebound(at: float) -> float:
	var t: float=maxf(0,time-at)
	return sin(t*21.0)*exp(-t*10.0) if t>0 else 0.0

## [param text] 文案，[param at] 中心及基线，[param px] 字号，[param ink] 墨色。
func words(text: String,at: Vector2,px: int=30,ink: Color=INK) -> void:
	var width: float=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x # 用实际字宽对齐纸上中心。
	draw_string(font,at-Vector2(width*.5,0),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)

## [param index] 正式图稿，[param center] 纸上中心，[param extent] 可见尺寸，[param alpha] 墨迹浓度，[param angle] 物件倾角。
func icon(index: int,center: Vector2,extent: Vector2,alpha: float=1.0,angle: float=0.0) -> void:
	if index<0 or index>=art.size() or art[index]==null or alpha<.002: return
	var source: Texture2D=art[index]
	var dims: Vector2=source.get_size()*minf(extent.x/source.get_width(),extent.y/source.get_height())
	draw_set_transform(center,angle)
	draw_texture_rect(source,Rect2(-dims*.5,dims),false,Color(1,1,1,alpha))
	draw_set_transform(Vector2.ZERO)

## [param at] 纸上的接触点，[param extent] 接触范围，[param alpha] 影子浓度。
func shadow(at: Vector2,extent: Vector2,alpha: float=.25) -> void:
	if extent.x>extent.y*1.5:
		for band: int in 8:
			var f: float=1.0-float(band)*.085
			draw_set_transform(at,0,Vector2(extent.x*.5*f,extent.y*.5*f))
			draw_circle(Vector2.ZERO,1.0,Color(.24,.19,.12,alpha*.11),true,-1,true)
		draw_set_transform(Vector2.ZERO)
	elif _shadow!=null:
		draw_texture_rect(_shadow,Rect2(at-extent*.5,extent),false,Color(.28,.22,.13,alpha))

## [param index] 实物身份，[param center] 中心，[param extent] 卡片面积，[param angle] 角度，[param alpha] 可见度。
func plate(index: int,center: Vector2,extent: Vector2,angle: float=0.0,alpha: float=1.0) -> void:
	if alpha<=.002: return
	shadow(center+Vector2(4,10),extent+Vector2(30,30),alpha*.52)
	var key: String=str(lesson[2][index]) if index>=0 and index<lesson[2].size() else ""
	var specimen: bool=key.begins_with("base_") or key.begins_with("ammo_")
	if not specimen:
		icon(index,center,extent,alpha,angle)
		return
	draw_set_transform(center,angle)
	var rect:=Rect2(-extent*.5,extent)
	if _card_stock!=null: draw_texture_rect(_card_stock,rect,false,Color(1,1,1,alpha))
	draw_set_transform(Vector2.ZERO)
	icon(index,center+Vector2(0,-extent.y*.06).rotated(angle),extent*.62,alpha,angle)

## [param a] 起点，[param b] 终点，[param amount] 墨迹显影比例。
func arrow(a: Vector2,b: Vector2,amount: float=1.0,ink: Color=BRASS) -> void:
	if amount<=0: return
	var tip: Vector2=a.lerp(b,amount)
	var direction: Vector2=(b-a).normalized()
	draw_line(a,tip,Color(ink,.86),3.2,true)
	var end: float=smoothstep(.52,1.0,amount)
	draw_polyline(PackedVector2Array([tip-direction*16*end+direction.orthogonal()*9*end,tip,tip-direction*16*end-direction.orthogonal()*9*end]),ink,3.2,true)

## [param a] 起点，[param b] 终点，[param t] 归一化移动位置，[param arch] 弧高。
func path(a: Vector2,b: Vector2,t: float,arch: float=65.0) -> Vector2:
	return a.lerp(b,t)+Vector2(0,-sin(t*PI)*arch)

## [param at] 落点，[param age] 接触后的秒，[param ink] 压印色；有限尘屑只在击点发散。
func impact(at: Vector2,age: float,ink: Color=GOLD) -> void:
	if age<0 or age>.6: return
	var t: float=age/.6
	for i: int in 9:
		var direction: Vector2=Vector2.from_angle(float(i)*TAU/9.0+.2)
		var pos: Vector2=at+direction*(8+60*t)*(1-.25*t)
		draw_line(pos,pos+direction*maxf(0,10*(1-t)),Color(ink,(1-t)*.78),2.5,true)

## [param at] 中心，[param value] 标记文字，[param amount] 压章落下进度。
func stamp(at: Vector2,value: String,amount: float,ink: Color=GREEN) -> void:
	if amount<=.001: return
	var stamp_scale: float=lerpf(1.36,1.0,amount) # 章印落下时收至原尺寸。
	var a: float=minf(1,amount*2)
	draw_set_transform(at,-.055,Vector2.ONE*stamp_scale)
	var width: float=maxf(182,font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,27).x+30)
	draw_rect(Rect2(-width*.5,-25,width,50),Color(ink,.10*a))
	draw_rect(Rect2(-width*.5,-25,width,50),Color(ink,.78*a),false,2.5)
	words(value,Vector2(0,11),27,Color(ink,a))
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	if lesson.is_empty() or font==null: return
	if _study != null:
		_study.draw_on(self, font, time)
		return
	var mode: String=lesson[1]
	match mode:
		"board","deploy","ash","reset_board": BOARD.draw_board(self,mode)
		"equip","swap","capacity","fire","quality": BUILD.draw_build(self,mode)
		_: FLOW.draw_flow(self,mode)
