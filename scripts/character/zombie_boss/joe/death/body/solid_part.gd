## 从原画上剥落的实体护甲。正面保留原始纹理，内衬、倒角与断面随三轴自旋独立受光。
extends Node2D
## 熔炉上方的冷色主灯方向，坐标的负 Z 朝观察者。
const KEY_LIGHT:=Vector3(-.48,-.43,-.76)
## 左上灯光与观察方向的半程向量，用于硬质金属的窄高光。
const HALF_LIGHT:=Vector3(-.257,-.229,-.939)
var art:Texture2D
var hull:PackedVector2Array
var uv:PackedVector2Array
var order:PackedInt32Array
var source_id:String
var floor_y:float
var origin:Vector2
var v:Vector3
var spin:Vector3
var orientation:Vector3=Vector3.ZERO
var drift:Vector3=Vector3.ZERO
var thickness:float
var elapsed:float=0.
var heat:float=1.
var settled:bool=false
var touched:bool=false
var impact:float=-100.
func rnd(s:float)->float:return fposmod(sin(s*127.1+311.7)*43758.5453,1.)
func setup(r:Dictionary,rig:RefCounted,c:Vector2,amp:float,seed:float)->bool:
	source_id=r.id;art=rig.textures[r.layer]
	origin=rig.map_point(r.layer,Vector2(r.center[0],r.center[1]))
	global_position=origin;floor_y=rig.foot.y
	for xy:Array in r.points:
		var p:=Vector2(xy[0],xy[1]);uv.append(p);hull.append(rig.map_point(r.layer,p)-origin)
	order=Geometry2D.triangulate_polygon(hull)
	if order.is_empty():return false
	thickness=maxf(2.4,float(r.thickness)*rig.body.global_scale.x)
	var dir:Vector2=(origin-c).normalized()
	if dir.length_squared()<.01:dir=Vector2.LEFT
	dir=(dir*.62+Vector2(-.50,-.18)+Vector2.from_angle(seed*2.399)*.34).normalized()
	var speed:float=(140.+rnd(seed+4.)*170.)*amp
	var initial:Vector2=dir*speed+rig.velocity*.13
	v=Vector3(initial.x,initial.y-90.*amp,lerpf(-110.,210.,rnd(seed+6.)))
	spin=Vector3(lerpf(-7.,7.,rnd(seed+2.)),lerpf(-9.,9.,rnd(seed+5.)),lerpf(-9.,9.,rnd(seed+9.)))
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return true
func _support(rotation3:Basis)->float:
	var low:float=-1000.
	for p:Vector2 in hull:
		var q:Vector3=rotation3*Vector3(p.x,p.y,0.) # 先取板中面，再选择旋转后更靠地的一侧。
		low=maxf(low,q.y+absf(rotation3.z.y)*thickness*.5)
	return low
func advance(dt:float)->void:
	elapsed+=dt
	if not settled:
		var before:float=global_position.y
		v+=Vector3(-18.,510.,0.)*dt;v*=exp(-dt*.65)
		drift+=v*dt;orientation+=spin*dt;spin*=exp(-dt*.45)
		global_position=origin+Vector2(drift.x,drift.y)
		var low:float=_support(Basis.from_euler(orientation))
		if global_position.y+low>=floor_y and v.y>0.:
			drift.y=floor_y-low-origin.y;global_position.y=floor_y-low
			if not touched:impact=elapsed;touched=true
			v.y*=-.24;v.x*=.54;v.z*=.32;spin*=.49
			if absf(v.y)<21. and absf(v.x)<14.:
				settled=true;v=Vector3.ZERO;spin=Vector3.ZERO
	heat=exp(-elapsed*.82)
	queue_redraw()
## 按实际剖面法线 [param n] 计算冷色镜面和炉底暖色反照；[param seam] 表示断口余热。
func _metal(n:Vector3,seam:float)->Color:
	var diffuse:float=maxf(0.,n.dot(KEY_LIGHT)) # 左上方冷色主灯。
	var glint:float=pow(maxf(0.,n.dot(HALF_LIGHT)),13.) # 翻转过灯源时才闪现的窄带高光。
	var bounce:float=maxf(0.,n.y) # 炉光从舰桥下方向上。
	return Color(.14,.13,.17)+Color(.51,.56,.64,0.)*diffuse+Color(.31,.15,.055,0.)*bounce+Color(.47,.42,.32,0.)*glint+Color(.16,.38,.48,0.)*heat*seam

## 向同次绘制的 [param points] 和 [param colors] 写入一段倒角的两个三角形。
## [param a]、[param b] 沿外端，[param c]、[param d] 沿内端，两侧分别以 [param outer] 和 [param inner] 着色。
func _facet(points:PackedVector2Array,colors:PackedColorArray,a:Vector2,b:Vector2,c:Vector2,d:Vector2,outer:Color,inner:Color)->void:
	points.append_array(PackedVector2Array([a,b,c,a,c,d]))
	colors.append_array(PackedColorArray([outer,outer,inner,outer,inner,inner]))

## 用同一凸起外壳绘制投影、正反面和向镜头可见的剖面；每块护甲共用一次侧壁提交。
func _draw()->void:
	if art==null or order.is_empty():return
	var rot:=Basis.from_euler(orientation) # 当前护甲在三维空间的朝向。
	var factor:float=1./maxf(.58,1.+drift.z/950.) # 离开角色平面后的透视缩放。
	var lip:=Vector2(rot.z.x,rot.z.y)*thickness*.5*factor # 中面到端面的投影位移。
	var front:=PackedVector2Array() # 带原画的正面。
	var near_rim:=PackedVector2Array() # 正面倒角与断口的接线。
	var far_rim:=PackedVector2Array() # 断口与背部倒角的接线。
	var back:=PackedVector2Array() # 铸造内衬的背面。
	for p:Vector2 in hull: # 将原画轮廓绕实际质心旋转。
		var vertex:Vector3=rot*Vector3(p.x,p.y,0.) # 旋转后的中面顶点。
		var mid:=Vector2(vertex.x,vertex.y)*factor # 中面投影。
		front.append(mid*.91-lip);near_rim.append(mid-lip*.50)
		far_rim.append(mid+lip*.54);back.append(mid*.88+lip)
	var shadow_y:float=floor_y-global_position.y # 离地越远，实体接触影越轻。
	draw_set_transform(Vector2(0.,shadow_y),0.,Vector2(1.,.20))
	draw_circle(Vector2.ZERO,clampf(sqrt(float(hull.size()))*4.,5.,12.),Color(.008,.006,.012,.23/(1.+maxf(0.,shadow_y)*.015)))
	draw_set_transform(Vector2.ZERO)
	var side_points:=PackedVector2Array() # 所有可见剖面共用无索引三角形批次。
	var side_colors:=PackedColorArray() # 每一圈倒角顶点的实际光照。
	var winding:float=-1. if Geometry2D.is_polygon_clockwise(hull) else 1. # 原画轮廓的环绕方向。
	for i:int in hull.size(): # 只提交朝向镜头的三个剖面。
		var j:int=(i+1)%hull.size() # 当前边的另一端。
		var e:Vector2=hull[j]-hull[i] # 原画平面上的轮廓切向。
		var side:Vector3=rot*Vector3(e.y,-e.x,0.).normalized()*winding # 断口法线。
		var near_normal:Vector3=(side*.62-rot.z*.78).normalized() # 外侧抛光倒角法线。
		var far_normal:Vector3=(side*.76+rot.z*.65).normalized() # 内衬边缘法线。
		if near_normal.z<0.:
			var bevel:Color=_metal(near_normal,.65) # 明亮薄边与粗糙侧壁有光泽差。
			_facet(side_points,side_colors,front[i],front[j],near_rim[j],near_rim[i],bevel.lightened(.14),bevel)
		if side.z<0.:
			var edge:Color=_metal(side,.94) # 断口外缘充能，较深一圈仍有阴影。
			_facet(side_points,side_colors,near_rim[i],near_rim[j],far_rim[j],far_rim[i],edge,edge.darkened(.39))
		if far_normal.z<0.:
			var inner:Color=_metal(far_normal,.26) # 背部保留较暗氧化层。
			_facet(side_points,side_colors,far_rim[i],far_rim[j],back[j],back[i],inner.darkened(.27),inner)
	if not side_points.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),PackedInt32Array(),side_points,side_colors)
	var colors:=PackedColorArray() # 端面沿用源网格的固定三角剖分。
	colors.resize(hull.size())
	if rot.z.z>0.002:
		var light:float=.47+.46*maxf(0.,(-rot.z).dot(KEY_LIGHT))+heat*.17 # 正面保留原画上的黄铜与紫钢色泽。
		colors.fill(Color(light,light,light+heat*.09))
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),order,front,colors,uv,PackedInt32Array(),PackedFloat32Array(),art.get_rid())
	elif rot.z.z<-.002:
		var graphite:Color=_metal(rot.z,.14) # 内衬压槽周围的小台阶。
		colors.fill(graphite.darkened(.32))
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),order,back,colors)
		for i:int in back.size(): # 反向翻转时可见的冲压凹面。
			back[i]=lip+(back[i]-lip)*.71
		colors.fill(graphite.darkened(.63))
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),order,back,colors)
