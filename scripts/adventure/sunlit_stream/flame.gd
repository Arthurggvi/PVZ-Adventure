## 溪面一簇热羽流的静态截面。每格使用多条独立扭转的曲面，火星同批抬升，水面使用镜像机位看同一簇火。
extends RefCounted

## 曲面拼接与合批工具。
const Loom := preload("res://scripts/adventure/sunlit_stream/loom.gd")
## 共用正反机位和波场。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")

## [param small] 减少背侧分叉和纵向采样，保留同样的持续时间、宽度和火星。返回一格火浪。
static func _tongues(small: bool) -> ArrayMesh:
	var form := Loom.new() # 火舌和火星相互独立，按从背到前的顺序叠绘。
	var count := 6 if small else 9 # 一半为背面主火，剩余为贴水的小股。
	var steps := 8 if small else 12 # 扭转的纵向精度。
	for i: int in count: # 长短交错的两排火舌，不提前烘入任何运动。
		var front := i>=ceili(count*.5) # 前排的矮火带。
		var n := floori(count*.5) if front else ceili(count*.5) # 本排截面数。
		var x := (float(i%ceili(count*.5))+.5)/n-.5 # 归一化格宽。
		var z := .089 if front else -.052 # 前后排有实际空间厚度。
		for j: int in steps+1: # 从贴水的根部上升到尖端。
			var t := float(j)/steps # 火舌沿程位置。
			for side: int in 3: # 三列顶点构成有弧度的截面。
				var f := float(side-1) # 横向的有符号位置。
				form.add(Vector3(x+f*.01,t,z+.007*(1.-f*f)),Vector2(f,t),Color.WHITE,float(i),float(front))
		form.stitch(steps,2)
	for i: int in 6: # 悬浮的小火星到达尖端后随气流飘移。
		for j: int in 2: # 尾部热量较低。
			for side: int in 2: # 横向两侧。
				var u := float(side*2-1) # 火星局部横坐标。
				form.add(Vector3(u*.005,float(j),.16),Vector2(u,float(j)),Color.WHITE,float(i)+11.,2.)
		form.stitch(1,1)
	return form.mesh()

## [param rig] 的两个机位通过图层共享同一批几何。最多容纳五条完整火带，不额外创建视口。
static func batch(rig: Optics) -> MultiMesh:
	var heat := rig.material(preload("res://shaders/adventure/sunlit_stream/ember.gdshader")) # 水冠和水汽之间的火。
	heat.render_priority = 3
	var fire := Loom.batch(rig.view,"Flame",_tongues(rig.compact),heat,65,true,Optics.FLAMES) # 一格一个实例。
	fire.visible_instance_count = 0
	return fire
