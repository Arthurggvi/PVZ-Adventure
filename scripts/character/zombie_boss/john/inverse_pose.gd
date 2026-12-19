## 固定微型逆UV缓冲播放器。仅当前动作CPU轨与最多两张原画驻留，不创建视口。
extends ColorRect
## 动作与原画资源类型。
const PoseData := preload("res://scripts/character/zombie_boss/john/inverse_pose_data.gd")
## 统一受光和轮廓过渡着色器。
const SHADER := preload("res://shaders/character/john/inverse_pose.gdshader")
## 按需资源目录，不在Autoload预加载。
const ROOT := "res://assets/adventure/zombies/john/"
## 当前帧的真实关节位置，供粒子、受光和脚底接触共用。
var anchors: Dictionary = {}
## 当前轨的轻量元信息；解压完成后不继续持有压缩数据副本。
var _data: Resource
## 当前动作已准备资源租约，原画切换仅读取现有资源和轮廓纹理。
var _bank: RefCounted
## 一次解压的CPU坐标字节。
var _raw := PackedByteArray()
## 可复用的RGBA半浮点CPU图像，仅承载两套逆UV。
var _map_image: Image
## 可复用的R8或RG8数值图；分层轨第二通道存目标轮廓距离。
var _mix_image: Image
## 原地更新的双源逆UV纹理，尺寸不随技能帧增长。
var _maps: ImageTexture
## 固定尺寸的GPU交接权重与可选分层轮廓纹理。
var _mix: ImageTexture
## 动作开始时实际待机姿态的残差，避免切到标准站姿再起手。
var _entry: ImageTexture
## 当前最多两个源的原画资源及对应资源租约。
var _arts: Array = [null,null]
## 与当前双源原画对应的R8轮廓距离纹理。
var _distances: Array = [null,null]
## 当前源编号，重复帧不重新加载。
var _sources := Vector2i(-1,-1)
## 固定逆UV采样网格的列、行数。
var _dim := Vector2i.ZERO
## 兼容原单层轨的每帧CPU跨度；可变分层轨使用元信息偏移表。
var _stride := 0
## 固定GPU容量的最大层数；过载交接独立绘制躯干及两臂的上臂、前臂、整掌。
var _layers := 1
## 数值图每格通道数，旧轨为1，分层轨为2。
var _channels := 1
## 上次已上传帧索引，负值表示尚未采样。
var _index := -1

## [param action] 选择数值轨；[param previous_pose] 捕获真实待机，[param bank] 已完成本招读取与解压。
func begin(action: StringName, previous_pose: Node2D, bank: RefCounted) -> void:
	release()
	assert(bank != null)
	_bank = bank
	var path: String = ROOT+String(action)+"_pose.res" # 当前动作原始数值轨的资源键。
	var packed:Resource=_bank.resource(path) # 已解压组中的轻量元信息，不持有压缩轨副本。
	assert(packed!=null)
	_data=PoseData.new();_data.metadata=packed.metadata;_data.modes=packed.modes;_data.anchors=packed.anchors
	var info:Dictionary=_data.metadata # 轨道格式及源原画列表。
	_dim=Vector2i(int(info.columns),int(info.rows))
	_layers=int(info.get("layers",1));_channels=int(info.get("mix_channels",1))
	_stride=_dim.x*_dim.y*(8+_channels)
	_raw=_bank.bytes(path)
	assert(_raw.size()==int(info.raw_size) and _layers in [1,3,7] and _channels in [1,2])
	position=Vector2(info.origin[0],info.origin[1]);size=Vector2(info["size"][0],info["size"][1])
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	var mat:=ShaderMaterial.new() # 单一受光材质，结束时解除全部图像引用。
	mat.shader=SHADER;material=mat;mat.set_shader_parameter("grid_size",Vector2(_dim))
	mat.set_shader_parameter("pose_origin",position)
	mat.set_shader_parameter("layer_count",float(_layers))
	_map_image=Image.create(_dim.x,_dim.y*_layers,false,Image.FORMAT_RGBAH)
	_mix_image=Image.create(_dim.x,_dim.y*_layers,false,Image.FORMAT_RG8 if _channels==2 else Image.FORMAT_R8)
	_maps=ImageTexture.create_from_image(_map_image);_mix=ImageTexture.create_from_image(_mix_image)
	mat.set_shader_parameter("coordinates",_maps);mat.set_shader_parameter("handover",_mix)
	_capture(previous_pose);sample(0.);show()

## [param previous] 的真实网格残差只在起手最初0.6秒衰减，不拖慢后续蓄力。
func _capture(previous: Node2D) -> void:
	var values:=PackedVector2Array() # 规则采样位置上的待机逆位移。
	values.resize(_dim.x*_dim.y)
	var width:=1218./1292.*550. # 原站姿宽度，维持原始比例。
	for y:int in range(_dim.y): # 当前网格行。
		for x:int in range(_dim.x): # 当前网格列。
			var point:=position+Vector2(float(x)/(_dim.x-1),float(y)/(_dim.y-1))*size # 未变形位置。
			var uv:=(point+Vector2(width*.5,550.))/Vector2(width,550.) # 原站姿UV。
			var displacement:=Vector2.ZERO # 原画之外不延伸角色残差。
			if Rect2(Vector2.ZERO,Vector2.ONE).has_point(uv):
				displacement=previous.anchor(uv)-point
			values[y*_dim.x+x]=displacement/size
	_entry=ImageTexture.create_from_image(Image.create_from_data(_dim.x,_dim.y,false,Image.FORMAT_RGF,values.to_byte_array()))
	material.set_shader_parameter("entry_delta",_entry)

## [param time] 为动作秒数；重复采样不更新GPU缓冲，实际锚点与图像使用同一帧。
func sample(time: float) -> void:
	if _data==null:return
	material.set_shader_parameter("entry_weight",1.-smoothstep(0.,.6,time))
	var info:Dictionary=_data.metadata # 当前轨道头。
	var frame:=clampi(roundi(time*float(info.fps)),0,int(info.count)-1) # 有界帧索引。
	if frame==_index:return
	_index=frame
	var count:=int(info.frame_layers[frame]) if info.has("frame_layers") else 1 # 仅起手和收势保存机械分层，主发射仍是一层。
	var offset:=int(info.frame_offsets[frame]) if info.has("frame_offsets") else frame*_stride # 本帧CPU数值起点。
	var maps_end:=offset+_dim.x*_dim.y*8*count # 所有层坐标与权重的分界。
	var maps_bytes:=_raw.slice(offset,maps_end) # 当前帧的坐标数据，不保留过期帧副本。
	var mix_bytes:=_raw.slice(maps_end,offset+_stride*count) # 当前帧的交接及目标轮廓数值。
	maps_bytes.resize(_dim.x*_dim.y*8*_layers);mix_bytes.resize(_dim.x*_dim.y*_channels*_layers)
	_map_image.set_data(_dim.x,_dim.y*_layers,false,Image.FORMAT_RGBAH,maps_bytes)
	_mix_image.set_data(_dim.x,_dim.y*_layers,false,Image.FORMAT_RG8 if _channels==2 else Image.FORMAT_R8,mix_bytes)
	_maps.update(_map_image);_mix.update(_mix_image)
	material.set_shader_parameter("active_layers",count)
	material.set_shader_parameter("layer_masks",count>1)
	var source:=Vector2i(_data.modes[frame*2],_data.modes[frame*2+1]) # 双源选择。
	if source!=_sources:_select_art(source)
	var names:Array=info.names # 预览中的解剖关节名。
	for i:int in range(names.size()): # 当前锚点的二浮点位置。
		var base:=frame*names.size()*2+i*2 # 当前锚点在连续浮点坐标中的起始偏移。
		anchors[names[i]]=Vector2(_data.anchors[base],_data.anchors[base+1])

## [param source] 最多持有两个源，单源时复用同一颜色与轮廓纹理。
func _select_art(source: Vector2i) -> void:
	var old_sources:=_sources # 复用上一帧仍需要的纹理。
	var old_arts:=_arts.duplicate();var old_distances:=_distances.duplicate() # old_arts与old_distances临时保留上一源的原画和轮廓以便重用。
	_sources=source
	for side:int in range(2): # 两套UV分别选取其原始美术。
		var number:=source[side] # 原画索引。
		var cached:=0 if old_sources.x==number else (1 if old_sources.y==number else -1) # 上一源槽位，-1表示本次读取已准备组。
		if side==1 and source.y==source.x:
			_arts[side]=_arts[0];_distances[side]=_distances[0]
		elif cached>=0:
			_arts[side]=old_arts[cached];_distances[side]=old_distances[cached]
		else:
			var path: String = ROOT+String(_data.metadata.arts[number])+"_shape.res" # 两个原画槽共享同一资源键。
			_arts[side]=_bank.resource(path)
			_distances[side]=_bank.distance(path)
			assert(_arts[side] != null and _distances[side] != null)
		var suffix:="a" if side==0 else "b" # 对应的着色器采样槽。
		material.set_shader_parameter("source_"+suffix,_arts[side].texture)
		material.set_shader_parameter("distance_"+suffix,_distances[side])
	material.set_shader_parameter("dual_source",source.x!=source.y)

## 清除全部动作/原画/数据纹理引用；固定节点在下一次演出重用。
func release() -> void:
	hide();material=null;_data=null;_raw=PackedByteArray();anchors.clear()
	_arts=[null,null];_distances=[null,null];_sources=Vector2i(-1,-1);_index=-1
	_map_image=null;_mix_image=null;_maps=null;_mix=null;_entry=null;_bank=null

