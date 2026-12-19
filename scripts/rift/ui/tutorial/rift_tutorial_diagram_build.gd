## 装配：物理槽、移动轨迹、发射组与同卡属性。
extends RefCounted
const S=preload("res://scripts/rift/ui/tutorial/rift_tutorial_symbols.gd")

static func draw_build(d,mode: String) -> void:
	match mode:
		"fire": _fire(d)
		"quality": _quality(d)
		"equip","swap": _equip(d,mode=="swap")
		"capacity": _equip(d,false)

static func _base(d,index: int,at: Vector2) -> void:
	d.plate(index,at,Vector2(244,320))
	d.icon(2,at+Vector2(0,104),Vector2(73,73))

static func _equip(d,swap: bool) -> void:
	var left:=Vector2(237,232)
	var right:=Vector2(743,232)
	_base(d,0,left)
	_base(d,3 if swap else 0,right)
	var from: Vector2=left+Vector2(0,104) if swap else Vector2(490,96)
	var to: Vector2=right+Vector2(0,104)
	var p: float=d.ease(.45,1.85)
	if not swap:
		d.icon(1,from,Vector2(92,92),.28*p)
	d.arrow(left+Vector2(140,0),right-Vector2(140,0),1)
	d.icon(1,d.path(from,to,p,76),Vector2(68,68)*(1+.22*sin(p*PI)))
	d.words("原基座" if swap else "空槽",left+Vector2(0,202),35)
	d.words("新基座" if swap else "已装填",right+Vector2(0,202),35,S.GOOD)
	S.tick(d,to+Vector2(65,0),24,d.ease(1.85,2.25))
	if swap: S.cross(d,left+Vector2(65,104),24,d.ease(1.85,2.25))

## 同一双发基座的三轮真实取弹，弹种和物理槽号双编码。
static func _fire(d) -> void:
	d.icon(3,Vector2(85,47),Vector2(85,85))
	d.words("双发",Vector2(180,59),30)
	for slot: int in 3:
		var at:=Vector2(330+slot*105,47)
		d.icon(4,at,Vector2(73,73))
		d.icon(slot,at,Vector2(48,48))
		d.words(str(slot+1),at+Vector2(0,47),27)
	for group: int in 3:
		d.words("第%d轮"%(group+1),Vector2(317+group*239,127),30)
	for row: int in 3:
		var y: float=181+row*97
		var mode: String=d.lesson[3][row]
		d.words(RiftFireStrategy.label(mode),Vector2(91,y+11),36)
		for group: int in 3:
			var x: float=317+group*239
			var age: float=d.ease(.30+group*.95,.60+group*.95)
			S.panel(d,Rect2(x-107,y-45,214,88),age>.99 and d.time<1.35+group*.95)
			var chosen: PackedInt32Array=d.fire_samples[row][group]
			for shot: int in chosen.size():
				var at:=Vector2(x-44+shot*88,y-9)
				var alpha: float=d.ease(.40+group*.95+shot*.20,.67+group*.95+shot*.20)
				d.icon(chosen[shot],at+Vector2(-27*(1-alpha),0),Vector2(67,67),alpha)
				d.words(str(chosen[shot]+1),at+Vector2(0,38),27,Color(S.INK,alpha))
	# 图例展示空槽不会发弹，以及单发基座的两种相同策略。
	d.icon(4,Vector2(143,468),Vector2(64,64))
	d.arrow(Vector2(187,468),Vector2(250,468))
	d.icon(0,Vector2(298,468),Vector2(57,57),.24)
	S.cross(d,Vector2(298,468),27)
	d.words("空槽",Vector2(143,511),25)
	d.draw_line(Vector2(385,437),Vector2(385,511),Color(S.PALE,.5),2,true)
	d.icon(5,Vector2(460,456),Vector2(64,64))
	d.words("串行",Vector2(568,477),29)
	d.words("=",Vector2(646,477),34)
	d.words("并发",Vector2(728,477),29)
	d.words("单发",Vector2(460,511),25)

static func _quality(d) -> void:
	var at:=Vector2(490,218)
	d.icon(3,at,Vector2(236,310))
	d.icon(0,at-Vector2(0,14),Vector2(160,160))
	# 三类属性分别指向同一张卡的不同部位。
	for i: int in 3: S.star(d,at+Vector2((i-1)*30,-125),15,i==0)
	var intrinsic: int=int(d.rules.build_catalog.bases.pea.intrinsic_score) if d.rules!=null else 30
	var score: int=RiftRarity.score(intrinsic,3,4)
	var ink: Color=RiftAssemblyTheme.tier(score)
	d.draw_rect(Rect2(at-Vector2(105,148),Vector2(210,296)),ink,false,5,true)
	for i: int in 4: S.diamond(d,at+Vector2((i-1.5)*34,122),13,i==0)
	var positions: Array[Vector2]=[Vector2(165,94),Vector2(815,214),Vector2(165,369)]
	var labels: Array[String]=["星级","稀有度","附魔位"]
	for i: int in 3:
		var p: Vector2=positions[i]
		S.panel(d,Rect2(p-Vector2(118,61),Vector2(236,122)))
		d.words(labels[i],p+Vector2(0,43),31)
		var alpha: float=d.ease(.15+i*.4,.45+i*.4)
		if i==0:
			S.star(d,p-Vector2(0,14),28)
			d.arrow(p+Vector2(120,0),at+Vector2(-42,-123),alpha)
		elif i==1:
			d.words(RiftRarity.LABELS[RiftRarity.tier(score)],p+Vector2(0,-3),35,Color("554269"))
			d.arrow(p-Vector2(120,0),at+Vector2(108,-12),alpha)
		else:
			for n: int in 4: S.diamond(d,p+Vector2((n-1.5)*39,-15),15,n==0)
			d.arrow(p+Vector2(120,0),at+Vector2(-42,122),alpha)
