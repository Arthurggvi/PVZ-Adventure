## 林溪水客的独立衣片、手部、道具和漂浮碎片。美术按三倍逻辑尺寸采样，每个部件绕自己的关节转动。
extends RefCounted

## 只随实际角色和漂落物加载，不加入全局目录。
const SHEET := preload("res://assets/adventure/zombies/sunlit_stream/parts.svg")
## 每个部件在矢量原稿中的裁切框和局部转轴，单位为原稿像素。
const CUTS := {
	&"flower_shirt": [Rect2(3,3,57,65), Vector2(0,0)],
	&"sailor": [Rect2(66,3,54,65), Vector2(0,0)],
	&"straw_cape": [Rect2(126,3,76,64), Vector2(9,1)],
	&"parasol": [Rect2(208,3,116,64), Vector2(58,31)],
	&"shirt": [Rect2(330,3,56,62), Vector2(0,0)],
	&"bare": [Rect2(3,74,52,62), Vector2(0,0)],
	&"net": [Rect2(61,74,62,60), Vector2(32,50)],
	&"basket": [Rect2(129,74,45,54), Vector2(19,24)],
	&"bottle": [Rect2(180,74,94,52), Vector2(47,26)],
	&"bamboo_hat": [Rect2(280,74,98,51), Vector2(48,39)],
	&"wader": [Rect2(3,142,27,49), Vector2(14,6)],
	&"sun_hat": [Rect2(36,142,94,47), Vector2(46,32)],
	&"tube": [Rect2(136,142,106,46), Vector2(53,24)],
	&"jar": [Rect2(248,142,36,46), Vector2(18,22)],
	&"tube_lip": [Rect2(290,142,106,46), Vector2(53,24)],
	&"shine": [Rect2(3,197,82,45), Vector2(41,22)],
	&"leaf": [Rect2(91,197,96,43), Vector2(48,22)],
	&"pad_lip": [Rect2(193,197,96,43), Vector2(48,22)],
	&"torn": [Rect2(295,197,55,41), Vector2(27,20)],
	&"cap": [Rect2(3,248,69,38), Vector2(33,28)],
	&"foot": [Rect2(78,248,33,37), Vector2(22,5)],
	&"arm": [Rect2(117,248,17,34), Vector2(8,6)],
	&"wrist": [Rect2(140,248,16,32), Vector2(8,6)],
	&"lash": [Rect2(162,248,17,32), Vector2(8,16)],
	&"trunks": [Rect2(185,248,45,32), Vector2(22,21)],
	&"bobber": [Rect2(236,248,15,31), Vector2(7,20)],
	&"cracks": [Rect2(257,248,32,30), Vector2(16,15)],
	&"hibiscus": [Rect2(295,248,27,29), Vector2(13,8)],
	&"linen": [Rect2(328,248,27,29), Vector2(13,8)],
	&"navy": [Rect2(361,248,27,29), Vector2(13,8)],
	&"thatch": [Rect2(3,292,27,29), Vector2(13,8)],
	&"letter": [Rect2(36,292,43,29), Vector2(21,14)],
	&"fishing_reel": [Rect2(85,292,28,27), Vector2(14,12)],
	&"paper": [Rect2(119,292,38,25), Vector2(19,12)],
	&"knee": [Rect2(163,292,37,25), Vector2(11,12)],
	&"cork": [Rect2(206,292,20,24), Vector2(10,12)],
	&"grip": [Rect2(232,292,21,23), Vector2(10,12)],
	&"fry": [Rect2(259,292,36,22), Vector2(17,11)],
	&"goggles": [Rect2(301,292,53,20), Vector2(26,11)],
	&"rolled": [Rect2(3,327,50,17), Vector2(25,9)],
	&"bamboo": [Rect2(59,327,126,15), Vector2(63,8)],
	&"bead": [Rect2(191,327,14,14), Vector2(7,7)],
}

## 按 [param key] 取出部件并交给 [param parent]，保留原生显示顺序与材质继承。
static func piece(parent: Node, key: StringName) -> Sprite2D:
	var image := Sprite2D.new() # 各自持有位姿，同一页原稿可合批。
	image.name = key
	var crop: Rect2 = CUTS[key][0] # 图集像素边缘有独立留白。
	image.texture = SHEET
	image.region_enabled = true
	image.region_rect = Rect2(crop.position*3.,crop.size*3.)
	image.centered = false
	image.offset = -Vector2(CUTS[key][1])*3.
	image.scale = Vector2.ONE/3.
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	parent.add_child(image)
	return image
