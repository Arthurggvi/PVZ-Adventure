## 源像素目录与脱落记录一一对应，重复事件不得释放同一个金属件。
extends Node2D
const ROOT="res://tests/adventure/joe_death_blast_preview/"
const Piece=preload(ROOT+"fragment.gd")
var catalog:Array
var released:Dictionary={}
var parts:Array[Piece]=[]
var rig:RefCounted
var floors:PackedFloat32Array
func bind(actor:RefCounted,game:MainGameManager)->void:
	rig=actor
	catalog=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"fracture_catalog.json")).pieces
	for row:int in range(game.board.extent.x):
		floors.append(game.board.row_cells(row)[0].get_spawn_global_position().y)
func release(group:int,centre:Vector2,axis:Vector2,amp:float)->void:
	var total:int=0
	for i:int in range(catalog.size()):
		if released.has(i):continue
		var row:Dictionary=catalog[i]
		if group!=-1 and int(row.group)!=group:continue
		var piece:=Piece.new();add_child(piece)
		if not piece.setup(row,rig,centre,axis,amp,float(i)+16.,floors):piece.queue_free();continue
		released[i]=true;parts.append(piece);total+=1
	print("JOE_BLAST_ARMOUR_RELEASE group=",group," count=",total," source_anchored=true")
func advance(delta:float)->void:
	for i:int in range(parts.size()-1,-1,-1):
		if not is_instance_valid(parts[i]):parts.remove_at(i)
		else:parts[i].advance(delta)
