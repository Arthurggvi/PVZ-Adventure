## 每个房间只持有一份离线立面图集。入口保留真实墙体坐标及门洞区域。
extends Resource

@export var color_atlas: Texture2D
@export var paint_atlas: Texture2D
@export var entries: Dictionary

static func path_for(room: StringName) -> String:
	return "res://resources/home/cutaway/%s.res" % room