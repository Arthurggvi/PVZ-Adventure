## 原样片三次 Bézier 撕纸曲线。分段四边形避免凹多边形三角化失败。
extends RefCounted
class_name RiftLaunchRibbon

const L: float=-297.0
const W: float=594.0
const TEAR: float=-266.0

## 离散纤维与样片相同的幅度；固定种子，不在每帧随机。
static func edge() -> PackedFloat32Array:
	var result:=PackedFloat32Array()
	var seed: int=921
	for i: int in 240:
		seed=(seed+0x6D2B79F5)&0xffffffff
		var t: int=seed
		t=((t^(t>>15))*(1|t))&0xffffffff
		t=(t+(((t^(t>>7))*(61|t))&0xffffffff))^t
		result.append(float((t^(t>>14))&0xffffffff)/4294967296.0*3.0-1.5)
	return result

static func serrated(x: float,fibers: PackedFloat32Array) -> float:
	var q: float=clampf((x-L)/W,0,1)*220.0
	var i: int=int(q)
	return TEAR+lerpf(fibers[i],fibers[i+1],q-i)

static func draw(host: CanvasItem,p: float,release: float,fibers: PackedFloat32Array,segments: int) -> void:
	if p<=.002 or release>=.995: return
	var start: float=L+W*p
	var end_x: float=L+W*p*1.40
	var end_y: float=TEAR-45-52*sin(p*2.7)
	var shift:=Vector2(release*90,release*150)
	var points:=PackedVector2Array()
	var bottom:=PackedVector2Array()
	for i: int in range(segments+1):
		var u: float=float(i)/segments
		var v: float=1-u
		var x: float=v*v*v*start+3*v*v*u*(start+60)+3*v*u*u*(end_x-55)+u*u*u*end_x
		var y: float=v*v*v*(TEAR-21)+3*v*v*u*(TEAR-99)+3*v*u*u*(end_y-57)+u*u*u*end_y
		points.append(Vector2(x,y).rotated(release*.12)+shift)
		bottom.append(Vector2(x,y+38+serrated(L+W*p*(1-u),fibers)-TEAR).rotated(release*.12)+shift)
	for i: int in segments:
		var quad:=PackedVector2Array([points[i],points[i+1],bottom[i+1],bottom[i]])
		var shadow:=PackedVector2Array()
		for point: Vector2 in quad: shadow.append(point+Vector2(4,10))
		host.draw_primitive(shadow,PackedColorArray([Color(.12,.11,.08,.13*(1-release))]),PackedVector2Array())
		var a: Color=_shade(float(i)/segments,release)
		var b: Color=_shade(float(i+1)/segments,release)
		host.draw_primitive(quad,PackedColorArray([a,b,b.darkened(.045),a.darkened(.045)]),PackedVector2Array())
	host.draw_polyline(points,Color(1,.987,.90,.86*(1-release)),1.3,true)

static func _shade(t: float,release: float) -> Color:
	var c: Color=Color("bcb799").lerp(Color("eee5ca"),t/.34) if t<.34 else (Color("eee5ca").lerp(Color("e3d8b9"),(t-.34)/.42) if t<.76 else Color("e3d8b9").lerp(Color("c2b799"),(t-.76)/.24))
	c.a=1-release
	return c
