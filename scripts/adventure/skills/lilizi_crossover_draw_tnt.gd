## Minecraft 1.20.1 TNT：原版方块三面纹理、20Hz 引信、离散物理及16帧爆炸。
## 只绘制三张四边形及有限粒子，不创建3D场景、视口或新美术。
extends RefCounted

func draw(v) -> void:
	var t: float = v.event.elapsed
	var item: Dictionary = v.event.objects[0]
	if t < float(item.born): return
	var at: Vector2 = v.world(item.p)
	var factor: float = v.scale_world()
	if not item.done:
		var age: float = floorf((t-float(item.born))*20.0)/20.0
		var left: float = maxf(0.0,float(item.due)-t)
		# 原版引信最后10 tick的四次方膨胀，最大约1.3倍。
		var swell: float = 1.0+0.3*pow(clampf(1.0-left/0.5,0.0,1.0),4.0)
		var flash: bool = posmod(floori(left*20.0)/5,2)==0
		var h: float = maxf(0.0,float(item.get("height",0.0)))*factor
		var edge: float = clampf(58.0*factor,42.0,78.0)*swell
		v.shadow(at+Vector2(0,10),edge*0.55,0.31-clampf(h/170.0,0.0,0.24))
		_cube(v,at-Vector2(0,h),edge,flash)
		# 原版烟雾向上漂移，粒子位置离散在游戏tick。
		for i: int in range(7):
			var life: float = fposmod(age+float(i)*0.15,1.05)
			var offset := Vector2(sin(i*2.41+life*2.0)*12.0, -edge-h*0.15-life*57.0)
			v.sprite("mc_smoke",(at+offset).round(),Vector2.ONE*lerpf(11.0,20.0,life/1.05),0,Color(0.33,0.33,0.33,0.72*(1.0-life/1.05)))
	for burst: Dictionary in v.event.bursts:
		if burst.type != &"tnt": continue
		var age: float = t-float(burst.born)
		# 巨型原版爆炸粒子分批出现在球形区域，互相错开2~5 tick。
		for i: int in range(11):
			var q: float = age-float(i%4)*0.047
			if q<0.0 or q>=0.82: continue
			var frame: int = mini(15,floori(q*20.0))
			var angle: float = float(i)*2.399963
			var radius: float = (0.0 if i==0 else 30.0+float(i%4)*26.0)*factor
			var offset := Vector2(cos(angle),sin(angle)*0.58)*radius
			var extent: float = (156.0 if i==0 else 76.0+float(i%3)*17.0)*factor
			v.sprite("mc_explosion_frames",(at+offset-Vector2(0,16)).round(),Vector2.ONE*extent,0,Color.WHITE,Rect2(32*frame,0,32,32))

func _cube(v, at: Vector2, edge: float, flash: bool) -> void:
	var half: float = edge*0.52
	var depth: float = edge*0.27
	var height: float = edge*0.82
	var front := at+Vector2(0,4)
	var left := front+Vector2(-half,-depth)
	var right := front+Vector2(half,-depth)
	var back := front+Vector2(0,-2.0*depth)
	var up := Vector2(0,-height)
	_face(v,"mc_tnt_side",PackedVector2Array([left+up,front+up,front,left]),0.78,flash)
	_face(v,"mc_tnt_side",PackedVector2Array([front+up,right+up,right,front]),0.94,flash)
	_face(v,"mc_tnt_top",PackedVector2Array([back+up,right+up,front+up,left+up]),1.0,flash)

func _face(v, key: String, points: PackedVector2Array, shade: float, flash: bool) -> void:
	var texture: Texture2D = v.textures.get(key) as Texture2D
	if texture == null: return
	var uv := PackedVector2Array([Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)])
	var colors := PackedColorArray([Color(shade,shade,shade),Color(shade,shade,shade),Color(shade,shade,shade),Color(shade,shade,shade)])
	v.draw_polygon(points,colors,uv,texture)
	# Minecraft的白色overlay由渲染时生成，不存在另一张白色TNT资源。
	if flash: v.draw_colored_polygon(points,Color(1,1,1,0.76))
