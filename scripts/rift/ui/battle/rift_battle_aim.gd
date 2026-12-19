## 真实格子的轻量投放预览；仅目标或候选变化时重绘，不推算额外范围。
extends Control
class_name RiftBattleAim

## 与快装托盘共用图标、分段容量和候选读数。
const CapacityGauge = preload("res://scripts/rift/ui/battle/rift_battle_capacity_gauge.gd")
## 当前目标格在画布中的四角。
var _points: PackedVector2Array=[]
## 当前拿起的静态图标。
var _art: Texture2D
## 是否通过原生预检。
var _allowed: bool=false
## 紧贴候选格上沿的容量刻尺。
var _gauge: CapacityGauge
## 候选只读信息。
var _candidate: Dictionary={}
## 拒绝反馈不改变候选规则。
var _rejection: Tween

## 同一刻尺在不同候选格之间移动，透明热区由父节点管理。
func _ready() -> void:
	_gauge = CapacityGauge.new()
	add_child(_gauge)

## [param build] 当前构筑，[param uid] 手持卡，[param cell] 真实格，[param quote] 权威候选。
func present(build: RiftBuildState,uid: String,cell: PlantCell,quote: Dictionary) -> void:
	_points.clear()
	_candidate=quote
	if cell==null or uid.is_empty():
		hide()
		return
	var transform: Transform2D=get_global_transform_with_canvas().affine_inverse()*cell.get_global_transform_with_canvas() # 跨画布坐标转换。
	for corner: Vector2 in [Vector2.ZERO,Vector2(cell.size.x,0),cell.size,Vector2(0,cell.size.y)]: # 实际格四角。
		_points.append(transform*corner)
	_art=RiftUiArt.texture(RiftUiArt.card_key(build,build.inventory.card(uid)))
	_allowed=bool(quote.get("allowed",false))
	var used: int = int(quote.get("used",build.used_capacity())) # 只投影本次实际候选。
	var after: int = int(quote.get("after",used)) # 有些动作会同时改变有效上限。
	var limit: int = int(quote.get("limit",build.effective_capacity())) # 始终显示投放后的上限。
	if _allowed or after!=used or after>limit:
		var middle: Vector2 = (_points[0]+_points[2])*0.5 # 刻尺贴住本次格心的上方。
		var edge: float = CapacityGauge.EXTENT.x # 和边缘保持最小间隔。
		_gauge.position = Vector2(clampf(middle.x-edge*0.5,8,maxf(8,size.x-edge-8)),maxf(83,minf(_points[0].y,_points[1].y)-CapacityGauge.EXTENT.y-6))
		_gauge.present(used,after,limit,_allowed)
	else:
		_gauge.hide()
	show()
	queue_redraw()

## 放下卡片后立即归还上次预览图，不在交战与结算中持有它。
func clear() -> void:
	hide()
	_points.clear()
	_candidate.clear()
	_art = null
	queue_redraw()

## 失败时短促收缩透明度，保留原位候选与手持。
func reject() -> void:
	if not visible: return
	if _rejection!=null and _rejection.is_valid(): _rejection.kill()
	modulate.a=0.35
	_rejection=create_tween().set_ignore_time_scale(true)
	_rejection.tween_property(self,"modulate:a",1.0,0.17)

## 格上的方向与本体剪影保留，容量由上沿实体刻尺承接。
func _draw() -> void:
	if _points.size()!=4: return
	var tint: Color=Color("d8e2b2") if _allowed else Color("cf8062") # 土地上的浅轮廓与纸签深墨分开处理。
	var center: Vector2=(_points[0]+_points[2])*0.5 # 目标中心。
	var bounds: Rect2=Rect2(_points[0],_points[2]-_points[0]).abs() # 当前画布矩形。
	draw_colored_polygon(_points,Color(tint,0.13))
	for index: int in 4: # 四角短线不遮植物轮廓。
		var point: Vector2=_points[index] # 当前角。
		draw_line(point,point.lerp(_points[(index+1)%4],0.22),tint,2,true)
		draw_line(point,point.lerp(_points[(index+3)%4],0.22),tint,2,true)
	if _art!=null:
		var edge: float=minf(bounds.size.x,bounds.size.y)*0.82 # 保持图标方形比例。
		draw_texture_rect(_art,Rect2(center-Vector2.ONE*edge*0.5,Vector2.ONE*edge),false,Color(1,1,1,0.68 if _allowed else 0.32))
	if not _allowed:
		draw_circle(center,13,tint,false,2,true)
		draw_line(center+Vector2(-9,9),center+Vector2(9,-9),tint,2,true)
