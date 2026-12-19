## 回旋镖射手每转换一顶帽子，帽檐随原生花冠的逐帧位移、倾角和挤压。
extends RefCounted
class_name AdventureBloomerangPromotionArt

## 供卡面、图鉴和资源登记匹配的物种编号。
const PLANT_TYPE: int = 51
## 四顶位图帽子共用一张透明图集，零转无需加载。
const ATLAS_PATH: String = "res://assets/adventure/plants/bloomerang/promotion_hats.png"
## 复用每个实际绘制精灵下的配饰节点。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 动态换帧监听由独立事件驱动接管。
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
const HAT_POSE: StringName = &"BloomerangHatPose"
## 单一帽子层的节点名。换转时替换裁片，不叠戴。
const HAT_LAYER: StringName = &"BloomerangPromotionHat"
## 橘色鸭舌帽、湖蓝渔夫帽、酒红三角帽及白金飞行盔的图集裁片。
const REGIONS: Array[Rect2] = [
	Rect2(2, 2, 194, 112),
	Rect2(200, 2, 194, 112),
	Rect2(398, 2, 194, 112),
	Rect2(596, 2, 194, 112),
]


## 给 [param preview] 的静态小像穿戴 [param rank] 转帽子。返回是否找到并配置小像。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and _apply_to_art(preview.get_node_or_null(^"Bloomerang/Artwork") as Sprite2D, rank, false)


## 给 [param body] 穿戴 [param rank] 转帽子。零转移除帽子及其逐帧监听。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	return body != null and _apply_to_art(body.get_node_or_null(^"Art") as Sprite2D, rank)


## 给 [param art] 装配 [param rank] 转的裁片并立即对齐当前帧。缺少画格或纹理时返回 false。
static func _apply_to_art(art: Sprite2D, rank: int, animate: bool = true) -> bool:
	if art == null or rank < 0 or rank > REGIONS.size():
		return false
	var host: Node = art.get_parent() # 姿态驱动不挂在绘制精灵上。
	if rank == 0:
		Pose.remove(host, HAT_POSE)
		Binding.remove_layer(art, HAT_LAYER)
		return true
	var atlas := load(ATLAS_PATH) as Texture2D # 只在首个转职外观访问时导入资源缓存。
	if atlas == null:
		return false
	var hat: Sprite2D = Binding.ensure_layer(art, HAT_LAYER) # 换转时复用原子层和监听。
	hat.texture = atlas
	hat.centered = false
	hat.offset = Vector2.ZERO
	hat.region_enabled = true
	hat.region_filter_clip_enabled = true
	hat.region_rect = REGIONS[rank - 1]
	hat.use_parent_material = true
	if not animate:
		Pose.remove(host, HAT_POSE)
	Pose.bind(host if animate else null, HAT_POSE, _sync_pose.bind(art), [art.frame_changed])
	return true


## [param art] 跳到新画格后更新帽子姿态，使帽檐留在冠部，不盖住下方旋转的花瓣。
static func _sync_pose(art: Sprite2D) -> void:
	var hat := art.get_node_or_null(^"BloomerangPromotionHat") as Sprite2D # 只更新本绑定创建的精灵。
	if hat == null or art.frame >= HAT_POSES.size():
		return
	var pose: Transform2D = HAT_POSES[art.frame] # 由原画冠部的同一组特征校准。
	pose.origin += art.get_rect().position
	hat.transform = pose


## 原图 9×13 顺序下各画格的帽子变换。原点相对单个画格的左上角。
## 两个基向量已包含双倍分辨率图集到原画的缩放，保留甩镖时的水平拉伸及纵向挤压。
const HAT_POSES: Array[Transform2D] = [
	# 待机 0–51。
	Transform2D(Vector2(0.5, 0.0), Vector2(0.0, 0.5), Vector2(58.0, -20.0)),
	Transform2D(Vector2(0.5004, -0.0167), Vector2(0.0175, 0.5017), Vector2(54.0636, -18.5004)),
	Transform2D(Vector2(0.4994, -0.0344), Vector2(0.0333, 0.4966), Vector2(50.3529, -16.1752)),
	Transform2D(Vector2(0.5019, -0.0491), Vector2(0.0488, 0.4942), Vector2(46.3089, -14.4598)),
	Transform2D(Vector2(0.5001, -0.0669), Vector2(0.0649, 0.4921), Vector2(42.6756, -12.2458)),
	Transform2D(Vector2(0.5, -0.084), Vector2(0.0875, 0.4883), Vector2(38.0193, -10.0975)),
	Transform2D(Vector2(0.4948, -0.1027), Vector2(0.094, 0.4838), Vector2(35.4581, -7.6393)),
	Transform2D(Vector2(0.4962, -0.1168), Vector2(0.1199, 0.4775), Vector2(30.598, -5.3642)),
	Transform2D(Vector2(0.4912, -0.136), Vector2(0.134, 0.4743), Vector2(27.4288, -2.8721)),
	Transform2D(Vector2(0.4886, -0.1506), Vector2(0.1509, 0.4689), Vector2(23.9088, -0.673)),
	Transform2D(Vector2(0.4842, -0.1667), Vector2(0.1649, 0.4655), Vector2(20.9278, 1.5504)),
	Transform2D(Vector2(0.4796, -0.1804), Vector2(0.1768, 0.4613), Vector2(18.4752, 3.5747)),
	Transform2D(Vector2(0.4765, -0.1919), Vector2(0.1862, 0.4559), Vector2(16.2269, 5.5469)),
	Transform2D(Vector2(0.4731, -0.2017), Vector2(0.1975, 0.451), Vector2(14.0528, 7.2277)),
	Transform2D(Vector2(0.4704, -0.2106), Vector2(0.2043, 0.4463), Vector2(12.6438, 8.7481)),
	Transform2D(Vector2(0.468, -0.2154), Vector2(0.2072, 0.4456), Vector2(11.8669, 9.4655)),
	Transform2D(Vector2(0.4672, -0.2186), Vector2(0.2124, 0.4438), Vector2(10.9214, 10.0212)),
	Transform2D(Vector2(0.4671, -0.2214), Vector2(0.2163, 0.4437), Vector2(10.208, 10.4694)),
	Transform2D(Vector2(0.4664, -0.219), Vector2(0.2103, 0.4424), Vector2(11.0027, 10.2864)),
	Transform2D(Vector2(0.4681, -0.2165), Vector2(0.2116, 0.4425), Vector2(11.1697, 9.9472)),
	Transform2D(Vector2(0.4707, -0.2097), Vector2(0.204, 0.4462), Vector2(12.559, 8.7565)),
	Transform2D(Vector2(0.473, -0.2023), Vector2(0.1968, 0.4491), Vector2(14.0057, 7.5549)),
	Transform2D(Vector2(0.4762, -0.1925), Vector2(0.1888, 0.4554), Vector2(15.8986, 5.7454)),
	Transform2D(Vector2(0.4806, -0.1799), Vector2(0.177, 0.4587), Vector2(18.2511, 3.9217)),
	Transform2D(Vector2(0.4838, -0.1657), Vector2(0.1626, 0.4669), Vector2(21.2355, 1.4425)),
	Transform2D(Vector2(0.4883, -0.1487), Vector2(0.148, 0.4717), Vector2(24.3331, -1.0455)),
	Transform2D(Vector2(0.4912, -0.1319), Vector2(0.1285, 0.4756), Vector2(28.3113, -3.3478)),
	Transform2D(Vector2(0.4931, -0.1153), Vector2(0.1103, 0.4801), Vector2(32.1555, -5.6848)),
	Transform2D(Vector2(0.4974, -0.0967), Vector2(0.0981, 0.4867), Vector2(35.3948, -8.4751)),
	Transform2D(Vector2(0.4993, -0.0768), Vector2(0.0743, 0.4882), Vector2(40.1691, -10.7702)),
	Transform2D(Vector2(0.4999, -0.0614), Vector2(0.0577, 0.4934), Vector2(44.2099, -12.9537)),
	Transform2D(Vector2(0.4992, -0.0395), Vector2(0.0353, 0.4912), Vector2(49.1239, -15.119)),
	Transform2D(Vector2(0.5014, -0.0208), Vector2(0.0206, 0.4976), Vector2(52.8959, -17.6295)),
	Transform2D(Vector2(0.5015, -0.0035), Vector2(0.0034, 0.496), Vector2(56.9214, -19.2549)),
	Transform2D(Vector2(0.4989, 0.0137), Vector2(-0.0074, 0.5009), Vector2(60.4946, -21.4599)),
	Transform2D(Vector2(0.4952, 0.0276), Vector2(-0.0331, 0.4924), Vector2(65.47, -22.0104)),
	Transform2D(Vector2(0.497, 0.0408), Vector2(-0.0382, 0.4994), Vector2(67.5989, -23.9672)),
	Transform2D(Vector2(0.4931, 0.0524), Vector2(-0.0531, 0.4983), Vector2(70.927, -25.0243)),
	Transform2D(Vector2(0.492, 0.0601), Vector2(-0.0642, 0.4948), Vector2(73.3399, -25.3065)),
	Transform2D(Vector2(0.4902, 0.066), Vector2(-0.0666, 0.4942), Vector2(74.726, -25.8553)),
	Transform2D(Vector2(0.4893, 0.072), Vector2(-0.075, 0.4899), Vector2(76.2525, -25.9588)),
	Transform2D(Vector2(0.49, 0.0738), Vector2(-0.0765, 0.4931), Vector2(76.6803, -26.5643)),
	Transform2D(Vector2(0.49, 0.0738), Vector2(-0.0765, 0.4931), Vector2(76.6803, -26.5643)),
	Transform2D(Vector2(0.4889, 0.0735), Vector2(-0.0742, 0.4917), Vector2(76.4564, -26.3328)),
	Transform2D(Vector2(0.4906, 0.0698), Vector2(-0.0702, 0.4928), Vector2(75.407, -26.2012)),
	Transform2D(Vector2(0.4897, 0.0642), Vector2(-0.0685, 0.4916), Vector2(74.7294, -25.525)),
	Transform2D(Vector2(0.492, 0.0593), Vector2(-0.0598, 0.4957), Vector2(72.6993, -25.4456)),
	Transform2D(Vector2(0.4929, 0.0503), Vector2(-0.0498, 0.4965), Vector2(70.4384, -24.7212)),
	Transform2D(Vector2(0.496, 0.0393), Vector2(-0.0406, 0.4971), Vector2(67.78, -23.6672)),
	Transform2D(Vector2(0.498, 0.0268), Vector2(-0.0244, 0.4974), Vector2(64.2724, -22.5298)),
	Transform2D(Vector2(0.5001, 0.0141), Vector2(-0.0079, 0.4987), Vector2(60.6554, -21.3701)),
	Transform2D(Vector2(0.5, 0.0), Vector2(0.0, 0.5), Vector2(58.0, -20.0)),
	# 起手、甩镖和回弹 52–91。
	Transform2D(Vector2(0.4905, -0.0654), Vector2(0.0633, 0.4954), Vector2(46.5901, -13.9559)),
	Transform2D(Vector2(0.4973, -0.0569), Vector2(0.0537, 0.487), Vector2(48.0765, -12.2987)),
	Transform2D(Vector2(0.5213, -0.027), Vector2(0.0369, 0.4687), Vector2(51.0824, -8.2986)),
	Transform2D(Vector2(0.5509, 0.034), Vector2(-0.0073, 0.4295), Vector2(58.6582, -1.764)),
	Transform2D(Vector2(0.5365, 0.0458), Vector2(0.0047, 0.4317), Vector2(52.0487, -8.0698)),
	Transform2D(Vector2(0.5207, 0.057), Vector2(-0.0013, 0.4339), Vector2(48.2709, -13.6239)),
	Transform2D(Vector2(0.5074, 0.0649), Vector2(-0.0013, 0.4322), Vector2(44.6975, -17.7478)),
	Transform2D(Vector2(0.4976, 0.0709), Vector2(-0.0075, 0.435), Vector2(42.4061, -21.4288)),
	Transform2D(Vector2(0.4898, 0.0789), Vector2(-0.0099, 0.435), Vector2(40.4743, -24.3701)),
	Transform2D(Vector2(0.4896, 0.0773), Vector2(-0.0111, 0.4315), Vector2(39.9224, -24.0911)),
	Transform2D(Vector2(0.4894, 0.0765), Vector2(-0.0048, 0.4352), Vector2(38.7574, -24.5657)),
	Transform2D(Vector2(0.4902, 0.0762), Vector2(-0.0041, 0.4369), Vector2(37.9797, -24.9244)),
	Transform2D(Vector2(0.4903, 0.0966), Vector2(-0.0014, 0.4095), Vector2(37.4347, -24.7473)),
	Transform2D(Vector2(0.4895, 0.0883), Vector2(-0.0148, 0.4188), Vector2(38.1124, -25.0251)),
	Transform2D(Vector2(0.4941, 0.0909), Vector2(0.0127, 0.4387), Vector2(34.1233, -27.5624)),
	Transform2D(Vector2(0.5432, -0.0509), Vector2(0.1642, 0.4284), Vector2(14.973, 5.6185)),
	Transform2D(Vector2(0.5571, -0.1057), Vector2(0.0928, 0.3864), Vector2(68.2576, 5.4448)),
	Transform2D(Vector2(0.5617, -0.1241), Vector2(0.0829, 0.3782), Vector2(84.5332, 4.7066)),
	Transform2D(Vector2(0.5657, -0.1322), Vector2(0.0731, 0.37), Vector2(82.9574, 10.3731)),
	Transform2D(Vector2(0.5619, -0.13), Vector2(0.074, 0.369), Vector2(82.6042, 10.1967)),
	Transform2D(Vector2(0.5598, -0.1246), Vector2(0.0774, 0.3743), Vector2(80.9016, 9.057)),
	Transform2D(Vector2(0.5475, -0.1191), Vector2(0.0745, 0.3793), Vector2(79.6185, 7.6747)),
	Transform2D(Vector2(0.5355, -0.1091), Vector2(0.0681, 0.3915), Vector2(77.7203, 5.27)),
	Transform2D(Vector2(0.5206, -0.0961), Vector2(0.071, 0.4052), Vector2(73.9753, 2.2486)),
	Transform2D(Vector2(0.5004, -0.0794), Vector2(0.0622, 0.4177), Vector2(71.053, -1.1702)),
	Transform2D(Vector2(0.4955, -0.0786), Vector2(0.056, 0.4358), Vector2(65.7428, -3.9949)),
	Transform2D(Vector2(0.4959, -0.0735), Vector2(0.0678, 0.457), Vector2(58.233, -7.6125)),
	Transform2D(Vector2(0.4943, -0.0699), Vector2(0.0739, 0.4774), Vector2(51.4505, -10.9776)),
	Transform2D(Vector2(0.4929, -0.0694), Vector2(0.066, 0.4747), Vector2(46.1631, -11.426)),
	Transform2D(Vector2(0.494, -0.069), Vector2(0.0689, 0.4738), Vector2(45.793, -11.384)),
	Transform2D(Vector2(0.4924, -0.0695), Vector2(0.0645, 0.4734), Vector2(46.3572, -11.3077)),
	Transform2D(Vector2(0.4923, -0.0695), Vector2(0.0646, 0.4734), Vector2(46.356, -11.307)),
	Transform2D(Vector2(0.4923, -0.0695), Vector2(0.0646, 0.4734), Vector2(46.3558, -11.3068)),
	Transform2D(Vector2(0.4923, -0.0695), Vector2(0.0646, 0.4734), Vector2(46.3559, -11.3069)),
	Transform2D(Vector2(0.4923, -0.0695), Vector2(0.0646, 0.4734), Vector2(46.3559, -11.3069)),
	Transform2D(Vector2(0.4924, -0.0695), Vector2(0.0646, 0.4734), Vector2(46.3564, -11.3074)),
	Transform2D(Vector2(0.4929, -0.0694), Vector2(0.066, 0.4747), Vector2(46.1671, -11.4258)),
	Transform2D(Vector2(0.4929, -0.0694), Vector2(0.066, 0.4747), Vector2(46.165, -11.4257)),
	Transform2D(Vector2(0.4938, -0.0691), Vector2(0.0692, 0.4738), Vector2(45.7773, -11.381)),
	Transform2D(Vector2(0.4938, -0.0691), Vector2(0.0692, 0.4738), Vector2(45.7773, -11.3808)),
	# 接镖 92–116。
	Transform2D(Vector2(0.4905, -0.0654), Vector2(0.0633, 0.4954), Vector2(46.5901, -13.9559)),
	Transform2D(Vector2(0.4939, -0.0433), Vector2(0.0415, 0.4993), Vector2(56.6862, -16.4309)),
	Transform2D(Vector2(0.4925, -0.0179), Vector2(0.0075, 0.4976), Vector2(68.5359, -18.6985)),
	Transform2D(Vector2(0.4875, -0.0698), Vector2(0.0841, 0.4967), Vector2(30.0241, -11.6163)),
	Transform2D(Vector2(0.4731, -0.1241), Vector2(0.1546, 0.4809), Vector2(-6.8752, -2.3801)),
	Transform2D(Vector2(0.4743, -0.1235), Vector2(0.1553, 0.4803), Vector2(15.6643, -8.7107)),
	Transform2D(Vector2(0.4455, -0.208), Vector2(0.2328, 0.4533), Vector2(7.586, 7.2817)),
	Transform2D(Vector2(0.443, -0.2056), Vector2(0.193, 0.462), Vector2(13.9365, 5.9469)),
	Transform2D(Vector2(0.4705, -0.1637), Vector2(0.1645, 0.437), Vector2(20.1666, 3.1804)),
	Transform2D(Vector2(0.4774, -0.1298), Vector2(0.1283, 0.4808), Vector2(33.7128, -5.1513)),
	Transform2D(Vector2(0.476, -0.1317), Vector2(0.1249, 0.4829), Vector2(47.7299, -8.4652)),
	Transform2D(Vector2(0.5033, -0.0648), Vector2(0.0642, 0.4824), Vector2(47.6612, -11.6438)),
	Transform2D(Vector2(0.5123, -0.065), Vector2(0.0679, 0.4758), Vector2(42.8438, -10.1483)),
	Transform2D(Vector2(0.518, -0.0643), Vector2(0.066, 0.4697), Vector2(39.8492, -9.0948)),
	Transform2D(Vector2(0.5225, -0.0633), Vector2(0.0673, 0.4651), Vector2(37.7737, -8.3721)),
	Transform2D(Vector2(0.5255, -0.0628), Vector2(0.0732, 0.4672), Vector2(36.3666, -8.5025)),
	Transform2D(Vector2(0.5231, -0.0627), Vector2(0.067, 0.4657), Vector2(37.4613, -8.456)),
	Transform2D(Vector2(0.5191, -0.064), Vector2(0.0666, 0.4685), Vector2(38.5639, -9.0295)),
	Transform2D(Vector2(0.514, -0.064), Vector2(0.0739, 0.476), Vector2(39.544, -10.387)),
	Transform2D(Vector2(0.5017, -0.0653), Vector2(0.067, 0.4831), Vector2(42.9895, -11.7284)),
	Transform2D(Vector2(0.5044, -0.0639), Vector2(0.065, 0.4813), Vector2(45.4948, -12.5826)),
	Transform2D(Vector2(0.5044, -0.0638), Vector2(0.065, 0.4813), Vector2(45.4963, -12.5797)),
	Transform2D(Vector2(0.5044, -0.0643), Vector2(0.0646, 0.4822), Vector2(45.5277, -12.611)),
	Transform2D(Vector2(0.5044, -0.0643), Vector2(0.0646, 0.4822), Vector2(45.5315, -12.6113)),
	Transform2D(Vector2(0.5044, -0.0643), Vector2(0.0646, 0.4822), Vector2(45.5315, -12.6114)),
]
