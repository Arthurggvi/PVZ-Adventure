## 实印层与纸芯材质。只在描述签名改变时合成覆膜之下的原画，细字另用实体表面文字。
extends RefCounted
class_name RiftPhysicalInk

## 视线驱动的局部覆膜，无时间参数。
const FINISH: Shader=preload("res://scripts/rift/ui/commerce/rift_physical_print.gdshader")
## 框、嵌釉和实体切边专用的受光材质。
const HARDWARE: Shader=preload("res://scripts/rift/ui/commerce/rift_physical_hardware.gdshader")
## 商店与铁匠的近看专用印版目录。
const HANDHELD: String="res://assets/rift/ui/commerce/v3/handheld/"
## 可共用的实体表面材质，按所有参数登记弱引用。
static var _hardware: Dictionary={}

## 对应雕版图集中十二种权威效果类别。
const MOTIFS:=["damage","speed","ice","fire","heal","defense","capacity","economy","link","death","control","special"]

## V3 颜料与遮罩资源分别存放，原画不能推导哪些像素受烫箔。
const V3:="res://assets/rift/ui/commerce/v3/"
## 低维同材质以弱引用复用，最后一个房间释放几何即可回收。
static var _solids:Dictionary={}
## 铭牌以固定像素生成字形，然后按模型实际字高缩放。
const LETTERING_PIXELS:int=64
## 在场铭牌共用字形与字体查找结果，最后一块铭牌释放时不再保留系统字库。
static var _plate_font:WeakRef
## 书页和传说铭牌按字重共用的字形资源，离开房间随使用处释放。
static var _folio_fonts: Dictionary={}
## 随游戏分发的可变字重宋体，包含实际附魔目录字形。
const FOLIO_FONT: String=HANDHELD+"rift_folio_serif.ttf"

## 局部画窗合成与卡面 UV 绑定的唯一实现。
const Portrait:=preload("rift_physical_portrait.gd")

## [param facts] 已确定的实物，[param sample] 是否只绘制固定小货格的可见外壳。
static func display_resources(facts:Dictionary,sample:bool=false)->PackedStringArray:
	var profile:=RiftFinishProfile.resolve(facts) # 档位选择与真正装订共用。
	var book: bool=facts.get("kind")=="book" # 书封用布，活动页用纸。
	var roles: PackedStringArray=["cover","book_back","endpaper"] if book else ["face","back"] # 完整物件可能翻转或展开。
	if sample: roles=["cover" if book else "face"]
	var paths: PackedStringArray=[HANDHELD+"motifs.png"] # 各印刷面共用的字图。
	if not sample and (book or profile.clipped_corners): paths.append(FOLIO_FONT) # 正式书封和传说铭带在摆上托面前完成字体准备。
	if not sample or not book: paths.append_array([_stock("paper","stock"),_stock("paper","normal")])
	if book: paths.append_array([_stock("cloth","stock"),_stock("cloth","normal")])
	for role: String in roles: # 只取本品阶可见面的印花与遮罩。
		paths.append(_ink_path(role,profile))
		paths.append(_mask_path(role,profile))
	if not sample and not book:
		for affix: Dictionary in facts.get("affixes",[]): # 镶片有自己的珐琅版。
			var inset:=RiftFinishProfile.resolve(affix) # 真实嵌片不借用主卡档位。
			paths.append(_ink_path("affix",inset))
			paths.append(_mask_path("affix",inset))
	return paths

## [param family] 布或纸，[param map] 纤维色板或法线。
static func _stock(family:String,map:String)->String:
	return V3+"materials/"+family+"_"+map+".png"

## [param role] 实际印面，[param profile] 同档工艺。普通空白分页没有外框档位。
static func _ink_path(role:String,profile:RiftFinishProfile)->String:
	if role in ["face","back","cover","book_back","endpaper"]:
		return HANDHELD+_plate_key(role,profile)+".webp"
	assert(role=="affix","Unregistered physical print role: "+role)
	return V3+"print/"+_plate_key(role,profile)+".webp"

## [param role] 实际印面，[param profile] 对应档位。此路径是压箔套准的权威资源。
static func _mask_path(role:String,profile:RiftFinishProfile)->String:
	if role in ["face","back","cover","book_back","endpaper"]:
		return HANDHELD+_plate_key(role,profile)+".png"
	assert(role=="affix","Unregistered physical mask role: "+role)
	return V3+"materials/"+_plate_key(role,profile)+".png"

## [param role] 印面名，[param profile] 当前工艺。所有印版与掩模共用键。
static func _plate_key(role:String,profile:RiftFinishProfile)->String:
	return role if role in ["page","endpaper"] else profile.plate+"_"+role

## [param key] 印刷面名，[param facts] 实际工艺和品质，[param texture] 已完成合版的卡正。
## [param page_side] 0 为素面，1 为右页，2 为左页；各页的文字朝真正翻开的一面。
static func print_mat(key:String,facts:Dictionary,texture:Texture2D=null,page_side:int=0)->ShaderMaterial:
	var mat:=ShaderMaterial.new() # 每件独立行程，原画和微表面纹理共享。
	var profile:=RiftFinishProfile.resolve(facts) # 档位由权威分数决定。
	var material:String="cloth" if key in ["cover","book_back"] else "paper" # 卡背保留纸纤维。
	mat.shader=FINISH
	mat.set_meta("plate_role","page_back" if key=="page" and page_side!=1 else key)
	mat.set_shader_parameter("stock_map",load(_stock(material,"stock")))
	mat.set_shader_parameter("micro_normal",load(_stock(material,"normal")))
	mat.set_shader_parameter("optional_foil",not bool(facts.get("optional_rendering_disabled",false)))
	mat.set_shader_parameter("cloth",material=="cloth")
	mat.set_shader_parameter("engraved",key in ["affix","cover"])
	mat.set_shader_parameter("transfer_page",key=="page")
	mat.set_shader_parameter("page_side",page_side)
	mat.set_shader_parameter("optical_plate",key in ["face","back"])
	mat.set_shader_parameter("optical_reverse",key=="back")
	if key=="face": Portrait.bind_to(mat,texture)
	mat.set_shader_parameter("motifs",load(HANDHELD+"motifs.png"))
	var box:=Vector4(.25,.22,.50,.48) # 词条小镶片的类别标。
	if key=="cover": box=Vector4(.366,.327,.268,.191)
	elif key=="page": box=Vector4(.386,.428,.228,.160) if page_side==2 else Vector4.ZERO
	mat.set_shader_parameter("motif_box",box)
	var inputs:=channels(key,facts,profile,null if key=="face" else texture) # 日常印面只绑定当前一版；转印开始时才提交目标版。
	for channel:String in inputs: # 当前有效的印花和独立工艺通道。
		mat.set_shader_parameter(channel,inputs[channel])
	return mat

## [param key] 面名，[param facts] 实际描述，[param profile] 工艺，[param texture] 外部合版；只读印花与遮罩。
static func channels(key:String,facts:Dictionary,profile:RiftFinishProfile,texture:Texture2D=null)->Dictionary:
	var source:Dictionary=facts.get("affixes",[{}])[0] if facts.get("kind")=="book" and not Array(facts.get("affixes",[])).is_empty() else facts # 书与嵌片印同一目录纹样。
	var symbol:int=MOTIFS.find(str(source.get("category","special"))) if key in ["cover","affix","page"] else -1 # 非词条物件无此印记。
	var pigment:Color=Color("51422e") if key=="page" else Color("ecd8aa") # 内页墨印与封面压印各自与底料形成对比。
	var result:Dictionary={"motif":symbol,"motif_ink":pigment,"blank":bool(facts.get("blank",false)),"grade":0. if key in ["page","endpaper"] else float(profile.tier),"trim":profile.trim,"rank":float(facts.get("quality",-1)),"divisions":float(facts.get("quality_count",0))} # 书页由当前纸料和版心在着色器内印制。
	if key!="page":
		result.ink=texture if texture else load(_ink_path(key,profile))
		result.finish_map=load(_mask_path(key,profile))
	return result

## [param mat] 当前材料，[param inputs] 已付结果的印版与材质参数，只预备目标，不直接完成替换。
static func target(mat:ShaderMaterial,inputs:Dictionary)->void:
	for channel:String in inputs: # 滚压时由行程从左向右显现。
		mat.set_shader_parameter("next_finish" if channel=="finish_map" else "next_"+channel,inputs[channel])

## [param mat] 已交接结果的材料。撤销转印阶段才需要的独立目标贴图。
static func release_target(mat:ShaderMaterial)->void:
	mat.set_shader_parameter("travel",-1.)
	mat.set_shader_parameter("contact_imprint",false)
	mat.set_shader_parameter("next_ink",null)
	mat.set_shader_parameter("next_finish",null)

## [param facts] 当前卡面资料。返回局部印版，缺图时返回原纸版。
static func face(facts:Dictionary)->Texture2D:
	return Portrait.face(face_stock(facts),facts.get("art"))

## [param facts] 当前真实商品，[param tree] 调用方场景树。异步合成局部印版。
static func prepare_face(facts:Dictionary,tree:SceneTree)->Texture2D:
	return await Portrait.prepare(face_stock(facts),facts.get("art"),tree)

## [param facts] 插画及实际纸版。身份不依赖价格、星级或实例 UID。
static func face_key(facts:Dictionary)->String:
	var art:Texture2D=facts.get("art") # 使用当前真实目录纹理的实例身份。
	return "%s|%s"%[_ink_path("face",RiftFinishProfile.resolve(facts)),art.get_instance_id() if art else 0]

## [param facts] 当前工艺。实体、局部画窗及剥箔材料共用未改动的整张纸版。
static func face_stock(facts:Dictionary)->Texture2D:
	return load(_ink_path("face",RiftFinishProfile.resolve(facts))) as Texture2D

## [param mat] 实际印刷材料，[param patch] 当前已合成画窗。剥箔也复用实体卡的局部图。
static func bind_portrait(mat:ShaderMaterial,patch:Texture2D)->void:
	Portrait.bind_to(mat,patch)

## [param color] 基色，[param metal] 金属度，[param rough] 粗糙度。
static func solid(color:Color,metal:float=0.0,rough:float=.73)->StandardMaterial3D:
	var key:String=color.to_html()+str(metal)+"/"+str(rough) # 边料只以组成属性共用，避免每角重复造材。
	if _solids.has(key):
		var cached:StandardMaterial3D=_solids[key].get_ref() # 最后一间房释放后自动失效。
		if cached: return cached
	var mat:=StandardMaterial3D.new() # 封边、金属嵌条或木质书板。
	mat.albedo_color=color
	mat.metallic=metal
	mat.roughness=rough
	_solids[key]=weakref(mat)
	return mat

## [param color] 基色，[param metal] 金属度，[param rough] 粗糙度，[param kind] 拉丝、搪釉或布皮。
## [param profile] 有实心层压截面时，指定卡坯的颜色和厚度。
static func hardware(color:Color,metal:float,rough:float,kind:int=0,profile:RiftFinishProfile=null)->ShaderMaterial:
	var key: Array=[color,metal,rough,kind,profile.get_instance_id() if profile else -1] # 同档边料与各铸件可共享实例。
	var cached:ShaderMaterial=_hardware[key].get_ref() if _hardware.has(key) else null # 不跨房间强持有渲染资源。
	if cached: return cached
	var mat:=ShaderMaterial.new() # 微表面采用坐标取样，拉丝随工件转动。
	mat.shader=HARDWARE
	mat.set_shader_parameter("tint",color)
	mat.set_shader_parameter("metalness",metal)
	mat.set_shader_parameter("roughness",rough)
	mat.set_shader_parameter("surface_kind",kind)
	if profile:
		mat.set_shader_parameter("edition",profile.tier)
		mat.set_shader_parameter("core",profile.edge if profile.tier<2 else profile.edge.lerp(profile.enamel,.48))
		mat.set_shader_parameter("liner",profile.polish)
		mat.set_shader_parameter("caliper",profile.caliper)
	_hardware[key]=weakref(mat)
	return mat

## 同一印刷字体可在安装模型前排好短标题。
static func lettering_font()->SystemFont:
	var font:SystemFont=_plate_font.get_ref() if _plate_font!=null else null # 系统选字和回退配置与所有铭牌相同。
	if font==null:
		font=SystemFont.new()
		font.font_names=PackedStringArray(["Noto Sans SC","Microsoft YaHei","Noto Sans CJK SC","sans-serif"])
		font.font_weight=550
		if ResourceLoader.exists("res://assets/fonts/方正少儿_GBK.ttf"):
			font.fallbacks=[load("res://assets/fonts/方正少儿_GBK.ttf") as Font]
		_plate_font=weakref(font)
	return font

## [param weight] 纸本印刷的可变字重。目录若新增字形，沿用已有中文回退链。
static func folio_font(weight:int) -> Font:
	var held:Font=_folio_fonts[weight].get_ref() if _folio_fonts.has(weight) else null # 对开书与卡面可以共用字形缓存。
	if held: return held
	var font:=FontVariation.new() # 字重由同一套宋体骨架变化，不另加载同形字库。
	font.base_font=load(FOLIO_FONT)
	font.variation_opentype={TextServerManager.get_primary_interface().name_to_tag("wght"):weight}
	font.fallbacks=[lettering_font()]
	_folio_fonts[weight]=weakref(font)
	return font

## [param parent] 印刷承载面，[param text] 文字，[param at] 基线中心，[param height] 字身高度，[param tint] 油墨颜色。
static func lettering(parent:Node3D,text:String,at:Vector3,height:float,tint:Color)->Label3D:
	var lab:=Label3D.new() # 关闭 billboard，文字绕真实印面翻转并接受深度遮挡。
	lab.font=lettering_font()
	lab.text=text
	lab.font_size=LETTERING_PIXELS
	lab.pixel_size=height/float(LETTERING_PIXELS)
	lab.outline_size=0
	lab.double_sided=false
	lab.shaded=false
	lab.modulate=tint
	lab.position=at
	lab.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	parent.add_child(lab)
	return lab
