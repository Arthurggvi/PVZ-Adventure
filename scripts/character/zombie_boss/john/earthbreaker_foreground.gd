## 蓄力电弧、落脚雷击、压力撕裂和碎片统一提交，避免逐粒子节点。
extends Node2D
## 共享三角形提交缓冲。
const Batch:=preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
## 背炉向脚部汇流的蓄力绘制器。
const Charge:=preload("res://scripts/character/zombie_boss/john/earthbreaker_charge.gd")
## 落脚冲击绘制器。
const Impact:=preload("res://scripts/character/zombie_boss/john/earthbreaker_impact.gd")
## 当前帧可清空的三角形缓冲。
var _batch:=Batch.new()
## 蓄力汇流绘制器实例。
var _charge:=Charge.new()
## 地面冲击绘制器实例。
var _impact:=Impact.new()
## 当前动作的物理时间，单位秒。
var _time:=-20.
## 已经形变并换算为世界坐标的身体锚点。
var _anchors:Dictionary={}
## 冲击起始帧锁定的世界接触位置。
var _foot:=Vector2.ZERO
## 原预览特效到实际角色尺度的换算。
var _unit:=1.3020833333

## 创建本节点独占的加法混合材质。
func _ready()->void:
	var mat:=CanvasItemMaterial.new();mat.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;material=mat # mat：本绘制节点独占的新建材质。

## 接收同一动作帧的锚点与接触点，供下一次绘制使用。
## [param t] 完整震击动作的物理时间，单位秒。
## [param points] 实际形变后的身体世界坐标锚点。
## [param foot] 落脚时锁定的世界接触点。
## [param unit] 预览像素到当前角色世界像素的换算比。
func advance(t:float,points:Dictionary,foot:Vector2,unit:float)->void:
	_time=t;_anchors=points;_foot=foot;_unit=unit;queue_redraw()

## 根据落脚时刻选择蓄力或冲击，并合并提交当前帧几何。
func _draw()->void:
	_batch.reset()
	if _anchors.is_empty():return
	if _time<8.4:_charge.emit(_batch,_time,_anchors,_unit)
	else:_impact.emit(_batch,_time,_foot)
	_batch.draw(self)
