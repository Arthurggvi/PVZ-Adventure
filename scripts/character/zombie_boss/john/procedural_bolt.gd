## 共享闪电几何：不等距细分主通道，并用渐尖的柔光横截面表现电丝。
## 每次放电合并为一个索引绘制批次，不分配贴图、粒子节点或渲染目标。
extends RefCounted

## 电浆主色。
const VIOLET := Color(.66,.10,1.)
## 细电芯的白紫色。
const CORE := Color(1.,.88,1.)
## 光丝横截面的采样位置。
const CROSS := [-1.,-.55,-.23,-.065,0.,.065,.23,.55,1.]
## 柔光横截面的强度。
const ENERGY := [0.,.025,.13,.44,.98,.44,.13,.025,0.]

## 返回从 [param a] 到 [param b] 的确定性折线，坐标均为绘制对象的局部像素。
## [param seed_value] 固定本次放电的形状；[param jitter] 限制横向扰动的像素幅度。
static func make_path(a:Vector2,b:Vector2,seed_value:int,jitter:float)->PackedVector2Array:
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value # 只影响当前效果的确定性随机源。
	return _path(a,b,rng,jitter)

## 向 [param target] 提交完整放电；目标须为 CanvasItem 或提供 [code]triangles[/code] 方法。
## [param a] 与 [param b] 是局部起终点；[param seed_value] 使同一次放电保持稳定形状。
## [param gain] 控制光强，[param width] 控制光丝宽度，[param jitter] 控制横向扰动像素幅度。
## [param branches] 决定是否生成支路；光强低于 0.025 或通路短于 2 像素时不绘制。
static func draw(target:Object,a:Vector2,b:Vector2,seed_value:int,gain:float,width:float,jitter:float,branches:bool=true)->void:
	if gain<.025 or a.distance_to(b)<2.:return
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value # 只影响当前效果的确定性随机源。
	var spine:=_path(a,b,rng,jitter) # 放电的主通道。
	var vertices:=PackedVector2Array();var indices:=PackedInt32Array();var colors:=PackedColorArray() # 合并后的角色局部顶点；合并后的三角形索引；每个顶点的颜色与透明度。
	_append(spine,width,gain,rng,false,vertices,indices,colors)
	var length:=a.distance_to(b) # 当前放电通路长度。
	if branches and length>11.:
		var count:=mini(6,maxi(1,int(length/66.))+int(rng.randf()>.55)) # 本次尝试生成的支路数量。
		var used:Dictionary={} # 避免分叉重复占用同一个节点。
		for _i in range(count): # 支路生成尝试序号；重叠节点会跳过。
			var k:=rng.randi_range(1,spine.size()-2) # 主通道中选定的分叉节点索引。
			if used.has(k):continue
			used[k]=true
			var frac:=float(k)/float(spine.size()-1) # 分支沿主通道的相对位置。
			var angle:float=(spine[k+1]-spine[k-1]).angle()+(-1. if rng.randf()<.5 else 1.)*rng.randf_range(.38,1.7) # 支路相对主通道偏转后的传播角度，单位为弧度。
			var reach:=minf(length*rng.randf_range(.08,.43)*(1.-.45*frac),jitter*3.2+24.) # 该支路向外延伸的长度。
			var branch:=_path(spine[k],spine[k]+Vector2.from_angle(angle)*reach,rng,jitter*rng.randf_range(.27,.65)) # 二级分支的折线。
			var energy:=gain*rng.randf_range(.22,.60)*(1.-.25*frac) # 当前瞬态光强。
			_append(branch,width*rng.randf_range(.45,.74),energy,rng,true,vertices,indices,colors)
			if reach>56. and rng.randf()<.62 and branch.size()>3:
				var j:=rng.randi_range(1,branch.size()-2) # 选定的二级分叉节点。
				angle+=(-1. if rng.randf()<.5 else 1.)*rng.randf_range(.55,1.35)
				var tip:=branch[j]+Vector2.from_angle(angle)*reach*rng.randf_range(.22,.50) # 渐尖的电光末端。
				_append(_path(branch[j],tip,rng,jitter*.25),width*.30,energy*.43,rng,true,vertices,indices,colors)
	if target is CanvasItem:
		RenderingServer.canvas_item_add_triangle_array(target.get_canvas_item(),indices,vertices,colors)
	else:
		target.call("triangles",vertices,indices,colors)

## 返回连接 [param a] 与 [param b] 的不等距细分折线，避免逐帧重掷形状造成抽搐。
## [param rng] 是本次放电独享的随机源；[param jitter] 是局部像素单位的横向扰动上限。
static func _path(a:Vector2,b:Vector2,rng:RandomNumberGenerator,jitter:float)->PackedVector2Array:
	var length:=a.distance_to(b) # 当前放电通路长度。
	var points:=PackedVector2Array([a,b]) # 细分中的主通道折线。
	var levels:=clampi(int(log(maxf(length,20.)/15.)/log(2.))+1,2,5) # 最多五级的细分次数。
	var amplitude:=minf(jitter,length*.36) # 主通道横向扰动上限。
	for level in range(levels): # 当前细分层级，用于逐层衰减扰动。
		var next:=PackedVector2Array() # 本级细分后的折线。
		for i in range(points.size()-1): # 待细分线段的起点索引。
			var delta:=points[i+1]-points[i] # 当前线段的方向。
			var normal:=Vector2(-delta.y,delta.x).normalized() # 线段横向的单位法线。
			var offset:=rng.randf_range(-1.,1.)*minf(delta.length()*.54,amplitude*pow(.53,level))*rng.randf_range(.55,1.25) # 当前细分节点的横向扰动。
			next.append(points[i]);next.append(points[i]+delta*rng.randf_range(.27,.73)+normal*offset)
		next.append(points[-1]);points=next
	return points

## 将 [param path] 扩展为柔光三角网格，并追加到 [param vertices]、[param indices]、[param colors]。
## [param width] 控制局部光丝宽度，[param gain] 控制光强；[param rng] 提供稳定的局部粗细变化。
## [param tip] 为真时让末梢渐尖且完全透明；[param path] 须包含至少两个局部坐标点。
static func _append(path:PackedVector2Array,width:float,gain:float,rng:RandomNumberGenerator,tip:bool,vertices:PackedVector2Array,indices:PackedInt32Array,colors:PackedColorArray)->void:
	var start:=vertices.size();var count:=path.size() # start 是新增路径在合并顶点中的起始索引；count 是路径节点数。
	var distances:=PackedFloat32Array([0.]);var distance:=0. # 每个节点到起点的累计路径长度；沿路径的累计距离。
	for i in range(1,count): # 累计当前节点之前的路径长度。
		distance+=path[i-1].distance_to(path[i]);distances.append(distance)
	var frequency:=1.3+rng.randf_range(.2,1.3);var phase:=rng.randf_range(0.,3.) # 固定放电内的粗细变化频率；固定放电内的粗细变化相位。
	for i in range(count): # 当前待扩展横截面的路径节点索引。
		var u:=distances[i]/maxf(.001,distance) # 当前节点沿整条路径的归一化累计距离。
		var direction:=path[mini(count-1,i+1)]-path[maxi(0,i-1)] # 当前线段的传播方向。
		var normal:=Vector2(-direction.y,direction.x).normalized() # 线段横向的单位法线。
		var bend:=.55+.45*pow(sin(u*PI*frequency+phase),2.) # 沿电芯变化的局部粗细系数。
		var taper:=pow(1.-u,.9 if tip else .32)*minf(1.,u*15.+.30) # 支路朝末梢收细的比例。
		if i==count-1 and not tip:taper=.24
		var outer:=maxf(.8,width*2.65*taper*bend) # 软光晕的当前外半径。
		var local_gain:=gain*(.48+.45*bend+.12*rng.randf()) # 带局部扰动的光丝强度。
		for j in range(CROSS.size()): # 横截面采样位置及光强表的对应索引。
			vertices.append(path[i]+normal*outer*CROSS[j])
			var color:=VIOLET.lerp(CORE,pow(1.-absf(CROSS[j]),6.)) # 当前顶点的光学颜色。
			color.a=minf(1.,local_gain*ENERGY[j]*1.85)
			if tip and i==count-1:color.a=0.
			colors.append(color)
		if i==0:continue
		for j in range(CROSS.size()-1): # 相邻横截面采样之间的网格条带索引。
			var p:=start+(i-1)*CROSS.size()+j;var q:=p+CROSS.size() # p 是前一横截面的起始顶点；q 是当前横截面的对应顶点。
			indices.append_array(PackedInt32Array([p,q,p+1,p+1,q,q+1]))
