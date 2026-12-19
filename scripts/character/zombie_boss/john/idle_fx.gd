## 待机事件：锚定管路闪电、独立蒸汽喷流和核心失稳。
extends Node2D
const ROOT := "res://assets/adventure/zombies/john/"
const PURPLE := Color(.75,.19,1.)
const WHITE := Color(1.,.88,1.)
var clock := 0.0 # 待机演出时间。
var pose: Node # 当前实际形变的网格。
var puff: Texture2D # 64x64原程序烟雾；控制器从已准备待机组赋值，绘制时不读取文件。
var rng := RandomNumberGenerator.new() # 独立稳定随机种子。

## 事件衰减同已验收原型。
func pulse(t: float, at: float, decay: float) -> float:
	var a := t-at
	return (1.-exp(-a*28.))*exp(-a/decay) if a>=0. else 0.

## [param x] 与 [param y] 使用原始 500x550 锚点。
func at(x: float,y: float) -> Vector2:
	return pose.anchor(Vector2(x/500.,y/550.))

## 非均匀分叉的局部高压泄漏。
func bolt(a: Vector2,b: Vector2,seed_value: int,q: float,branch: bool=true) -> void:
	rng.seed=seed_value
	var d := b-a
	var normal := d.normalized().orthogonal()
	var pts := PackedVector2Array([a])
	for i in range(1,11):
		var u := (float(i)+rng.randf_range(-.25,.25))/11.
		pts.append(a+d*u+normal*rng.randf_range(-23.,23.)*sin(PI*u))
	pts.append(b)
	draw_polyline(pts,Color(PURPLE,q*.25),12.0,true)
	draw_polyline(pts,Color(PURPLE,q*.8),4.0,true)
	draw_polyline(pts,Color(WHITE,q*.9),1.4,true)
	if branch:
		var p := pts[rng.randi_range(3,8)]
		bolt(p,p+d*.2+normal*rng.randf_range(-45.,45.),seed_value+125,q*.46,false)

## 原型的事件时序仅影响表现，不参与战斗调度。
func _draw() -> void:
	if not is_instance_valid(pose) or pose.vertices.is_empty():return
	var t := clock
	var arc := pulse(t,4.25,.22)+pulse(t,17.65,.22)
	var core := pulse(t,22.05,1.08)
	var pairs := [[Vector2(100,183),Vector2(69,260)],[Vector2(398,184),Vector2(438,278)],[Vector2(216,249),Vector2(100,180)],[Vector2(237,246),Vector2(407,188)],[Vector2(192,143),Vector2(226,254)],[Vector2(113,91),Vector2(339,80)]]
	if arc+core>.04:
		for i in range(2+int(core*5)):
			var p: Array = pairs[(i+int(t/4.2))%pairs.size()]
			bolt(at(p[0].x,p[0].y),at(p[1].x,p[1].y),812+i*23+int(t*(13.+i))*17,minf(1.,arc+core)*.9,true)
	for side in range(2):
		var event_at := 9.0 if side==0 else 12.2
		var age := t-event_at
		if age<0. or age>2.0:continue
		var start := at(118,57) if side==0 else at(384,43)
		for i in range(74):
			rng.seed=817+side*2781+i*47
			var a := age-rng.randf_range(0,.44)
			var life := rng.randf_range(.60,1.6)
			if a<0. or a>life:continue
			var u := a/life
			var sign_x := -1. if side==0 else 1.
			var p := start+Vector2(sign_x*68.*(1.-exp(-a*4.))+rng.randf_range(-50.,50.)*a+sin(i+a*3.)*17.*u,-rng.randf_range(85.,160.)*a-14.*u*u)
			var r := rng.randf_range(12.,32.)*(.38+1.7*u)
			var alpha := pow(sin(PI*u),.75)*.23
			draw_texture_rect(puff,Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2.),false,Color(.8,.72,.83,alpha))
	if core+arc>.04:
		for i in range(32):
			var u := fposmod(t*2.8+i*.618,1.0)
			var p := at(80,250) if i%2==0 else at(438,276)
			var v := Vector2(sin(i*2.399)*110.,-90.-cos(i*2.399)*70.)
			p+=v*u+Vector2(0,160*u*u)
			draw_line(p,p-v*.08,Color(WHITE,(1-u)*minf(1.,core+arc)),2.0,true)

