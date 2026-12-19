## 保留原完整语义比较器，仅将离线与运行时生成的图集规范化为真实像素摘要。
extends "res://tests/adventure/furnace_appearance_compare.gd"

var _pixels: Dictionary[int, Dictionary] = {}

func _texture(texture: Texture2D) -> Dictionary:
	if texture is AtlasTexture:
		return {"atlas":_texture(texture.atlas) if texture.atlas != null else {},"region":texture.region,
			"margin":texture.margin,"filter_clip":texture.filter_clip,"size":texture.get_size()}
	if texture is ImageTexture:
		var identity: int = texture.get_instance_id()
		if not _pixels.has(identity):
			var image: Image = texture.get_image()
			var hash := HashingContext.new()
			hash.start(HashingContext.HASH_SHA256)
			hash.update(image.get_data())
			_pixels[identity] = {"image":hash.finish().hex_encode(),"format":image.get_format(),"size":image.get_size(),"mipmaps":image.has_mipmaps()}
		return _pixels[identity]
	return super._texture(texture)
