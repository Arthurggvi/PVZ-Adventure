## 战斗页：部署区、按钮、敌军及弹道。所有演出停留在可读结果。
extends RefCounted
const S=preload("res://scripts/rift/ui/tutorial/rift_tutorial_symbols.gd")

static func draw_board(d,mode: String) -> void:
	match mode:
		"board": _start(d)
		"deploy": _deploy(d)
		"ash": _ash(d)
		"reset_board": _reset(d)

static func _grid(d,rect: Rect2,zone: bool=true) -> Vector2:
	var cell:=rect.size/Vector2(11,5)
	for row: int in 5:
		for col: int in 11:
			var color: Color=d.GREEN if col<5 and zone else d.BRASS
			var strength: float=.28 if col<5 and zone else .095
			d.draw_rect(Rect2(rect.position+Vector2(col,row)*cell,cell-Vector2(2,2)),Color(color,strength+.035*((row+col)%2)))
	if zone:
		var edge: float=rect.position.x+cell.x*5-1
		d.draw_rect(Rect2(rect.position,Vector2(cell.x*5-1,rect.size.y-1)),Color(S.GOOD,.9),false,3,true)
		d.draw_line(Vector2(edge,rect.position.y),Vector2(edge,rect.end.y),S.GOOD,3,true)
	return cell

static func _start(d) -> void:
	var rect:=Rect2(73,96,834,310)
	var cell: Vector2=_grid(d,rect)
	var target: Vector2=rect.position+cell*Vector2(1.5,2.5)
	var p: float=d.ease(.15,1.0)
	d.icon(0,d.path(Vector2(140,50),target,p,48),Vector2(93,93))
	if p<.99: S.pointer(d,target+Vector2(8,12),.8*(1-p))
	var start: float=d.ease(1.15,1.38)
	S.button(d,Vector2(490,458),"开战",start<.99)
	if start>.01: S.tick(d,Vector2(640,458),23,start)
	if start>.01:
		var enemy: Vector2=rect.position+cell*Vector2(9.7-d.ease(1.38,3.5)*2.4,2.5)
		d.icon(1,enemy,Vector2(78,90),1-.66*d.ease(3.3,3.68))
		for i: int in 3:
			var flight: float=d.ease(1.65+i*.44,2.38+i*.44)
			if flight>0 and flight<1:
				d.icon(2,target.lerp(enemy,flight),Vector2(43,43))
		var settled: float=d.ease(3.45,3.9)
		d.arrow(target+Vector2(48,0),enemy-Vector2(46,0),settled,S.GOOD)
		for i: int in 2:
			d.icon(2,target.lerp(enemy,.33+i*.26),Vector2(37,37),settled)
		S.cross(d,enemy,28,settled)
		d.words("自动战斗",Vector2(780,459),31,S.GOOD)

static func _deploy(d) -> void:
	var rect:=Rect2(73,100,834,305)
	var cell: Vector2=_grid(d,rect)
	d.words("可部署",Vector2(rect.position.x+cell.x*2.5,72),34,S.GOOD)
	d.words("不可部署",Vector2(rect.position.x+cell.x*8,72),34,S.BAD)
	var denied: Vector2=rect.position+cell*Vector2(7.5,2.5)
	var allowed: Vector2=rect.position+cell*Vector2(2.5,2.5)
	d.icon(0,denied,Vector2(90,90),.30)
	S.cross(d,denied+Vector2(30,-29),27)
	var p: float=d.ease(.3,1.4)
	d.icon(0,d.path(Vector2(denied.x,440),allowed,p,76),Vector2(100,100))
	S.tick(d,allowed+Vector2(31,-30),27,d.ease(1.4,1.8))
	for i: int in 5:
		d.words(str(i+1),Vector2(rect.position.x+cell.x*(i+.5),444),30,S.GOOD)

static func _ash(d) -> void:
	var rect:=Rect2(74,114,832,285)
	var cell: Vector2=_grid(d,rect)
	S.button(d,Vector2(180,50),"开战",d.time<.65)
	var land: Vector2=rect.position+cell*Vector2(3.5,2.5)
	var vanish: float=d.ease(2.25,2.75)
	for i: int in 3:
		d.icon(1,rect.position+cell*Vector2(6.4+i*1.45,2.5),Vector2(72,78),1-vanish*.67)
		S.cross(d,rect.position+cell*Vector2(6.4+i*1.45,2.5),22,vanish)
	var p: float=d.ease(.85,1.95)
	var place: Vector2=d.path(Vector2(760,46),land,p,56)
	if d.time<2.25:
		d.icon(0,place,Vector2(100,100))
	else:
		d.icon(0,land,Vector2(95,95),.80)
		S.cross(d,land+Vector2(34,24),20,vanish)
	if d.time>=1.95:
		var flash: float=sin(PI*clampf((d.time-1.95)/.65,0,1))
		d.draw_rect(Rect2(rect.position+Vector2(0,cell.y*2),Vector2(rect.size.x,cell.y)),Color(S.BAD,flash*.53+vanish*.16))
		for i: int in 11: d.impact(rect.position+cell*Vector2(i+.5,2.5),d.time-1.95-i*.025,S.BAD)
	if vanish>.01:
		for j: int in 6:
			var at: Vector2=rect.position+cell*Vector2(5.1+j*.84,2.82)
			d.draw_colored_polygon(PackedVector2Array([at+Vector2(-13,15),at+Vector2(-12,-5),at+Vector2(-1,1),at+Vector2(7,-23),at+Vector2(18,4),at+Vector2(14,15)]),Color("b65d2d",vanish*.68))
	d.words("开战后",Vector2(490,466),34,S.GOOD)
	S.tick(d,Vector2(630,454),25,d.ease(.65,1.0))

static func _reset(d) -> void:
	var left:=Rect2(48,122,376,215)
	var right:=Rect2(556,122,376,215)
	var a: Vector2=_grid(d,left,false)
	var b: Vector2=_grid(d,right,false)
	d.words("本场",Vector2(236,75),34)
	d.words("下一场",Vector2(744,75),34)
	var p: float=d.ease(.4,1.4)
	var q: float=d.ease(2.1,3.2)
	for i: int in 2:
		var source: Vector2=left.position+a*Vector2(1.5+i,1.5+i)
		var stash:=Vector2(439+i*105,402)
		var dest: Vector2=right.position+b*Vector2(2.5-i,3.5-i)
		d.icon(i,d.path(source,stash,p,35) if q<=0 else d.path(stash,dest,q,52),Vector2(63,63))
		d.icon(i,source,Vector2(63,63),.22*p)
	d.arrow(Vector2(440,226),Vector2(540,226),d.ease(1.4,2.0),S.GOOD)
	S.tick(d,Vector2(744,388),24,d.ease(3.2,3.6))
