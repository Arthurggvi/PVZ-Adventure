## 路线、事件、试炼及结算：选择分叉与持续状态。
extends RefCounted
const S=preload("res://scripts/rift/ui/tutorial/rift_tutorial_symbols.gd")

static func draw_page(d,mode: String) -> void:
	match mode:
		"route": _route(d)
		"elite": _elite(d)
		"event_choice": _event_choice(d)
		"event_rule": _event_rule(d)
		"floor","boss": _floors(d,mode=="boss")
		"trial": _trial(d)
		"theme": _theme(d)
		"lives","boss_defeat": _loss(d,mode=="boss_defeat")
		"save": _save(d)

static func _route(d) -> void:
	var p: float=d.ease(1.0,1.6)
	for i: int in 3:
		var at:=Vector2(180+i*310,222)
		S.panel(d,Rect2(at-Vector2(123,151),Vector2(246,302)),i==1 and p>.5)
		d.icon(i,at-Vector2(0,23),Vector2(190,235),1 if i==1 else 1-p*.62)
		d.words(str(d.lesson[3][i]),at+Vector2(0,127),35)
		if i==1:
			S.pointer(d,at+Vector2(44,38),.85)
			S.tick(d,at+Vector2(90,-110),25,p)
	d.words("1 / 3",Vector2(490,460),45,S.GOOD)

static func _elite(d) -> void:
	for i: int in 2:
		var x: float=253+i*474
		S.panel(d,Rect2(x-208,46,416,412),i==1)
		d.icon(i,Vector2(x,133),Vector2(111,139))
		d.words("普通" if i==0 else "精英",Vector2(x,236),36)
		d.icon(2,Vector2(x-112,290),Vector2(65,76))
		d.words("敌军",Vector2(x-112,354),29)
		d.words("↑" if i==1 else "—",Vector2(x+32,312),44,S.BAD if i==1 else S.INK)
		d.icon(3,Vector2(x-108,397),Vector2(58,72))
		d.words("奖励",Vector2(x-22,409),29)
		d.words("↑" if i==1 else "—",Vector2(x+114,411),44,S.GOOD if i==1 else S.INK)

static func _event_choice(d) -> void:
	d.icon(0,Vector2(129,201),Vector2(166,223))
	d.arrow(Vector2(221,201),Vector2(287,201))
	for i: int in 2:
		var at:=Vector2(395,120+i*180)
		S.panel(d,Rect2(at-Vector2(92,72),Vector2(184,144)),i==0 and d.time>.8)
		d.icon(i+1,at,Vector2(83,110))
	S.pointer(d,Vector2(425,145),.8)
	d.arrow(Vector2(494,120),Vector2(557,120),d.ease(.7,1.2))
	for i: int in 2:
		d.plate(i+3,Vector2(668+i*172,135),Vector2(132,168))
	S.tick(d,Vector2(715,180),22,d.ease(1.35,1.8))
	d.arrow(Vector2(668,235),Vector2(668,315),d.ease(1.8,2.2))
	d.icon(2,Vector2(668,374),Vector2(110,132),d.ease(2.2,2.8))
	d.words("选项",Vector2(395,487),34)
	d.words("选卡",Vector2(757,260),30)
	d.words("结果",Vector2(805,389),34,S.GOOD)

## 齿轮奇遇：真实效果是额外取弹而不是复制弹药卡。
static func _event_rule(d) -> void:
	d.icon(0,Vector2(490,56),Vector2(85,99))
	d.words("齿轮",Vector2(600,70),30)
	for row: int in 2:
		var y: float=182+row*208
		S.panel(d,Rect2(43,y-77,894,154))
		d.plate(1,Vector2(133,y),Vector2(110,134))
		for i: int in 2:
			var at:=Vector2(260+i*86,y)
			d.icon(2,at,Vector2(69,69))
			d.icon(3+i,at,Vector2(48,48))
		d.arrow(Vector2(394,y),Vector2(473,y))
		var extra: int=3
		if d.rules!=null and d.rules.events!=null:
			var event: Dictionary=d.rules.events.events.get("gear",{})
			var choices: Array=event.get("choices",[])
			if not choices.is_empty():
				var branches: Array=choices[0].get("branches",[])
				if not branches.is_empty():
					var ops: Array=branches[0].get("ops",[])
					for op: Dictionary in ops:
						if op.get("op")=="gear": extra=int(op.get("count",3))
		# 每次攻击仍只发一个逻辑弹；右侧是连续取弹的顺序。
		for shot: int in (2 if row==0 else extra+2):
			var x: float=516+shot*(360.0/maxi(1,extra+1))
			var id: int=3 if shot==0 or (row==1 and shot<=extra) else 4
			d.icon(id,Vector2(x,y),Vector2(52,52),1 if row==0 else d.ease(.7+shot*.19,1.1+shot*.19))
		d.words("原槽序" if row==0 else "额外取弹 ×%d"%extra,Vector2(490,y+64),29,S.GOOD if row==1 else S.INK)

static func _floors(d,boss: bool) -> void:
	var count: int=RiftRunRules.ROOMS_PER_FLOOR
	var layers: int=RiftCycleRules.FLOORS_PER_CYCLE if boss else 1
	for row: int in layers:
		var y: float=110+row*115 if boss else 212
		d.words("第%d层"%(row+1),Vector2(110,y+12),30)
		for n: int in count:
			var rect:=Rect2(198+n*47,y-22,38,44)
			var t: float=d.ease(.15+row*.68+n*.055,.35+row*.68+n*.055)
			S.panel(d,rect,t>.98)
			S.tick(d,rect.get_center(),11,t)
		var last: bool=boss and row==layers-1
		if boss:
			d.icon(1 if last else 2,Vector2(740,y),Vector2(77,89),d.ease(.78+row*.68,1.22+row*.68))
		if last:
			d.arrow(Vector2(787,y),Vector2(820,y))
			d.icon(2,Vector2(852,y-16),Vector2(49,62))
			d.icon(2,Vector2(899,y+12),Vector2(49,62))
		elif boss: d.words("试炼 ×1",Vector2(867,y+12),28)
	if not boss:
		d.words(str(count)+" / "+str(count),Vector2(490,145),43,S.GOOD)
		d.arrow(Vector2(490,280),Vector2(490,355))
		d.icon(2,Vector2(490,416),Vector2(91,112))
		d.words("选 1 项试炼",Vector2(692,429),33)
	else: d.words("首领胜利 → 选 2 项试炼",Vector2(490,470),33,S.GOOD)

static func _trial(d) -> void:
	for row: int in 2:
		var y: float=145+row*235
		S.panel(d,Rect2(73,y-90,834,180))
		for i: int in row+1:
			d.icon(0,Vector2(140+i*73,y-11),Vector2(75,108))
		d.arrow(Vector2(306,y),Vector2(419,y))
		d.icon(1,Vector2(500,y-4),Vector2(114,131)*(1+.15*row))
		S.bar(d,Rect2(608,y-24,222,35),.5 if row==0 else .9,S.BAD)
		d.words("敌军强度",Vector2(719,y+51),30,S.BAD)
	d.words("试炼叠加",Vector2(170,502),32,S.GOOD)

static func _theme(d) -> void:
	d.icon(0,Vector2(177,220),Vector2(218,178))
	d.words("当前主题",Vector2(177,343),30)
	d.arrow(Vector2(293,220),Vector2(374,220))
	d.icon(1,Vector2(453,220),Vector2(126,170))
	S.crown(d,Vector2(453,155),26)
	S.tick(d,Vector2(502,287),24,d.ease(.55,1.1))
	d.words("首领",Vector2(453,343),30)
	d.arrow(Vector2(524,220),Vector2(610,220),d.ease(.8,1.3))
	var p: float=d.ease(1.2,2.0)
	for i: int in 2:
		var at:=Vector2(760,111+i*204)
		S.panel(d,Rect2(at-Vector2(137,87),Vector2(274,174)),i==1 and p>.99)
		d.icon(i+2,at,Vector2(254,144),p*(1 if i==1 else .56))
		if i==1: S.tick(d,at+Vector2(102,56),23,p)
	d.words("换主题",Vector2(760,430),32,S.GOOD)
	d.icon(0,Vector2(170,454),Vector2(111,75))
	d.arrow(Vector2(232,454),Vector2(291,454))
	d.icon(0,Vector2(358,454),Vector2(111,75))
	d.words("↑",Vector2(435,465),41,S.BAD)
	d.words("复访",Vector2(511,465),30,S.BAD)

static func _loss(d,boss: bool) -> void:
	d.icon(0,Vector2(173,215),Vector2(174,241))
	if boss: S.crown(d,Vector2(173,116),37)
	S.cross(d,Vector2(173,215),43,d.ease(.3,.7))
	d.arrow(Vector2(275,215),Vector2(382,215))
	var lost: float=d.ease(.75,1.5)
	for i: int in RiftRunRules.INITIAL_LIVES:
		var at:=Vector2(470+i*155,175)
		S.heart(d,at,51,boss or i<RiftRunRules.INITIAL_LIVES-1 or lost<.5)
		if i==RiftRunRules.INITIAL_LIVES-1 and not boss: S.cross(d,at,31,lost)
	d.words("直接结算" if boss else "生命 −1",Vector2(625,290),38,S.BAD)
	d.arrow(Vector2(625,311),Vector2(625,375),d.ease(1.5,2.0))
	S.button(d,Vector2(625,432),"结束" if boss else "下一房",not boss)
	if not boss:
		S.heart(d,Vector2(438,501),20,false)
		d.words("0",Vector2(475,510),29,S.BAD)
		d.arrow(Vector2(500,499),Vector2(555,499))
		d.words("结束",Vector2(617,510),29,S.BAD)

static func _save(d) -> void:
	for i: int in 3:
		var x: float=186+i*304
		d.icon(1 if i==1 else 2,Vector2(x,205),Vector2(210,236))
		d.words(["保存","城镇","继续"][i],Vector2(x,414),35)
		if i<2: d.arrow(Vector2(x+108,205),Vector2(x+196,205),d.ease(.45+i*.7,1.0+i*.7))
	for x: int in [186,794]:
		d.icon(0,Vector2(x+55,305),Vector2(76,101))
		S.tick(d,Vector2(x+95,333),22,d.ease(1.9,2.4))
