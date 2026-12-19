## 卡面仅上传原插画改变的区域，公共纸版仍由正式纹理资源供给。
## 同一画窗保留原像素、透明合成与 mip，供实体卡和剥箔纸片共用。
extends RefCounted

## 纹理附带的原纸版归一化区域，未合成的纸版不具有该标记。
const REGION_META:=&"rift_portrait_region"

## 后台只持有独立 CPU 像素；主线程负责创建纹理资源。
class Bake:
	## 公共纸版的像素副本。
	var paper:Image
	## 目录插画的像素副本。
	var artwork:Image
	## 已完成的局部像素和原卡 UV 矩形。
	var result:Dictionary={}
	## 合成局部画窗，不触碰场景与 RenderingServer。
	func compose()->void:
		result=RiftPhysicalPortraitCompose.compose(paper,artwork)

## 独立 CPU 合成逻辑；与同步和后台路径共用。
class RiftPhysicalPortraitCompose:
	## [param base] 原纸版，[param pic] 插画。仅复制包含印画的区域，保留原分辨率。
	static func compose(base:Image,pic:Image)->Dictionary:
		if base==null or pic==null or pic.is_empty(): return {}
		if pic.is_compressed() and pic.decompress()!=OK: return {}
		pic.convert(Image.FORMAT_RGBA8)
		var used:=pic.get_used_rect() # 裁掉目录图的透明边，仍按原画窗位置居中。
		if not used.has_area(): return {}
		pic=pic.get_region(used)
		var factor:=minf(418.0/pic.get_width(),374.0/pic.get_height()) # 与原印版完全相同的像素尺寸。
		pic.resize(maxi(1,roundi(pic.get_width()*factor)),maxi(1,roundi(pic.get_height()*factor)),Image.INTERPOLATE_LANCZOS)
		if base.is_compressed() and base.decompress()!=OK: return {}
		base.clear_mipmaps()
		base.convert(Image.FORMAT_RGBA8)
		var dest:=Vector2i((600-pic.get_width())/2,365-pic.get_height()/2) # 原版画窗的中心。
		var start:=Vector2i(floori((dest.x-16)/16.0)*16,floori((dest.y-16)/16.0)*16) # 保留边缘余量并对齐 16 像素。
		var end:=Vector2i(ceili((dest.x+pic.get_width()+16)/16.0)*16,ceili((dest.y+pic.get_height()+16)/16.0)*16) # 包含整个插画和 mip 过渡区域。
		var area:=Rect2i(start,end-start).intersection(Rect2i(Vector2i.ZERO,base.get_size())) # 限于实际纸版范围。
		if not area.has_area(): return {}
		var patch:=base.get_region(area) # 只合成这块原始底纸，不再上传整张复制纸版。
		patch.blend_rect(pic,Rect2i(Vector2i.ZERO,pic.get_size()),dest-area.position)
		patch.generate_mipmaps()
		var uv:=Rect2(Vector2(area.position)/Vector2(base.get_size()),Vector2(area.size)/Vector2(base.get_size())) # 恢复原卡面的 UV 坐标。
		return {"image":patch,"region":Vector4(uv.position.x,uv.position.y,uv.size.x,uv.size.y)}

## [param stock] 公共原纸版，[param art] 目录插画。无图时直接复用纸版。
static func face(stock:Texture2D,art:Texture2D)->Texture2D:
	if stock==null or art==null: return stock
	return _upload(RiftPhysicalPortraitCompose.compose(stock.get_image(),art.get_image()),stock)

## [param stock] 公共原纸版，[param art] 目录插画，[param tree] 调用方场景树。
## 仅将完成的局部印版上传 GPU；合成仍在已有 WorkerThreadPool 上运行。
static func prepare(stock:Texture2D,art:Texture2D,tree:SceneTree)->Texture2D:
	if stock==null or art==null: return stock
	var bake:=Bake.new() # 合成作业只持有本次像素。
	bake.paper=stock.get_image()
	bake.artwork=art.get_image()
	var task:int=WorkerThreadPool.add_task(bake.compose,false,"Rift portrait patch") # 同步与后台使用同一算法。
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return _upload(bake.result,stock)

## [param result] 已完成的 CPU 局部印版，[param fallback] 原纸版。
static func _upload(result:Dictionary,fallback:Texture2D)->Texture2D:
	if result.is_empty(): return fallback
	var texture:=ImageTexture.create_from_image(result.image) # 仅分配实际画窗大小的 RGBA8 与 mip。
	texture.set_meta(REGION_META,result.region)
	return texture

## [param mat] 当前印刷材质，[param patch] 局部画窗或无插画的原纸版。
## 卡面与剥箔纸片共享同一组 shader 参数，不保留额外材质缓存。
static func bind_to(mat:ShaderMaterial,patch:Texture2D)->void:
	var active:bool=patch!=null and patch.has_meta(REGION_META) # 无图的纸版不占用第二个独立纹理。
	mat.set_shader_parameter("portrait_enabled",active)
	mat.set_shader_parameter("portrait_patch",patch if active else null)
	if active: mat.set_shader_parameter("portrait_region",patch.get_meta(REGION_META))
