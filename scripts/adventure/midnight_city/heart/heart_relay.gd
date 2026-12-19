## 把现有环形新闻缓冲同时接进曲面屏、商业灯箱与旧式媒体墙。不复制战场或读回 GPU。
extends RefCounted

## 所有面板共用一次状态更新。恢复时保留本关原有广告图集和动画表。
var _sources: Array[Dictionary] = []
## 接管时把广告 UV 指到完整的直播纹理。
var _live_slots: ImageTexture
## 商业信号变更才切换贴图。
var _frame: Texture2D
## 复用本局街区与摄影机。
var _city: Node
## 同时发送天气、转场、二阶段色温。
var _street: ShaderMaterial
## 白幕位于演员下方，避免遮掉蓝色眼瞳及技能提示。
var _film: ShaderMaterial
## 防止常规广告刷新强行改写直播。
var _enabled := false
## 两套浮雕广告的原始开眼与闭眼图，退场后归还。
var _portraits:Array[Dictionary]=[]
## 复用角色棚原画，只在场内确实有全息媒介时创建一张返送纹理。
var _telecast:SubViewport
## 当前全息取景与扫描的局部材质。
var _projection:ShaderMaterial
## 只有真正实现夜间灯光响应的城市材质在此，车道不做整屏染色。
var _buildings:Array[ShaderMaterial]=[]
## 每种着色器只查询一次接口，重复的楼层实例使用同一判断。
var _surface_types:Dictionary={}
## 阶段在城市更新后保持到这一拍的着色。
var _alert:=0.
## 雨幕里的远景照明，与主场共享摄影机和视差。
var _search:MeshInstance3D


## [param world] 与关卡同寿命。
func setup(world: Node) -> void:
	_city = world
	_film = world.get("_film_material")
	_street = world.get("_drift").get("_surface")


## 在原城市的雾层里放置洁净的探空灯。车队经过后从屏外接续，桁架和近楼可以挡光。
func _install_sky() -> void:
	var build:=SurfaceTool.new() # 所有探空灯共用一次批次。
	build.begin(Mesh.PRIMITIVE_TRIANGLES)
	for group:int in 6: # 近处桥柱和后方的屋顶灯分成两组深度。
		for rank:int in 3: # 每组三个独立俯仰角。
			for layer:int in 7: # 分段以保留混合摄影机的透视和覆盖。
				for index:int in [0,1,2,2,1,3]: # 单片锥面两个三角形。
					build.set_uv(Vector2(float(index%2)*2.-1.,(layer+float(index>>1))/7.))
					build.add_vertex(Vector3(float(group*75+31),float(group%2),float(rank)))
	_search=MeshInstance3D.new()
	_search.name="BroadcastSky"
	_search.mesh=build.commit()
	_search.extra_cull_margin=480.
	_search.layers=2
	_search.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lens:=ShaderMaterial.new() # 深度测试沿用当前场景的混合投影。
	lens.shader=preload("sky_lights.gdshader")
	lens.render_priority=-11
	lens.set_shader_parameter(&"projection_data",_city.light_data_texture())
	_search.material_override=lens
	_city.get("_main_scene").add_child(_search)
	_buildings.append(lens)


## 接收主角实时影像 [param feed]。对 [param anchor] 指定的眼部像素跟焦，[param outfit]、[param alpha] 控制服装与实际出镜。
## [param levels] 是低中高频及瞬态，[param cue] 是主技能颜色和余辉；[param seconds] 用于对齐镜面和投影时基。
func play_ensemble(feed:Texture2D,anchor:Vector2,outfit:bool,alpha:float,levels:Vector4,cue:Vector4,seconds:float) -> void:
	for mat:ShaderMaterial in [_film,_street]: # 两种材质各自按空间响应相同的乐句。
		mat.set_shader_parameter(&"orchestra",levels)
		mat.set_shader_parameter(&"downbeat",cue)
	if _enabled:
		var route:float=_city.get("_drift").get("_meter") # 反射摄像机与主视角同一个街口。
		var moment:=Vector4(1.+seconds,_alert,levels.x*.57+levels.w*.43,cue.w) # 不改动材质中的晴天计时器。
		var overhead:=Vector4(cue.x,cue.y,cue.z,route) # 当前光谱和街区坐标。
		for surface:ShaderMaterial in _buildings: # 卫星转播与远楼同拍。
			surface.set_shader_parameter(&"press_current",moment)
			surface.set_shader_parameter(&"press_city",overhead)
	if not _enabled or _portraits.is_empty() or not is_instance_valid(feed):
		return
	if not is_instance_valid(_telecast):
		_telecast=SubViewport.new()
		_telecast.name="PressHologram"
		_telecast.size=Vector2i(352,572)
		_telecast.disable_3d=true
		_telecast.transparent_bg=true
		_telecast.gui_disable_input=true
		_telecast.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		_city.add_child(_telecast)
		var glass:=ColorRect.new() # 原来的两座浮雕沿用各自的表面法线和近远景遮挡。
		_projection=ShaderMaterial.new()
		_projection.shader=preload("city_rescan.gdshader")
		_projection.set_shader_parameter(&"stage_feed",feed)
		glass.material=_projection
		glass.mouse_filter=Control.MOUSE_FILTER_IGNORE
		glass.size=Vector2(_telecast.size)
		_telecast.add_child(glass)
		for item:Dictionary in _portraits: # 真实的表演动作已包含在影像里，不对原素材再叠眨眼。
			for key:StringName in [&"portrait_open",&"portrait_closed"]:
				item.mat.set_shader_parameter(key,_telecast.get_texture())
	_projection.set_shader_parameter(&"anchor",Vector4(anchor.x,anchor.y,float(outfit),alpha))
	_projection.set_shader_parameter(&"timecode",seconds)
	_projection.set_shader_parameter(&"cue",cue)
	_projection.set_shader_parameter(&"meter",levels)


## 枚举现有材质一次，捕获接管之前的单个画源和播放表。
func _connect_panels() -> void:
	_buildings.append(_street)
	_install_sky()
	for mat: ShaderMaterial in _city.get("_materials"): # 包括镜面和近景对应的材质。
		if not _surface_types.has(mat.shader):
			_surface_types[mat.shader]=false
			for spec:Dictionary in mat.shader.get_shader_uniform_list(): # 避免把新参数写到没有照明接口的楼层。
				if spec.name==&"press_current":
					_surface_types[mat.shader]=true
					break
		if _surface_types[mat.shader]:
			_buildings.append(mat)
		var portrait:=mat.get_shader_parameter(&"portrait_open") as Texture2D # 浮雕未使用商业广告图集，需单独切到直播。
		if portrait!=null:
			_portraits.append({"mat":mat,"open":portrait,"closed":mat.get_shader_parameter(&"portrait_closed")})
		var atlas := mat.get_shader_parameter(&"commercial_atlas") as Texture2D # 未装商业系统的场景也能使用曲面直播。
		var table := mat.get_shader_parameter(&"commercial_state") as ImageTexture # 每个实体一列。
		var old := mat.get_shader_parameter(&"screen_content") as Texture2D # 旧式新闻墙接口。
		# 对应的玻璃立面也要收到新闻，不能继续拿上一张广告的均色照亮街口。
		var facade:=mat.get_shader_parameter(&"news_content") as Texture2D if mat.get_shader_parameter(&"news_facade")==true else null
		if _city.get("_live_media").has(mat) or _city.get("_news_materials").has(mat):
			continue
		if old == null and facade == null and (atlas == null or table == null):
			continue
		var item := {"mat":mat,"facade":facade,"atlas":atlas,"table":table,"image":old,"live":mat.get_shader_parameter(&"live_feed")} # 独立保存原材质引用。
		_sources.append(item)
		if table != null and _live_slots == null:
			var stream := Image.create(table.get_width(),4,false,Image.FORMAT_RGBAF) # 只分配一次，四行沿用商业着色器协议。
			for col: int in stream.get_width(): # 统一转播，不继承商品滚动和切页。
				stream.set_pixel(col,0,Color(0,0,1,1))
				stream.set_pixel(col,1,Color(0,0,1,1))
				stream.set_pixel(col,2,Color(0,.91,1.78,0))
				stream.set_pixel(col,3,Color(0,0,0,1))
			_live_slots = ImageTexture.create_from_image(stream)
		if table != null:
			mat.set_shader_parameter(&"commercial_state",_live_slots)
		if old != null:
			mat.set_shader_parameter(&"live_feed",true)


## [param frame] 是已经完成的延时帧，绝不绑定当前写入目标。[param state] 传递雨量和演出状态。[param seconds] 是雾层的风场时钟。
func advance(frame: Texture2D, state: Vector4, seconds: float) -> void:
	_alert=state.z
	_film.set_shader_parameter(&"city_phase",state)
	_film.set_shader_parameter(&"air_seconds",seconds)
	_street.set_shader_parameter(&"city_phase",state)
	if state.y < .5 or frame == null:
		if _enabled:
			release()
		return
	if not _enabled:
		_enabled = true
		_connect_panels()
	if frame == _frame:
		return
	_frame = frame
	for item: Dictionary in _sources: # 曲面屏的常规直播纹理由街道控制器更新。
		var mat := item.mat as ShaderMaterial # 多屏共享同一帧。
		if item.facade != null:
			mat.set_shader_parameter(&"facade_live",true)
			mat.set_shader_parameter(&"news_content",frame)
			mat.set_shader_parameter(&"previous_news",frame)
		if item.table != null:
			mat.set_shader_parameter(&"commercial_atlas",frame)
		if item.image != null:
			mat.set_shader_parameter(&"screen_content",frame)
			mat.set_shader_parameter(&"previous_news",frame)


## 归还所有贴图引用，清空视口反馈链，允许继续下一轮战斗。
func release() -> void:
	for surface:ShaderMaterial in _buildings: # 去掉最后一次灯位残留。
		surface.set_shader_parameter(&"press_current",Vector4.ZERO)
		surface.set_shader_parameter(&"press_city",Vector4.ZERO)
	if is_instance_valid(_search):
		_search.queue_free()
	_search=null
	_buildings.clear()
	_surface_types.clear()
	for item:Dictionary in _portraits: # 先断开视口引用再销毁。
		item.mat.set_shader_parameter(&"portrait_open",item.open)
		item.mat.set_shader_parameter(&"portrait_closed",item.closed)
	_portraits.clear()
	if is_instance_valid(_telecast):
		_telecast.queue_free()
	_telecast=null
	_projection=null
	for mat:ShaderMaterial in [_film,_street]: # 从直播回到当前广告段。
		if is_instance_valid(mat):
			mat.set_shader_parameter(&"orchestra",Vector4.ZERO)
			mat.set_shader_parameter(&"downbeat",Vector4.ZERO)
	for item: Dictionary in _sources: # 还原仅限本局的材质。
		var mat := item.mat as ShaderMaterial # 关卡内共享，不能把旧帧带到下一局。
		if item.facade != null:
			mat.set_shader_parameter(&"facade_live",false)
			mat.set_shader_parameter(&"news_content",item.facade)
			mat.set_shader_parameter(&"previous_news",item.facade)
		if item.table != null:
			mat.set_shader_parameter(&"commercial_atlas",item.atlas)
			mat.set_shader_parameter(&"commercial_state",item.table)
		if item.image != null:
			mat.set_shader_parameter(&"screen_content",item.image)
			mat.set_shader_parameter(&"previous_news",item.image)
			mat.set_shader_parameter(&"live_feed",item.live)
	_sources.clear()
	_frame = null
	_enabled = false
