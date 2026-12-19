## 一张睡莲叶上的水珠。沿叶面推进珠心，保留接触线阻力、并滴和滑出裂口后的入水事件。
extends RefCounted

## 获得与叶片网格一致的轮廓和上卷高度。
const Botany := preload("res://scripts/adventure/sunlit_stream/botany.gd")
## 珠子滚落时沿用本场的水纹池。
const Surface := preload("res://scripts/adventure/sunlit_stream/surface_events.gd")
## 每片最多十二颗，雨中超额的细珠只回弹。
const LIMIT := 12

## 坐标以未缩放的叶柄为中心，速度沿叶面的局部 XZ 方向。
class Bead:
	## 距叶柄的位置，单位米。
	var p: Vector2
	## 相对速度，单位米每秒。
	var speed := Vector2.ZERO
	## 等效半径，合并时以半径的三次方保留相对体积。
	var radius: float
	## 新落下或刚合并时的形变，衰减至零。
	var pulse := .0
	## 接触中心的世界坐标、横向半径及其倒数，供叶面光斑选取。
	var contact := Vector4.ZERO

## 叶片自己的水珠，随着这一片叶子离开而回收。
var beads: Array[Bead] = []

## [param seed] 为叶片已有的随机相位。同一片叶子在缩放、暂停和花开前后使用相同的水珠。
func _init(seed: float) -> void:
	for i: int in 9: # 较小的水珠排得松散，较重的靠近主脉。
		var angle := i*2.4+.9+.34*sin(8.*seed+float(i)) # 在各叶片间错开。
		var radius := .074+.034*float((i*5)%6) # 未缩放的初始径向距离。
		var bead := Bead.new() # 初始不附带落下的冲击。
		bead.p = Vector2.from_angle(angle)*radius
		bead.radius = .006+.019*pow(.5+.5*sin(i*4.+.2),3.)
		if absf(bead.p.angle())<.166:
			bead.p = bead.p.rotated(.33)
		beads.append(bead)

## 反求 [param p] 的环向角度与径向进度。返回值的第二项超过 1 时已经滚出叶缘。
static func _coordinates(p: Vector2) -> Vector2:
	var q := Vector2(p.x,p.y/.93) # 撤销叶片几何在局部纵向的压缩。
	var a := q.angle() # 以自然切口为零度。
	return Vector2(a,pow(q.length()/Botany.blade_radius(a),1./.83))

## [param uv] 为叶面极坐标。叶缝往外逐渐张开，中心的小缺口允许露珠排走。
static func _outside(uv: Vector2) -> bool:
	return uv.y>1. or absf(uv.x)<.025+.16*uv.y*uv.y

## 让落在 [param p] 的雨滴以 [param force] 权重接入叶面。返回假时它穿过了缺口。
func catch_rain(p: Vector2, force: float) -> bool:
	if _outside(_coordinates(p)):
		return false
	if beads.size()<LIMIT and force>.23:
		var bead := Bead.new() # 雨滴先被压扁，再收成一颗水珠。
		bead.p = p
		bead.radius = .005+.012*force
		bead.pulse = 1.
		bead.speed = p.normalized()*.12*force
		beads.append(bead)
	return true

## 仅当指尖实际经过水珠附近才传递冲量。[param a] 和 [param b] 是叶片局部的起终点，[param strength] 是拖动强度。
func brush(a: Vector2, b: Vector2, strength: float) -> void:
	var path := b-a # 用行程积分，不随输入报告频率增加力度。
	for bead: Bead in beads: # 短路径处也保留端点影响。
		var closest := Geometry2D.get_closest_point_to_segment(bead.p,a,b) # 指尖划过时的最近接触点。
		var weight := 1.-smoothstep(.016,.127,closest.distance_to(bead.p)) # 只影响触点附近。
		bead.speed = (bead.speed+path*weight*strength*5.1).limit_length(.81)

## 水面最长的三个波分量。按 [param time] 秒求 [param p] 下的平均下坡方向，用于叶片整体倾角。
static func downhill(p: Vector2, time: float) -> Vector2:
	var a := Vector2(.46,.888) # 与 current.gdshaderinc 的第一列相同。
	var b := Vector2(-.34,.94) # 横穿溪流的次波。
	var c := Vector2(.891,.454) # 沿流向的长波。
	return -.62*(a*(4.31*.0148*cos(p.dot(a)*4.31-time*1.54)) + b*(7.53*.0092*cos(p.dot(b)*7.53+time*1.86)) + c*(5.40*.0085*cos(p.dot(c)*5.40-time*1.21)))

## [param tilt] 为叶片局部倾角近似，[param step] 为实秒步长。只在重力足以克服接触线阻力时滚动。
func _roll(tilt: Vector2, step: float) -> void:
	for bead: Bead in beads: # 小珠容易滞留在细叶脉上，大珠会先开始移动。
		var uv := _coordinates(bead.p) # 按上卷边缘的径向导数近似回流。
		var rim := .82*pow(uv.y,5.)*(.61+.35*cos(4.*uv.x)+.27*sin(7.*uv.x)) # 外圈的阻挡在切口处终止。
		var slope := tilt-Vector2.from_angle(uv.x)*rim # 叶面局部下坡方向。
		var friction := clampf(.027*pow(.018/bead.radius,1.65),.008,.172) # 沾滞阈值，近似坡度。
		if bead.speed!=Vector2.ZERO or slope.length_squared()>friction*friction:
			var sliding := slope.normalized()*maxf(.0,slope.length()-.77*friction) # 滚动阻力低于静止时的阻力。
			bead.speed = (bead.speed+sliding*step*5.1)*exp(-step*3.3)
			if bead.speed.length_squared()<.000006 and slope.length_squared()<=friction*friction:
				bead.speed = Vector2.ZERO
			bead.p += bead.speed*step
		bead.pulse *= exp(-step*8.7)
	_merge()

## 两颗相接时，以体积加权合并它们的速度和位置，水珠数量有固定上限。
func _merge() -> void:
	for i: int in range(beads.size()-1,0,-1): # 只检查更早的水珠；倒序允许原位回收。
		var a := beads[i] # 待并入的一颗。
		for j: int in i: # 每一对最多相遇一次。
			var b := beads[j] # 继续留在叶片上的一颗。
			var reach := (a.radius+b.radius)*.93 # 扁球接触面的有效半径。
			if a.p.distance_squared_to(b.p)>reach*reach:
				continue
			var mass := pow(a.radius,3.) # 省去共同的球体积系数。
			var total := mass+pow(b.radius,3.) # 合并之后的相对体积。
			b.p = b.p.lerp(a.p,mass/total)
			b.speed = b.speed.lerp(a.speed,mass/total)
			b.radius = pow(total,1./3.)
			b.pulse = .73
			beads.remove_at(i)
			break

## [param pose] 把叶片坐标送入本帧空间，[param tilt] 是叶片局部坡度，[param delta] 以秒计，结冰时传零。
## 从 [param first] 起写入共享批次 [param batch]，返回下一个空位。珠子离叶时向 [param surface] 送出细纹。
func advance(pose: Transform3D, tilt: Vector2, delta: float, batch: MultiMesh, first: int, surface: Surface) -> int:
	if delta>.0:
		_roll(tilt,minf(.074,delta))
	var slot := first # 一批只提交还留在叶面的实例。
	for i: int in range(beads.size()-1,-1,-1): # 离开缺口就从叶坐标转到水面坐标。
		var bead := beads[i] # 珠心局部状态。
		var uv := _coordinates(bead.p) # 与建模相同的极坐标。
		if _outside(uv):
			var spot := pose*Vector3(bead.p.x,.0,bead.p.y) # 叶尖正下方的水面。
			var hit := Vector2(spot.x,spot.z) # 触水处，单位米。
			surface.ripple(hit,.073+3.2*bead.radius,.247+11.*bead.radius,.02)
			if bead.radius>.019:
				surface.splashed.emit(hit,.27,true)
			beads.remove_at(i)
			continue
		if slot>=batch.instance_count:
			break
		var flat := 1.+.24*bead.pulse # 短暂展宽，垂直尺寸补偿体积。
		var normal := 1./(flat*flat) # 沿局部法线的压缩系数。
		var h := Botany.blade_height(uv.x,uv.y)+bead.radius*.56*normal # 底部略微没入叶皮。
		var center := pose*Vector3(bead.p.x,h,bead.p.y) # GPU 再叠加和叶片相同的水波高度。
		var basis := pose.basis*Basis.from_scale(Vector3(flat,normal,flat)*bead.radius) # 椭球随叶子倾斜。
		var radius := basis.x.length() # 拍扁时接触区也随之变宽。
		bead.contact = Vector4(center.x,center.z,radius,1./radius)
		batch.set_instance_transform(slot,Transform3D(basis,center))
		slot += 1
	return slot

## 从 [param start] 开始向共享的 [param targets] 写四颗大水珠的接触面。只在能看清叶脉的近景调用。
func cast(targets: PackedVector4Array, start: int) -> void:
	for i: int in 4: # 清空本片叶子的四个位置，避免滚落后留下旧阴影。
		targets[start+i] = Vector4.ZERO
	for bead: Bead in beads: # 保留半径最大的四颗。最多十二项，无需另建排序副本。
		var point := bead.contact # 世界平面上的圆形足印。
		if point.z<=targets[start+3].z:
			continue
		var index := start+3 # 末尾不大于新珠，向前寻找插入点。
		while index>start and point.z>targets[index-1].z:
			targets[index] = targets[index-1]
			index -= 1
		targets[index] = point
