## 经济页：物件交易、经验进度与真实收益对照。
extends RefCounted
const S=preload("res://scripts/rift/ui/tutorial/rift_tutorial_symbols.gd")

static func draw_page(d,mode: String) -> void:
	match mode:
		"income": _income(d)
		"growth": _growth(d)
		"rank": _rank(d)
		"buy": _buy(d)
		"trade": _trade(d)
		"score": _score(d)
		_: _forge(d)

static func _income(d) -> void:
	d.icon(2,Vector2(165,200),Vector2(180,190))
	d.icon(1,Vector2(330,200),Vector2(135,155),1-d.ease(.6,1.25))
	S.cross(d,Vector2(330,200),34,d.ease(.6,1.25))
	S.tick(d,Vector2(240,335),42,d.ease(1.1,1.4))
	d.arrow(Vector2(430,230),Vector2(545,230),d.ease(1.35,1.8))
	var result: float=d.ease(1.7,2.55)
	for i: int in 3:
		S.sun(d,Vector2(673+i*66,162-85*(1-result)),29,result)
	d.words("阳光",Vector2(735,238),38,S.GOOD)
	S.bar(d,Rect2(599,313,273,38),result*.78)
	d.words("经验",Vector2(735,407),38,S.GOOD)
	d.words("胜利",Vector2(240,407),36,S.GOOD)

static func _rank(d) -> void:
	var p: float=d.ease(.3,1.7)
	S.bar(d,Rect2(140,100,700,53),p)
	d.words("经验",Vector2(490,80),36)
	d.arrow(Vector2(490,183),Vector2(490,265),d.ease(1.5,1.9))
	S.diamond(d,Vector2(490,343),55)
	d.words("容量 ↑",Vector2(490,457),44,S.GOOD)

static func _growth(d) -> void:
	var ids: Array[String]=["capacity","income","cards","books"]
	var reveal: float=d.ease(1.65,2.1)
	for i: int in 4:
		var x: float=140+i*233
		var offered: bool=ids[i] in d.growth_sample
		var chosen: bool=not d.growth_sample.is_empty() and ids[i]==d.growth_sample[0]
		S.panel(d,Rect2(x-102,102,204,278),chosen and reveal>.99)
		var p: float=d.ease(.15+i*.15,.62+i*.15)
		if chosen:
			S.tick(d,Vector2(x+76,123),19,reveal)
		if not offered and reveal>.01:
			S.cross(d,Vector2(x+76,123),19,reveal)
		d.words(str(d.lesson[3][i]),Vector2(x,151),36)
		if i==0:
			for j: int in 2: S.diamond(d,Vector2(x+(j*2-1)*28,225),25,true)
		elif i==1:
			S.sun(d,Vector2(x,225),47,p)
		else:
			for j: int in 3:
				d.icon(i,Vector2(x+(j-1)*27,218+(j%2)*15),Vector2(74,104),p,.13*(j-1))
		var effects: Array=d.rules.level_rewards.get(ids[i],{}).get("effects",[]) if d.rules!=null else []
		var effect: Dictionary=effects[0] if not effects.is_empty() else {}
		var count: int=int(effect.get("amount",effect.get("count",0)))
		d.words(("+" if i<2 else "×")+str(count),Vector2(x,337),44,S.GOOD)
	d.words("3 选 1",Vector2(490,462),36,S.GOOD)

static func _buy(d) -> void:
	d.icon(0,Vector2(490,240),Vector2(180,255))
	d.words("商店",Vector2(490,437),35)
	d.words("阳光",Vector2(185,437),35)
	d.words("卡牌 / 书",Vector2(795,437),35)
	var p: float=d.ease(.35,1.5)
	var pay: Vector2=Vector2(185,160).lerp(Vector2(490,160),p)
	S.sun(d,Vector2(185,160),47,.35*p)
	S.sun(d,pay,47,1-.8*d.ease(1.45,1.65))
	d.arrow(Vector2(248,160),Vector2(393,160),1)
	var q: float=d.ease(1.6,2.8)
	for i: int in 2:
		d.icon(i+1,d.path(Vector2(490,300),Vector2(745+i*100,300),q,34),Vector2(105,149),1,.09*(i*2-1))
	d.arrow(Vector2(590,300),Vector2(695,300),q)
	S.tick(d,Vector2(795,374),24,d.ease(2.8,3.2))

static func _trade(d) -> void:
	for row: int in 3:
		var y: float=85+row*166
		d.words(["出售","刷新","订购"][row],Vector2(112,y+12),34)
		S.panel(d,Rect2(208,y-68,712,138))
		var p: float=d.ease(.35+row*.65,1.1+row*.65)
		if row==0:
			d.icon(0,Vector2(328,y),Vector2(91,112),1-p*.75)
			d.arrow(Vector2(398,y),Vector2(625,y))
			S.sun(d,Vector2(728,y),43,p)
		elif row==1:
			d.plate(3,Vector2(328,y),Vector2(87,112),0,1-p*.48)
			d.words("↻",Vector2(545,y+5),58,S.GOOD)
			S.sun(d,Vector2(492,y+40),16)
			if d.rules!=null and d.rules.commerce!=null:
				d.words("−%d"%d.rules.commerce.refresh_prices[0],Vector2(552,y+49),26)
			d.plate(4,Vector2(741,y),Vector2(87,112),0,p)
		else:
			# 订购只指定货架品种，第二次支付才获得新卡。
			d.plate(3,Vector2(273,y),Vector2(81,105))
			S.sun(d,Vector2(353,y-16),21)
			if d.rules!=null and d.rules.commerce!=null:
				d.words("−%d"%d.rules.commerce.order_fee,Vector2(353,y+32),24)
			d.arrow(Vector2(393,y),Vector2(445,y))
			S.panel(d,Rect2(457,y-56,157,112))
			d.plate(3,Vector2(535,y-9),Vector2(66,84),0,p)
			d.words("上架",Vector2(535,y+53),25)
			d.arrow(Vector2(627,y),Vector2(759,y))
			S.sun(d,Vector2(692,y-28),20)
			d.plate(3,Vector2(826,y),Vector2(82,106),0,p)
			S.tick(d,Vector2(872,y+38),19,p)

## 两次同成绩、不同日累计的真实结算曲线；只有奖励折算。
static func _score(d) -> void:
	if d.rules==null or d.rules.settlement==null: return
	var profile: RiftSettlementProfile=d.rules.settlement
	var raw: int=1000
	for i: int in 3:
		d.words(["原始分","有效分","金币"][i],Vector2(240+i*300,62),34)
	for row: int in 2:
		var y: float=174+row*190
		var prior: int=0 if row==0 else profile.daily_free_score+5000
		var effective: int=profile.reward_score(raw,prior)
		var rate: float=profile.efficiency(prior)*100.0
		d.words("今日累计",Vector2(93,y-16),24)
		d.words(str(prior),Vector2(93,y+22),31)
		d.words(str(raw),Vector2(240,y+13),42)
		d.arrow(Vector2(300,y),Vector2(454,y))
		d.words("×%.1f%%"%rate,Vector2(377,y-23),25,S.GOLD if row==1 else S.GOOD)
		d.words(str(effective),Vector2(540,y+13),42,S.GOOD)
		d.arrow(Vector2(611,y),Vector2(740,y))
		d.icon(0,Vector2(781,y-37),Vector2(58,58))
		d.words(str(effective*profile.coins_per_point),Vector2(840,y+19),44,S.GOOD)
		S.bar(d,Rect2(462,y+44,156,16),float(effective)/raw)
	d.icon(1,Vector2(400,476),Vector2(65,65))
	d.words("有效分 → 生长剂",Vector2(614,485),30)

## 正式样本缺失时不给虚构数值。
static func _forge(d) -> void:
	d.plate(0,Vector2(225,230),Vector2(190,262))
	d.plate(1,Vector2(490,230),Vector2(170,240))
	d.plate(2,Vector2(755,230),Vector2(190,262),0,d.ease(.7,1.6))
	d.arrow(Vector2(322,230),Vector2(395,230))
	d.arrow(Vector2(585,230),Vector2(660,230))
