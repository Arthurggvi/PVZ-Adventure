## 书脊铰链与连续曲面纸叶。只在翻页期间绘制投影网格，不做屏幕截图或永久着色器。
extends Control
class_name RiftTutorialCurl

## 实际纸张横向分段；每条共享端点以避免裂缝。
const STRIPS: int=36
## 正式书页及封套纹理。
const PAPER := "res://assets/rift/ui/trial_ledger.webp"
const COVER := "res://assets/rift/ui/commerce/v3/handheld/cotton_cover.webp"
## 书脊、纸宽和高，统一使用书册设计坐标。
var right: Rect2
var left_width: float=380.0
## 当前实印及反面，不复制图像数据。
var _front: Texture2D
var _paper: Texture2D
var _cover: Texture2D
var _opening: bool=false
var _progress: float=0.0

## [param area] 右页真实区域，[param face] 当前印面，[param cover] 是否翻封皮。
func begin(area: Rect2,face: Texture2D,cover: bool=false) -> void:
	right=area
	_front=face
	_opening=cover
	if _paper==null: _paper=load(PAPER) as Texture2D
	if cover and _cover==null: _cover=load(COVER) as Texture2D
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	z_index=20
	show()
	queue_redraw()

## [param value] 由右侧翻到左侧的归一化角度。
func turn(value: float) -> void:
	_progress=clampf(value,0.0,1.0)
	queue_redraw()

## 移除印面引用再关闭，旧页可立即回收。
func finish() -> void:
	_front=null
	hide()
	queue_redraw()

## [param u] 从书脊至外沿，[param v] 从书顶至书底。
## 使用同一曲面投影，折页跨脊后缩入目录纸的实际宽度。
func _point(u: float,v: float) -> Vector2:
	var phase: float=PI*_progress
	var lift: float=sin(phase)
	var angle: float=phase+sin(PI*u)*.42*lift+u*.13*lift
	var dx: float=u*cos(angle)
	var depth: float=u*sin(angle)
	var spread: float=right.size.x if dx>=0.0 else left_width
	var perspective: float=1.0/(1.0+maxf(0.0,depth)*.16)
	var bow: float=sin(PI*u)*lift*13.0
	return Vector2(right.position.x+dx*spread*perspective,right.get_center().y+(v-.5)*right.size.y*perspective-bow)

## [param u] 曲面位置，[param back] 纸背比正面略暗。
func _shade(u: float,back: bool) -> Color:
	var rise: float=sin(PI*_progress)
	var angle: float=PI*_progress+sin(PI*u)*.42*rise
	var light: float=clampf(.95-.30*rise+.20*absf(cos(angle))+.08*sin(u*PI),.60,1.0)
	if back: light*=.96
	return Color(light,light*.985,light*.95,1)

## 光影跟随实际纸边，边缘到脊的投影与网格共用轨迹。
func _draw() -> void:
	if not visible or _paper==null: return
	var phase: float=sin(PI*_progress)
	if phase>.002:
		var edge: Vector2=_point(1,.5)
		var width: float=absf(edge.x-right.position.x)
		var at: float=minf(edge.x,right.position.x)
		for layer: int in 6: # 低成本柔化的接触影，不另设离屏模糊。
			var margin: float=float(6-layer)*8.0*phase
			var shadow:=Rect2(at-margin,right.position.y+8+layer*2,width+margin*2,right.size.y-12)
			draw_rect(shadow,Color(.13,.10,.06,.028*phase))
	for i: int in STRIPS:
		var a: float=float(i)/STRIPS
		var b: float=float(i+1)/STRIPS
		var points:=PackedVector2Array([_point(a,0),_point(b,0),_point(b,1),_point(a,1)])
		var across: float=points[1].x-points[0].x
		if absf(across)<.015: continue
		var back: bool=across<0
		var source: Texture2D=_cover if _opening and not back else (_paper if back else _front)
		if source==null: source=_paper
		var paper_back: bool=source==_paper
		var ua: float=1.0-a if back else a
		var ub: float=1.0-b if back else b
		if paper_back:
			ua=.514+ua*.455
			ub=.514+ub*.455
		var v0: float=.055 if paper_back else 0.0
		var v1: float=.940 if paper_back else 1.0
		var uv:=PackedVector2Array([Vector2(ua,v0),Vector2(ub,v0),Vector2(ub,v1),Vector2(ua,v1)])
		var colors:=PackedColorArray([_shade(a,back),_shade(b,back),_shade(b,back),_shade(a,back)])
		draw_polygon(points,colors,uv,source)
	draw_line(_point(1,0),_point(1,1),Color(.40,.30,.17,.52),1.2,true)
