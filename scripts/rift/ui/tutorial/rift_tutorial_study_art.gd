## 数值对照页：对同一物件作真实前后比较，保留必要数字与操作名。
extends RefCounted
const S=preload("res://scripts/rift/ui/tutorial/rift_tutorial_symbols.gd")

static func draw_page(d,m,age: float) -> void:
	var p: float=smoothstep(.65,1.4,age)
	match m.mode:
		"capacity": _capacity(d,m,p)
		"rank": _rank(d,m,p)
		"forge_star": _star(d,m,p)
		"forge_affix": _affix(d,m,p)
		"forge_reroll": _reroll(d,m,p)
		"forge_quality": _quality(d,m,p)

static func _tex(d,t: Texture2D,at: Vector2,extent: Vector2,alpha: float=1.0) -> void:
	if t==null or alpha<.002: return
	var size: Vector2=t.get_size()
	var dim: Vector2=size*minf(extent.x/size.x,extent.y/size.y)
	d.draw_texture_rect(t,Rect2(at-dim*.5,dim),false,Color(1,1,1,alpha))

static func _card(d,m,at: Vector2,edge: float=1.0,alpha: float=1.0) -> void:
	_tex(d,m.stock,at,Vector2(177,226)*edge,alpha)
	_tex(d,m.plant,at-Vector2(0,15)*edge,Vector2(133,133)*edge,alpha)

static func _book(d,m,at: Vector2,grade: int,alpha: float=1.0,thorn: bool=false) -> void:
	_tex(d,m.book,at,Vector2(139,175),alpha)
	var ink:=Color(Color("ecd09a"),alpha)
	var center: Vector2=at+Vector2(0,-10)
	var mark:=PackedVector2Array([Vector2(-13,-10),Vector2(0,-15),Vector2(13,-10),Vector2(11,4),Vector2(0,15),Vector2(-11,4),Vector2(-13,-10)])
	if thorn:
		mark=PackedVector2Array([Vector2(-18,10),Vector2(-10,-7),Vector2(-2,1),Vector2(8,-15),Vector2(10,-1),Vector2(18,-8)])
	for i: int in mark.size(): mark[i]+=center
	d.draw_polyline(mark,ink,3.4,true)
	d.words(["I","II","III","IV"][clampi(grade,0,3)],at+Vector2(0,34),30,ink)

static func _compare(d,m,y: float,p: float) -> void:
	for index: int in m.rows.size():
		var at: float=y+index*57
		var row: Array=m.rows[index]
		S.panel(d,Rect2(76,at-38,828,52))
		d.words(str(row[0]),Vector2(490,at),30)
		d.words(str(row[1]),Vector2(236,at+1),40)
		d.words(str(row[2]),Vector2(744,at+1),40,Color(S.GOOD,p))

static func _capacity(d,m,p: float) -> void:
	_card(d,m,Vector2(245,145),1.0)
	_tex(d,m.socket,Vector2(245,222),Vector2(50,50))
	_tex(d,m.ammo,Vector2(490,145),Vector2(82,82))
	d.words("+",Vector2(377,160),47)
	d.arrow(Vector2(550,145),Vector2(632,145))
	_card(d,m,Vector2(744,145),1.0,p)
	_tex(d,m.socket,Vector2(744,222),Vector2(50,50),p)
	_tex(d,m.ammo,Vector2(744,222),Vector2(37,37),p)
	for i: int in 3:
		var value: int=[m.cost.x,m.cost.y,m.cost.x+m.cost.y][i]
		var x: float=[245,490,744][i]
		S.diamond(d,Vector2(x-36,300),17)
		d.words(str(value),Vector2(x+12,316),42, S.GOOD if i==2 else S.INK)
	var rect:=Rect2(142,379,696,45)
	var base: float=float(m.cost.x)/maxi(1,m.limits.x)
	var ammo: float=float(m.cost.y)/maxi(1,m.limits.x)
	S.bar(d,rect,base)
	var added: float=minf(1-base,ammo)*p
	if added>0: d.draw_rect(Rect2(rect.position+Vector2(rect.size.x*base,0),Vector2(rect.size.x*added,rect.size.y)),S.GOLD)
	d.words("部署",Vector2(259,487),34)
	d.words("%d / %d"%[m.cost.x+m.cost.y,m.limits.x],Vector2(681,489),46,S.GOOD if m.cost.x+m.cost.y<=m.limits.x else S.BAD)
	if m.cost.x+m.cost.y>m.limits.x: S.cross(d,Vector2(850,470),28)

static func _rank(d,m,p: float) -> void:
	S.bar(d,Rect2(245,56,490,40),p)
	d.words("经验  %d"%m.threshold,Vector2(490,37),32)
	d.arrow(Vector2(490,115),Vector2(490,168))
	for side: int in 2:
		var x: float=235+side*510
		var count: int=m.limits[side]
		var alpha: float=1.0 if side==0 else p
		S.panel(d,Rect2(x-199,187,398,227),side==1 and p>.95)
		var visible: int=mini(count,14)
		for i: int in visible:
			var row: int=floori(i/7.0)
			var in_row: int=mini(7,visible-row*7)
			var at:=Vector2(x+(i%7-(in_row-1)*.5)*46,242+row*50)
			S.diamond(d,at,19,true,S.GOLD if side==1 and i>=m.limits.x else S.GOOD)
		d.words(str(count),Vector2(x,397),51,Color(S.GOOD if side==1 else S.INK,alpha))
	d.arrow(Vector2(444,306),Vector2(537,306),p)
	d.words("容量上限",Vector2(490,488),36)

static func _star(d,m,p: float) -> void:
	_card(d,m,Vector2(236,131),.9)
	_card(d,m,Vector2(744,131),.9,p)
	S.star(d,Vector2(236,215),20,false)
	S.star(d,Vector2(744,215),23,true)
	d.arrow(Vector2(352,132),Vector2(628,132),p)
	d.words("0 ★",Vector2(236,266),35)
	d.words("1 ★",Vector2(744,266),35,S.GOOD)
	_compare(d,m,322,p)
	if m.prices.x>=0:
		S.sun(d,Vector2(122,465),30)
		d.words(str(m.prices.x),Vector2(197,479),35)
		d.words("升星",Vector2(313,479),32)
	if m.prices.y>=0:
		_card(d,m,Vector2(561,465),.36)
		d.words("+",Vector2(620,475),31)
		S.sun(d,Vector2(674,465),26)
		d.words(str(m.prices.y),Vector2(743,479),34)
		d.words("融合",Vector2(855,479),32)

static func _affix(d,m,p: float) -> void:
	_card(d,m,Vector2(220,140),1.0)
	_card(d,m,Vector2(760,140),1.0,p)
	S.diamond(d,Vector2(220,224),17,false)
	S.diamond(d,Vector2(760,224),17,true)
	_tex(d,m.book,Vector2(490,114),Vector2(84,108),1.0-p*.75)
	d.arrow(Vector2(350,152),Vector2(627,152),p)
	d.words("安装",Vector2(490,192),34,S.GOOD)
	d.arrow(Vector2(627,238),Vector2(350,238),p,S.PALE)
	_tex(d,m.book,Vector2(334,263),Vector2(67,84),p)
	d.words("提取",Vector2(490,285),34)
	d.words(str(m.names[0]),Vector2(760,285),31,S.GOOD)
	_compare(d,m,404,p)

static func _reroll(d,m,p: float) -> void:
	_book(d,m,Vector2(236,151),0)
	_book(d,m,Vector2(744,151),0,p,true)
	S.sun(d,Vector2(490,58),33)
	d.arrow(Vector2(360,153),Vector2(620,153),p)
	d.words("洗炼",Vector2(490,204),32)
	for i: int in 2:
		var x: float=236+i*508
		d.words(str(m.names[i]),Vector2(x,266),35)
		S.panel(d,Rect2(x-97,286,194,55),i==1 and p>.95)
		d.words("保留" if i==0 else "替换",Vector2(x,325),32)
		if i==1: S.pointer(d,Vector2(x+62,317),.8)
	_compare(d,m,397,p)
	d.words("1 / 2",Vector2(490,510),32,S.GOOD)

static func _quality(d,m,p: float) -> void:
	_book(d,m,Vector2(236,145),0)
	_book(d,m,Vector2(744,145),m.grade,p)
	d.words(str(m.names[0]),Vector2(236,265),35)
	d.words(str(m.names[1]),Vector2(744,265),35)
	d.arrow(Vector2(355,145),Vector2(625,145),p)
	d.words("品质 ↑",Vector2(490,207),34,S.GOOD)
	_compare(d,m,359,p)
	_tex(d,m.book,Vector2(235,460),Vector2(63,83))
	_card(d,m,Vector2(744,458),.37)
	S.diamond(d,Vector2(744,487),11,true)
	S.tick(d,Vector2(300,464),23)
	S.tick(d,Vector2(812,464),23)
