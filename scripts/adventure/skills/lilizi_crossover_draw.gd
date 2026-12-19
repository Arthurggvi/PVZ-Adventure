## 原作事件演出；使用原画帧、独立时间轴与战斗命中时刻。
extends "res://scripts/adventure/skills/lilizi_crossover_draw_base.gd"
const Specials = preload("res://scripts/adventure/skills/lilizi_crossover_draw_special.gd")
const Tnt = preload("res://scripts/adventure/skills/lilizi_crossover_draw_tnt.gd")
var _special = Specials.new()
var _tnt = Tnt.new()

func _draw() -> void:
	if not is_instance_valid(event) or not event.context.is_active(): return
	match event.kind:
		&"tower": _tower()
		&"harming": _potion()
		&"tnt": _tnt.draw(self)
		&"blaster": _blaster()
		&"ejected": _special.ejected(self)
		&"pow": _special.pow(self)
		&"pokeball": _special.capture(self)
		&"pentagram": _special.pentagram(self)

## 塔：原版牌面与黑色墨迹提示，炸弹原帧交替，爆炸原始火团→黑灰→烟雾。
func _tower() -> void:
	var t: float = event.elapsed
	if t < 1.28:
		var alpha: float = smoothstep(0.0,0.14,t) * (1.0-smoothstep(1.04,1.28,t))
		var card_scale: float = lerpf(0.55,1.0,smoothstep(0.0,0.18,t))
		sprite("tower", size*Vector2(0.5,0.46), Vector2(128,192)*card_scale, -0.06*sin(t*10), Color(1,1,1,alpha))
		sprite("isaac_streak",Vector2(size.x*0.5,100),Vector2(minf(580,size.x*0.86),74),0,Color(1,1,1,alpha))
		centered_line("XVI - THE TOWER",96,28,Color(1,1,1,alpha))
		centered_line("Destruction brings creation",124,16,Color(0.95,0.91,0.82,alpha))
	for item: Dictionary in event.objects:
		if item.done or t < float(item.born): continue
		var p: Vector2 = world(item.p)
		var age: float = t-float(item.born)
		var urgent: float = clampf(age/(float(item.due)-float(item.born)),0,1)
		var lift: float = 42.0*absf(sin(age*11))*exp(-age*5.0)
		shadow(p+Vector2(0,7),15.0)
		var pulse: bool = int(age*(5.0+12.0*urgent))%2 == 0
		var tint: Color = Color(1.0,0.18,0.18) if pulse else Color.WHITE
		# 016_bomb 图集中 Troll Bomb 位于首行第三格。
		sprite("isaac_bombs", p-Vector2(0,8+lift), Vector2.ONE*47.0*(1.0+0.06*float(pulse)),sin(age*13+float(item.spin))*0.14,tint,Rect2(64,0,32,32))
	for b: Dictionary in event.bursts:
		if b.type != &"bomb": continue
		var age: float = t-float(b.born)
		if age < 0 or age >= 0.86: continue
		# 384×384 原图集；前12格为火焰、烟灰和散开的地面碎屑。
		var idx: int = mini(11,int(age*16.0))
		var at: Vector2 = world(b.p)
		var region := Rect2((idx%4)*96,floori(idx/4.0)*96,96,96)
		sprite("isaac_explosion",at-Vector2(0,35),Vector2.ONE*200.0*scale_world(),0,Color.WHITE,region)

## MC：原版玻璃、原始药水颜色层与粒子贴图，命中点与战斗逻辑共用。
func _potion() -> void:
	var t: float = event.elapsed
	for item: Dictionary in event.objects:
		if item.done or t<float(item.born): continue
		var u: float = clampf((t-float(item.born))/(float(item.due)-float(item.born)),0,1)
		var at: Vector2 = world(item.start.lerp(item.p,u))-Vector2(0,sin(PI*u)*138)
		var angle: float = u*float(item.spin)
		sprite("potion_overlay",at,Vector2.ONE*48,angle,Color("#431420"))
		sprite("potion",at,Vector2.ONE*48,angle)
	for b: Dictionary in event.bursts:
		if b.type != &"potion": continue
		var age: float = t-float(b.born)
		var u: float = clampf(age/0.86,0,1)
		var at: Vector2 = world(b.p)
		# 原版粒子的离散像素取样、竖直速度及向外扩散。
		for i: int in range(30):
			var a: float = float(i)*2.39996+float(b.seed%13)
			var offset: Vector2 = Vector2(cos(a),sin(a)*0.56)*(9+u*(45+float(i%5)*10))
			offset.y -= 44*sin(PI*u)
			sprite("mc_effect",(at+offset).round(),Vector2.ONE*lerpf(12,5,u),0,Color(0.43,0.10,0.20,1-u))
		for i: int in range(8):
			var a: float = float(i)*TAU/8.0
			sprite("mc_crit",at+Vector2.from_angle(a)*(12+u*38)-Vector2(0,32*u),Vector2.ONE*9,0,Color(0.83,0.73,0.78,1-u))
	for pose in event.poses:
		var age: float = t-pose.born
		if age<0 or age>1.35: continue
		var at: Vector2 = world(pose.origin)
		if age < 0.98:
			var ticks: float = floor(age*20.0)/20.0
			var turn: float = minf(1.0,sqrt(ticks/0.95))*PI*0.5
			pose.paint(self,at,scale_world(),turn,Color(1,0.28,0.28,1))
		else:
			var u: float = clampf((age-0.98)/0.37,0,1)
			for i: int in range(20):
				var a: float = float(i)*2.39996
				var p: Vector2 = at+Vector2(cos(a)*35,sin(a)*18-18)*(0.45+u)
				sprite("mc_smoke",p.round(),Vector2.ONE*lerpf(13,7,u),0,Color(1,1,1,1-u))

## Gaster Blaster 原始六帧；先趋近，停顿蓄力，逐帧开颚，4/5交替、束宽脉冲与后坐收束。
func _blaster() -> void:
	var t: float = event.elapsed
	var fade: float = smoothstep(0.0,0.3,t)*(1.0-smoothstep(2.15,2.7,t))
	draw_rect(Rect2(Vector2.ZERO,size),Color(0,0,0,0.57*fade))
	for item: Dictionary in event.beams:
		var a: Vector2 = world(item.a)
		var b: Vector2 = world(item.b)
		var axis: Vector2 = (b-a).normalized()
		var approach: float = 1.0-pow(2.0/3.0,floor(t*30.0))
		var fire_age: float = t-0.92
		var ticks: int = int(floor(fire_age*30.0))
		var recoil: float = minf(64.0,maxf(0.0,fire_age)*75.0)
		var head: Vector2 = a-axis*(125.0*(1.0-approach)+recoil)
		var frame: int = clampi(int((t-0.78)*30.0),0,4) if fire_age<0 else 4+posmod(ticks,2)
		var beam_alpha: float = 1.0-clampf((fire_age-0.91)*5.2,0,1)
		if fire_age>=0.0 and beam_alpha>0.0:
			var width: float = 68.0*clampf((fire_age+1.0/30.0)*6.0,0,1)*(1.0+0.19*sin(ticks/1.5))
			if fire_age>0.91: width*=pow(0.8,(fire_age-0.91)*30.0)
			var start: Vector2 = head+axis*40
			draw_line(start,b+axis*180,Color(0.60,0.60,0.60,beam_alpha),maxf(1,width))
			draw_line(start,b+axis*180,Color(1,1,1,beam_alpha),maxf(1,width*0.82))
		var angle: float = axis.angle()-PI*0.5+(1.0-approach)*0.7
		sprite("blaster_native",head,Vector2(86,114),angle,Color(1,1,1,fade*beam_alpha),Rect2(frame*43,0,43,57))
