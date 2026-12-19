## 一张层画布汇集全部真实尾迹；组内同材质几何一次提交。
extends Node2D

const Batch = preload("res://scripts/fx/repeater/repeater_trail_batch.gd")
const Record = preload("res://scripts/fx/repeater/repeater_trail_record.gd")
const Geometry = preload("res://scripts/fx/repeater/repeater_trail_geometry.gd")
const Hades = preload("res://scripts/fx/repeater/repeater_hades_geometry.gd")

var records: Array[Record] = []
var batch := Batch.new()
var additive: bool = false
var _geometry := Geometry.new()
var _hades := Hades.new()

func _draw() -> void:
	batch.begin()
	for record: Record in records:
		batch.anchor(record.position,record.alpha())
		if record._kind == &"hades":
			if not additive:
				_hades.emit(record,batch)
		elif additive:
			_geometry.emit(record,batch,true)
		else:
			_geometry.emit(record,batch,false)
	batch.publish(self)
