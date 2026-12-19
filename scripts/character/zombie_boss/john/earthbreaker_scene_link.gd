## 借用既有熔炉透镜、钢板和镜头；不创建离屏目标，结束时恢复全部状态。
extends RefCounted

## 本场实际熔炉渲染器引用。
var _renderer:Node
## 本场实际镜头引用。
var _camera:Camera2D
## 借用的盘面、钢板和轨道材质。
var _mats:Array[ShaderMaterial]=[]
## 进入动作时保存的镜头缩放。
var _base_zoom:=Vector2.ONE
## 上一帧动作时间，用于越过事件点检测。
var _old_time:=-1.
## 是否绑定真实熔炉场景。
var _active:=false
## 压暗、汇流、喷发和二次脉冲的四通道控制值。
var controls:=Vector4.ZERO

## 仅绑定角色所属的真实熔炉与镜头，保存需要恢复的缩放。
## [param owner] 请求场景联动的约翰表现节点。
## [param game] 包含该角色的当前主战斗场景。
func setup(owner:Node2D,game:Node)->void:
	if not is_instance_valid(game) or not game.is_ancestor_of(owner):return
	_renderer=game.get_node_or_null("CanvasLayerBG/BoardArt")
	_camera=game.get_node_or_null("Camera2D") as Camera2D
	if is_instance_valid(_camera):_base_zoom=_camera.zoom
	if not is_instance_valid(_renderer) or not _renderer.has_method("set_john_visual"):return
	for key in ["_disk_material","_composite","_deposit_material"]: # key 为正式渲染器中需要借用的材质字段名。
		var mat:ShaderMaterial=_renderer.get(key) as ShaderMaterial # mat：从正式熔炉借用的已有材质引用，不是本动作新建材质。
		if mat!=null:_mats.append(mat)
	_active=true

## 计算压暗、向内注入、喷发和二次脉冲的四通道包络。
## [param t] 完整震击动作的物理时间，单位秒。
static func envelope(t:float)->Vector4:
	var a:=t-8.4 # a：相对落脚时刻的物理时间，单位秒。
	var dark:=smoothstep(7.4,8.25,t)*(1.-smoothstep(.025,.44,a)) # dark：落脚前压暗及接触后恢复的时间包络。
	var inject:=smoothstep(.23,.65,a)*(1.-smoothstep(.80,1.12,a)) # inject：地面光流向透镜汇入的短时强度。
	var burst:=smoothstep(.78,1.02,a)*exp(-maxf(0.,a-1.02)*1.18) # burst：黑洞主爆发及随后的衰减包络。
	var pulse:=bell(a,1.02,.115)+.36*bell(a,1.44,.22)+.16*bell(a,2.08,.27) # pulse：黑洞主爆发及两次后续曝光脉冲的合成强度。
	return Vector4(dark,inject,burst,pulse)

## 计算峰值为一的高斯时间脉冲。
## [param t] 当前采样时间，单位秒。
## [param center] 脉冲中心时刻，单位秒。
## [param width] 正值时间宽度，单位秒。
static func bell(t:float,center:float,width:float)->float:
	return exp(-pow((t-center)/width,2.))

## 写入借用的熔炉参数，并在越过事件点时触发双重镜头反馈。
## [param t] 完整震击动作的物理时间，单位秒。
func advance(t:float)->void:
	controls=envelope(t)
	if not _active:return
	for mat in _mats: # mat 为本帧需要同步震击参数的一份借用材质。
		mat.set_shader_parameter("earthbreaker_active",true)
		mat.set_shader_parameter("earthbreaker",controls)
		mat.set_shader_parameter("earthbreaker_age",t-8.4)
	if is_instance_valid(_camera):
		var a:=t-8.4 # a：相对落脚时刻的物理时间，单位秒。
		var zoom_gain:=1.+.035*smoothstep(6.5,7.95,t)-.035*smoothstep(0.,.38,a) # zoom_gain：蓄力末段推进和两次冲击的镜头缩放系数。
		zoom_gain+=.045*bell(a,.08,.12)+.035*bell(a,1.08,.23)
		_camera.zoom=_base_zoom*zoom_gain
		if _camera.has_method("shake_once"):
			if _old_time<8.4 and t>=8.4:_camera.call("shake_once",Vector2(20.,36.),.72,5.1)
			if _old_time<9.42 and t>=9.42:_camera.call("shake_once",Vector2(30.,18.),1.1,4.1)
	_old_time=t

## 打断、死亡与离场统一恢复材质和镜头，清除借用引用。
func stop()->void:
	for mat in _mats: # mat 为结束时需要恢复默认参数的一份借用材质。
		mat.set_shader_parameter("earthbreaker_active",false)
		mat.set_shader_parameter("earthbreaker",Vector4.ZERO)
		mat.set_shader_parameter("earthbreaker_age",-20.)
	if is_instance_valid(_camera):_camera.zoom=_base_zoom
	if _active and is_instance_valid(_renderer):
		var disk:SubViewport=_renderer.get("_disk") as SubViewport # disk：已有盘面视口引用，仅用于及时更新恢复后的状态。
		if is_instance_valid(disk):disk.render_target_update_mode=SubViewport.UPDATE_ONCE
	_mats.clear();_renderer=null;_camera=null;_active=false;controls=Vector4.ZERO
