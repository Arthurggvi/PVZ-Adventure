## 浮光的植物分件共用原生图集队列。正身和水中倒影读取同一套实时姿态。
extends RefCounted

## 按原纹理实例号借用切片。最后一株卸下时允许图集随角色释放。
var slices: Dictionary[int, WeakRef] = {}
## 原动画库和场景路径共同区分不同装扮。只借用仍有角色在播放的局部副本。
var libraries: Dictionary[String, WeakRef] = {}

## [param child] 首次进入种植容器、子节点开始播放前绑定分件。[param scheduler] 提供本场共享的上传额度。
func bind(child: Node, scheduler: ZombieUpdateScheduler) -> void:
	var plant := child as Plant000Base # 搬运已入场植物、重挂及模仿者不重绑动画。
	if plant==null or plant.is_node_ready() or plant.is_imitater_material or not is_instance_valid(scheduler):
		return
	# 转职着色器在角色就绪时才挂载，部分直接使用原图 UV 和资源路径判断破损阶段。
	if plant.plant_spawn_profile!=null and plant.plant_spawn_profile.promotion_tier()>0:
		return
	var art := plant.get_node_or_null(^"Body/BodyCorrect") # 只操作原画主体，不碰投射物、技能特效和状态文字。
	if art==null:
		return
	var parts := {} # 原纹理到待绑定节点，一批内同一张图只取一次。
	var images := {} # 原纹理到局部切片，供当前姿态和后续换帧共用。
	var waiting := {} # 仅新出现的分件需要实际上传。
	for sprite: Sprite2D in art.find_children("*","Sprite2D",true,false): # 节点、变换和显隐轨道保留。
		var source := sprite.texture as CompressedTexture2D # 局部渲染目标和已有切片不二次打包。
		if source==null or not source.resource_path.begins_with("res://assets/reanim/") \
				or sprite.region_enabled or sprite.hframes!=1 or sprite.vframes!=1 or sprite.material!=null or sprite.use_parent_material:
			continue
		if not parts.has(source):
			parts[source] = []
			var id := source.get_instance_id() # 同路径换过内容的资源也不能混用。
			var shared := slices[id].get_ref() as AtlasTexture if slices.has(id) else null # 上传前仍显示原图。
			if shared!=null:
				images[source] = shared
			else:
				waiting[source] = true
		parts[source].append(sprite)
	if waiting.size()>1 and scheduler.can_pack_sprites():
		var page := ZombieSpriteAtlas.new() # 共用原生边缘扩展、来源元数据和单张尺寸限制。
		page.prepare(waiting)
		if not page.textures.is_empty():
			for source: Texture2D in page.textures: # 超限或不兼容的图片保留原纹理。
				slices[source.get_instance_id()] = weakref(page.textures[source])
			images.merge(page.textures)
			scheduler.queue_atlas("stream/plant/%d"%page.get_instance_id(),page)
	if images.is_empty():
		return
	var targets := {} # 只让通过逐节点材质、分帧和来源检查的纹理轨接入切片。
	for source: Texture2D in images: # 暂未开始播放的首帧也用相同切片。
		for sprite: Sprite2D in parts[source]: # 装扮或受击机制仍可随时改写。
			targets[String(plant.get_path_to(sprite))+":texture"] = source.get_instance_id()
			sprite.texture = images[source]
	var player := plant.get_node_or_null(^"AnimationPlayer") as AnimationPlayer # 只替换根播放器上的原画纹理。
	if player==null or player.root_node!=^"..":
		return
	for group: StringName in player.get_animation_library_list(): # 不影响子动画、卡面或其他关卡。
		var source := player.get_animation_library(group) # 原库不能原地写。
		var key := "%s/%d/%d"%[plant.scene_file_path,source.get_instance_id(),targets.hash()] # 不把副本跨不同场景共用。
		var library := libraries[key].get_ref() as AnimationLibrary if libraries.has(key) else null # 只复用存活的库。
		if library==null:
			library = _remap(source,images,targets)
			libraries[key] = weakref(library)
		if library!=source:
			player.remove_animation_library(group)
			player.add_animation_library(group,library)

## 只为 [param source] 中 [param targets] 允许且引用 [param images] 的帧生成副本。姿态、方法和帧时序不变。
func _remap(source: AnimationLibrary, images: Dictionary, targets: Dictionary) -> AnimationLibrary:
	var result := AnimationLibrary.new() # 同一局内同装扮复用，绝不修改磁盘资源。
	var changed := false # 无匹配的库直接复用原版。
	for clip: StringName in source.get_animation_list(): # 每段只在首次匹配时复制。
		var animation := source.get_animation(clip) # 原始时间轴。
		var local: Animation # 只写已复制的帧。
		for track: int in animation.get_track_count(): # 方法、音频和变换帧不读不改。
			if animation.track_get_type(track)!=Animation.TYPE_VALUE:
				continue
			var path := animation.track_get_path(track) # 只处理角色本体的纹理帧。
			if path.get_subname_count()!=1 or path.get_subname(0)!=&"texture" or not targets.has(String(path)):
				continue
			for frame: int in animation.track_get_key_count(track): # 帧内临时换装和隐藏用的空图维持原样。
				var original: Variant = animation.track_get_key_value(track,frame) # 精确按引用匹配。
				if original is Texture2D and images.has(original):
					if local==null:
						local = animation.duplicate()
						changed = true
					local.track_set_key_value(track,frame,images[original])
		result.add_animation(clip,local if local!=null else animation)
	return result if changed else source
