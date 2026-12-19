## 将导出器的压缩数值转换为Godot资源，保留正式导出依赖，不保留中间帧图。
extends SceneTree
## 原生数值运动资源类型。
const Pose:=preload("res://scripts/character/zombie_boss/john/inverse_pose_data.gd")
## 原画与轮廓资源类型。
const Art:=preload("res://scripts/character/zombie_boss/john/inverse_art_data.gd")
## 事件表用原生资源包装，避免非资源JSON在发行打包时遗漏。
const Events:=preload("res://scripts/character/zombie_boss/john/barrage_event_data.gd")
## 正式资源位置。
const ROOT:="res://assets/adventure/zombies/john/"
## 命令行给出本次导出目录，异常立即退出而不生成不完整资源。
func _initialize()->void:
	var folder:=OS.get_cmdline_user_args()[0] # 数值导出文件所在目录。
	for name:String in ["earthbreaker","barrage"]: # 两条完整且独立的动作轨。
		var file:=FileAccess.open(folder+"/"+name+".posebin",FileAccess.READ) # 当前动作的头信息及压缩坐标流。
		assert(file!=null)
		var length:=file.get_32() # JSON头字节数。
		var info:Dictionary=JSON.parse_string(file.get_buffer(length).get_string_from_utf8()) # 原画索引、网格尺寸、分层偏移与关节元信息。
		var pose:=Pose.new() # 保存前不依赖场景或游戏全局对象。
		pose.modes=PackedByteArray(info.modes);info.erase("modes")
		pose.anchors=PackedFloat32Array(info.anchors);info.erase("anchors")
		var packed:=file.get_buffer(file.get_length()-file.get_position()) # 导出器的原始DEFLATE数据。
		var raw:=packed.decompress(int(info.raw_size),FileAccess.COMPRESSION_DEFLATE) # 仅构建时展开，发行资源改用引擎原生快速解压格式。
		assert(raw.size()==int(info.raw_size))
		info.compression=FileAccess.COMPRESSION_ZSTD
		pose.metadata=info;pose.compressed=raw.compress(FileAccess.COMPRESSION_ZSTD)
		assert(ResourceSaver.save(pose,ROOT+name+"_pose.res")==OK)
		print("INVERSE_RESOURCE ",name," frames=",info.count," raw=",info.raw_size)
	for name:String in ["stand","earthbreaker_lift","earthbreaker_land","barrage_aim"]: # 现有原画及新增三张批准姿势。
		var file:=FileAccess.open(folder+"/"+name+".sdfbin",FileAccess.READ) # 当前原画的尺寸头和压缩轮廓距离场。
		assert(file!=null)
		var art:=Art.new() # 距离场与原图在同一租约释放。
		art.dimensions=Vector2i(file.get_32(),file.get_32())
		var raw_size:=file.get_32() # 原始轮廓字节数，用于完整性检查。
		art.compressed=file.get_buffer(file.get_length()-file.get_position())
		assert(raw_size==art.dimensions.x*art.dimensions.y)
		art.texture=load(ROOT+name+".webp")
		assert(art.texture!=null)
		assert(ResourceSaver.save(art,ROOT+name+"_shape.res")==OK)
	var events:=Events.new() # 精确565发与11次落雷的事件列表。
	events.schedule=JSON.parse_string(FileAccess.get_file_as_string(folder+"/barrage_schedule.json"))
	assert(ResourceSaver.save(events,ROOT+"barrage_schedule.res")==OK)
	quit(0)
