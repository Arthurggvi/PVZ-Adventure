## 家园家具藏品。由 tools/home/export_collection.py 从模型和配置生成。
extends RefCounted

## 按陈列序列保存稳定物品身份与真实米制尺寸。
const ASSETS := {
	&"crt_tv": {"name": "老式显像管电视", "category": &"furniture", "size": Vector2(0.8, 0.569), "height": 0.539, "group": "电子设备", "video": "coast", "tabletop": true, "screen": Vector2(0.49, 0.35), "motion": [
		["MotionCrtChannel", "rz", -58.0, 0.54, "open"],
		["MotionCrtFineTuning", "rz", 24.0, 0.38, "swing", 0.07]
	]},
	&"retro_computer": {"name": "复古电脑", "category": &"furniture", "size": Vector2(0.614, 0.678), "height": 0.555, "group": "电子设备", "video": "computer", "tabletop": true, "screen": Vector2(0.4, 0.28), "motion": [
		["MotionFloppyEject", "z", -0.005, 0.2, "press"],
		["MotionRetroKeyA", "y", -0.007, 0.19, "press", 0.11],
		["MotionRetroKeyB", "y", -0.006, 0.2, "press", 0.23],
		["MotionComputerSpace", "y", -0.006, 0.24, "press", 0.38]
	]},
	&"dual_monitor_pc": {"name": "双屏电脑", "category": &"furniture", "size": Vector2(1.319, 0.491), "height": 0.496, "group": "电子设备", "video": "computer", "tabletop": true, "screen": Vector2(0.472, 0.2655), "motion": [
		["MotionDualKeyA", "y", -0.006, 0.16, "press"],
		["MotionDualKeyB", "y", -0.007, 0.17, "press", 0.082],
		["MotionDualKeyC", "y", -0.006, 0.16, "press", 0.18],
		["MotionComputerSpace", "y", -0.005, 0.2, "press", 0.27],
		["MotionTowerFan0", "rz", 360.0, 0.56, "loop"],
		["MotionTowerFan1", "rz", 360.0, 0.48, "loop", 0.09]
	]},
	&"arcade_cabinet": {"name": "街机", "category": &"furniture", "size": Vector2(0.725, 0.775), "height": 1.704, "group": "电子设备", "video": "arcade", "screen": Vector2(0.478, 0.344), "motion": [
		["MotionArcadeStick", "rx", 17.0, 0.38, "swing"],
		["MotionArcadeStick", "rz", -23.0, 0.35, "swing", 0.1],
		["MotionArcadeButton0", "y", -0.013, 0.2, "press", 0.095],
		["MotionArcadeButton1", "y", -0.012, 0.18, "press", 0.2],
		["MotionArcadeButton2", "y", -0.011, 0.18, "press", 0.285],
		["MotionArcadeButton3", "y", -0.01, 0.19, "press", 0.37]
	]},
	&"handheld_console": {"name": "掌上游戏机", "category": &"furniture", "size": Vector2(0.459, 0.254), "height": 0.264, "group": "电子设备", "video": "arcade", "tabletop": true, "screen": Vector2(0.202, 0.126), "motion": [
		["MotionHandheldPad", "rx", 18.0, 0.28, "press"],
		["MotionHandheldPad", "ry", -15.0, 0.21, "press", 0.15],
		["MotionHandheldButton0", "z", -0.012, 0.22, "press", 0.24],
		["MotionHandheldButton1", "z", -0.011, 0.2, "press", 0.345]
	]},
	&"stereo": {"name": "音响", "category": &"furniture", "size": Vector2(0.914, 0.351), "height": 0.342, "group": "电子设备", "sound": "stereo", "tabletop": true, "motion": [
		["MotionStereoPlay", "z", -0.008, 0.21, "press"],
		["MotionStereoVolume", "rz", -41.0, 0.46, "open", 0.07],
		["MotionTapeReel0", "rz", 360.0, 0.95, "loop"],
		["MotionTapeReel1", "rz", 360.0, 1.11, "loop", 0.18],
		["MotionStereoLeft", "z", 0.0025, 0.24, "idle"],
		["MotionStereoRight", "z", 0.0025, 0.24, "idle", 0.062]
	]},
	&"gramophone": {"name": "留声机", "category": &"furniture", "size": Vector2(0.65, 0.537), "height": 0.758, "group": "电子设备", "sound": "gramophone", "tabletop": true, "motion": [
		["MotionWindingCrank", "rx", 360.0, 0.69, "spin"],
		["MotionTonearm", "ry", -14.0, 0.83, "open", 0.24],
		["MotionTonearm", "rx", 5.5, 0.83, "open", 0.24],
		["MotionRecordPlatter", "ry", 360.0, 0.768, "loop"]
	]},
	&"projector": {"name": "投影仪", "category": &"furniture", "size": Vector2(0.491, 0.439), "height": 0.264, "group": "电子设备", "video": "coast", "tabletop": true, "screen": Vector2(1.52, 0.855), "motion": [
		["MotionProjectorSwitch", "y", -0.008, 0.21, "press"],
		["MotionProjectorFocus", "z", -0.014, 0.72, "open", 0.11]
	]},
	&"floor_speaker": {"name": "落地音箱", "category": &"furniture", "size": Vector2(0.345, 0.415), "height": 1.094, "group": "电子设备", "sound": "floor_speaker", "motion": [
		["MotionBassCone", "z", 0.0065, 0.26, "idle"],
		["MotionMidCone", "z", 0.0042, 0.22, "idle", 0.054]
	]},
	&"grand_piano": {"name": "三角钢琴", "category": &"furniture", "size": Vector2(1.512, 1.788), "height": 1.721, "group": "乐器", "sound": "grand_piano", "motion": [
		["MotionWhiteKey16", "rx", 4.3, 0.34, "press", 0.0],
		["MotionWhiteKey20", "rx", 4.3, 0.34, "press", 0.045],
		["MotionWhiteKey22", "rx", 4.3, 0.34, "press", 0.112],
		["MotionWhiteKey25", "rx", 4.3, 0.34, "press", 0.179],
		["MotionWhiteKey27", "rx", 4.3, 0.34, "press", 0.246],
		["MotionPianoDamper", "rx", 7.5, 1.2, "open"]
	]},
	&"upright_piano": {"name": "立式钢琴", "category": &"furniture", "size": Vector2(1.525, 0.772), "height": 1.275, "group": "乐器", "sound": "upright_piano", "motion": [
		["MotionWhiteKey16", "rx", 4.8, 0.21, "press", 0.0],
		["MotionWhiteKey20", "rx", 4.8, 0.21, "press", 0.045],
		["MotionWhiteKey22", "rx", 4.8, 0.21, "press", 0.112],
		["MotionWhiteKey25", "rx", 4.8, 0.21, "press", 0.179],
		["MotionWhiteKey27", "rx", 4.8, 0.21, "press", 0.246],
		["MotionPianoDamper", "rx", 8.3, 0.62, "open", 0.15]
	]},
	&"acoustic_guitar": {"name": "木吉他", "category": &"furniture", "size": Vector2(0.382, 0.249), "height": 1.046, "group": "乐器", "sound": "acoustic_guitar", "motion": [
		["MotionString1Bridge", "rz", 2.0, 0.37, "swing", 0.0],
		["MotionString1Nut", "rz", -1.0303030303030305, 0.37, "swing", 0.0],
		["MotionString2Bridge", "rz", 2.0, 0.37, "swing", 0.022],
		["MotionString2Nut", "rz", -1.0303030303030305, 0.37, "swing", 0.022],
		["MotionString3Bridge", "rz", 2.0, 0.37, "swing", 0.068],
		["MotionString3Nut", "rz", -1.0303030303030305, 0.37, "swing", 0.068],
		["MotionString4Bridge", "rz", 2.0, 0.37, "swing", 0.114],
		["MotionString4Nut", "rz", -1.0303030303030305, 0.37, "swing", 0.114],
		["MotionString5Bridge", "rz", 2.0, 0.37, "swing", 0.16],
		["MotionString5Nut", "rz", -1.0303030303030305, 0.37, "swing", 0.16]
	]},
	&"electric_guitar": {"name": "电吉他", "category": &"furniture", "size": Vector2(0.39, 0.23), "height": 0.996, "group": "乐器", "sound": "electric_guitar", "motion": [
		["MotionString0Bridge", "rz", 2.3, 0.29, "swing", 0.0],
		["MotionString0Nut", "rz", -1.184848484848485, 0.29, "swing", 0.0],
		["MotionString1Bridge", "rz", 2.3, 0.29, "swing", 0.221],
		["MotionString1Nut", "rz", -1.184848484848485, 0.29, "swing", 0.221],
		["MotionString2Bridge", "rz", 2.3, 0.29, "swing", 0.461],
		["MotionString2Nut", "rz", -1.184848484848485, 0.29, "swing", 0.461],
		["MotionString3Bridge", "rz", 2.3, 0.29, "swing", 0.701],
		["MotionString3Nut", "rz", -1.184848484848485, 0.29, "swing", 0.701],
		["MotionGuitarVolume", "rz", 31.0, 0.39, "open", 0.04]
	]},
	&"violin": {"name": "小提琴", "category": &"furniture", "size": Vector2(0.32, 0.198), "height": 0.794, "group": "乐器", "sound": "violin", "motion": [
		["MotionViolinBow", "rz", 80.0, 1.22, "open"],
		["MotionViolinBow", "x", -0.151, 1.22, "open"],
		["MotionViolinBow", "z", 0.039, 1.22, "open"],
		["MotionViolinBow", "y", -0.021, 1.22, "open"]
	]},
	&"drum_kit": {"name": "架子鼓", "category": &"furniture", "size": Vector2(1.546, 0.938), "height": 1.149, "group": "乐器", "sound": "drum_kit", "motion": [
		["MotionKickPedal", "rx", 8.8, 0.19, "press"],
		["MotionKickHead", "z", -0.009, 0.19, "press"],
		["MotionDrumStick1", "rx", 68.0, 0.32, "press", 0.15],
		["MotionDrumStick1", "ry", -123.0, 0.32, "press", 0.15],
		["MotionHiHat", "y", -0.013, 0.19, "press", 0.18],
		["MotionDrumStick0", "rx", 32.0, 0.31, "open", 0.06],
		["MotionSnareHead", "y", -0.009, 0.16, "press", 0.34],
		["MotionHighTom", "y", -0.011, 0.18, "press", 0.575],
		["MotionMiddleTom", "y", -0.006, 0.19, "press", 0.595],
		["MotionFloorTom", "y", -0.004, 0.2, "press", 0.624],
		["MotionCrash", "rx", 5.0, 0.56, "swing", 0.21],
		["MotionRide", "rz", -4.5, 0.52, "swing", 0.61],
		["MotionKickPedal", "rx", 8.8, 0.19, "press", 0.804],
		["MotionKickHead", "z", -0.009, 0.19, "press", 0.804]
	]},
	&"electronic_keyboard": {"name": "电子琴", "category": &"furniture", "size": Vector2(1.217, 0.461), "height": 0.884, "group": "乐器", "sound": "electronic_keyboard", "motion": [
		["MotionWhiteKey11", "rx", 3.7, 0.18, "press", 0.0],
		["MotionWhiteKey15", "rx", 3.7, 0.18, "press", 0.206],
		["MotionWhiteKey18", "rx", 3.7, 0.18, "press", 0.446],
		["MotionWhiteKey16", "rx", 3.7, 0.18, "press", 0.686],
		["MotionPitchBend", "rx", 17.0, 0.41, "open", 0.72]
	]},
	&"accordion": {"name": "手风琴", "category": &"furniture", "size": Vector2(0.541, 0.36), "height": 0.37, "group": "乐器", "sound": "accordion", "tabletop": true, "motion": [
		["MotionAccordionBellows", "sx", 0.23983739837398374, 1.09, "open"],
		["MotionAccordionTreble", "x", -0.0295, 1.09, "open"],
		["MotionAccordionBass", "x", 0.0295, 1.09, "open"],
		["MotionAccordionBassKey", "x", 0.0295, 1.09, "open"],
		["MotionAccordionBassKey", "z", -0.011, 0.29, "press", 0.02],
		["MotionAccordionKey5", "x", -0.0295, 1.09, "open"],
		["MotionAccordionKey8", "x", -0.0295, 1.09, "open"],
		["MotionAccordionKey12", "x", -0.0295, 1.09, "open"],
		["MotionAccordionKey5", "z", -0.008, 0.2, "press", 0.04],
		["MotionAccordionKey8", "z", -0.008, 0.2, "press", 0.07],
		["MotionAccordionKey12", "z", -0.008, 0.2, "press", 0.1]
	]},
	&"floor_lounger": {"name": "懒人沙发", "category": &"furniture", "size": Vector2(1.034, 1.077), "height": 0.843, "group": "沙发与座椅", "motion": [
		["MotionLoungeSeat", "sy", -0.16, 0.48, "press"]
	]},
	&"hanging_egg_chair": {"name": "吊篮椅", "category": &"furniture", "size": Vector2(1.125, 1.154), "height": 2.045, "group": "沙发与座椅", "motion": [
		["MotionEggBasket", "rx", -6.0, 1.72, "swing"]
	]},
	&"rocking_chair": {"name": "摇椅", "category": &"furniture", "size": Vector2(0.653, 1.06), "height": 1.124, "group": "沙发与座椅", "motion": [
		["MotionRockingFrame", "rx", 5.0, 1.58, "swing"]
	]},
	&"bean_bag_chair": {"name": "豆袋椅", "category": &"furniture", "size": Vector2(0.958, 0.918), "height": 0.777, "group": "沙发与座椅", "motion": [
		["MotionBeanBag", "sy", -0.085, 0.61, "press"]
	]},
	&"leather_swivel_chair": {"name": "皮质转椅", "category": &"furniture", "size": Vector2(0.71, 0.679), "height": 1.026, "group": "沙发与座椅", "motion": [
		["MotionLeatherSeat", "ry", 12.0, 1.05, "swing"],
		["MotionLeatherSeat", "y", -0.013, 0.46, "press"]
	]},
	&"tatami_seat": {"name": "榻榻米", "category": &"furniture", "size": Vector2(1.296, 0.898), "height": 0.247, "group": "沙发与座椅", "motion": [
		["MotionTatamiCenter", "sy", -0.12, 0.43, "press"]
	]},
	&"gaming_chair": {"name": "电竞椅", "category": &"furniture", "size": Vector2(0.754, 0.698), "height": 1.415, "group": "沙发与座椅", "motion": [
		["MotionGamingSeat", "ry", -15.0, 0.91, "swing"],
		["MotionGamingSeat", "y", -0.016, 0.39, "press"]
	]},
	&"window_bench": {"name": "窗边长椅", "category": &"furniture", "size": Vector2(1.466, 0.514), "height": 0.726, "group": "沙发与座椅", "top_height": 0.532, "top": Rect2(-0.24, -0.15, 0.48, 0.31), "motion": [
		["MotionWindowLeftPillow", "rx", -7.0, 0.72, "swing"],
		["MotionWindowRightPillow", "rx", -5.0, 0.78, "swing"]
	]},
	&"plush_floor_cushion": {"name": "毛绒坐垫", "category": &"furniture", "size": Vector2(0.738, 0.625), "height": 0.166, "group": "沙发与座椅", "motion": [
		["MotionPlushPad", "sy", -0.19, 0.52, "press"]
	]},
	&"solid_wood_bookcase": {"name": "实木书架", "category": &"furniture", "size": Vector2(1.052, 0.448), "height": 1.785, "group": "桌柜", "motion": [
		["MotionBookSpine", "z", 0.038, 0.69, "open"]
	]},
	&"glass_display_cabinet": {"name": "玻璃展示柜", "category": &"furniture", "size": Vector2(0.856, 0.503), "height": 1.618, "group": "桌柜", "motion": [
		["MotionDisplayLeft", "ry", -6.5, 0.76, "open"],
		["MotionDisplayRight", "ry", 6.5, 0.79, "open", 0.072]
	]},
	&"record_cabinet": {"name": "唱片柜", "category": &"furniture", "size": Vector2(1.138, 0.48), "height": 0.807, "group": "桌柜", "motion": [
		["MotionVinyl", "ry", 360.0, 1.72, "spin"]
	]},
	&"antique_cupboard": {"name": "古董橱柜", "category": &"furniture", "size": Vector2(1.026, 0.544), "height": 1.784, "group": "桌柜", "motion": [
		["MotionCupboardLeft", "ry", -6.0, 0.91, "open"],
		["MotionCupboardRight", "ry", 6.0, 0.98, "open"]
	]},
	&"steel_locker": {"name": "铁皮储物柜", "category": &"furniture", "size": Vector2(0.71, 0.54), "height": 1.654, "group": "桌柜", "motion": [
		["MotionLockerLeft", "ry", -6.0, 0.55, "open"],
		["MotionLockerRight", "ry", 5.0, 0.66, "open"]
	]},
	&"floating_shelf": {"name": "悬浮置物架", "category": &"furniture", "size": Vector2(1.149, 0.3), "height": 0.482, "group": "桌柜", "mount": &"wall"},
	&"vanity_desk": {"name": "梳妆台", "category": &"furniture", "size": Vector2(1.13, 0.592), "height": 1.575, "group": "桌柜", "top_height": 0.737, "top": Rect2(-0.392, -0.115, 0.784, 0.32), "motion": [
		["MotionVanityUpper", "z", 0.037, 0.66, "open"],
		["MotionVanityLower", "z", 0.024, 0.68, "open", 0.07]
	]},
	&"home_bar_counter": {"name": "吧台", "category": &"furniture", "size": Vector2(1.51, 0.761), "height": 1.072, "group": "桌柜", "top_height": 1.072, "top": Rect2(-0.7, -0.31, 1.4, 0.62)},
	&"bed_end_storage_bench": {"name": "床尾储物凳", "category": &"furniture", "size": Vector2(1.202, 0.527), "height": 0.586, "group": "桌柜", "top_height": 0.586, "top": Rect2(-0.405, -0.173, 0.81, 0.317), "motion": [
		["MotionBenchLeftLatch", "rx", -8.0, 0.62, "swing"],
		["MotionBenchRightLatch", "rx", -6.0, 0.75, "swing"]
	]},
	&"clawfoot_bathtub": {"name": "猫脚浴缸", "category": &"furniture", "size": Vector2(1.663, 0.789), "height": 0.819, "group": "卫浴", "motion": [
		["MotionBathTapLeft", "y", -0.015, 0.43, "press"],
		["MotionBathTapRight", "y", -0.01, 0.51, "press"]
	]},
	&"wooden_bath_barrel": {"name": "圆形木质浴桶", "category": &"furniture", "size": Vector2(1.033, 0.999), "height": 0.698, "group": "卫浴"},
	&"glass_shower": {"name": "玻璃淋浴间", "category": &"furniture", "size": Vector2(0.972, 0.99), "height": 2, "group": "卫浴", "motion": [
		["MotionShowerSlider", "x", 0.094, 0.76, "open"]
	]},
	&"whirlpool_bathtub": {"name": "按摩浴缸", "category": &"furniture", "size": Vector2(1.702, 1.067), "height": 0.825, "group": "卫浴", "motion": [
		["MotionTubControls", "y", -0.011, 0.45, "press"]
	]},
	&"washing_machine": {"name": "洗衣机", "category": &"furniture", "size": Vector2(0.628, 0.688), "height": 0.853, "group": "卫浴", "top_height": 0.846, "top": Rect2(-0.265, -0.298, 0.53, 0.425), "motion": [
		["MotionWasherDoor", "ry", -5.0, 0.79, "open"]
	]},
	&"freestanding_towel_rack": {"name": "毛巾架", "category": &"furniture", "size": Vector2(0.673, 0.438), "height": 1.087, "group": "卫浴", "motion": [
		["MotionTowelUpper", "rx", -7.0, 1.11, "swing"],
		["MotionTowelLower", "rx", 8.0, 0.97, "swing"]
	]},
	&"rubber_duck": {"name": "小黄鸭", "category": &"furniture", "size": Vector2(0.226, 0.339), "height": 0.24, "group": "卫浴", "tabletop": true, "motion": [
		["MotionRubberDuck", "sy", -0.16, 0.43, "press"]
	]},
	&"laundry_basket": {"name": "脏衣篮", "category": &"furniture", "size": Vector2(0.568, 0.384), "height": 0.494, "group": "卫浴", "motion": [
		["MotionLaundryLeft", "rz", -8.0, 0.73, "swing"],
		["MotionLaundryRight", "rz", 8.0, 0.82, "swing"]
	]},
	&"retro_refrigerator": {"name": "复古冰箱", "category": &"furniture", "size": Vector2(0.674, 0.759), "height": 1.635, "group": "厨房", "motion": [
		["MotionFreezerDoor", "ry", -4.0, 0.72, "open"],
		["MotionFridgeDoor", "ry", -4.5, 0.8, "open", 0.105]
	]},
	&"espresso_machine": {"name": "咖啡机", "category": &"furniture", "size": Vector2(0.388, 0.34), "height": 0.393, "group": "厨房", "tabletop": true, "motion": [
		["MotionPortafilter", "ry", -13.0, 0.67, "open"],
		["MotionSteamWand", "rx", -10.0, 0.71, "open", 0.124]
	]},
	&"toaster": {"name": "吐司机", "category": &"furniture", "size": Vector2(0.437, 0.255), "height": 0.27, "group": "厨房", "tabletop": true, "motion": [
		["MotionToastSlice", "y", 0.067, 0.42, "press", 0.097],
		["MotionToasterLever", "y", -0.044, 0.32, "press"]
	]},
	&"bread_basket": {"name": "面包篮", "category": &"furniture", "size": Vector2(0.453, 0.318), "height": 0.2, "group": "厨房", "tabletop": true, "motion": [
		["MotionBasketLoaf", "sy", -0.13, 0.46, "press"]
	]},
	&"wine_cabinet": {"name": "酒柜", "category": &"furniture", "size": Vector2(0.776, 0.514), "height": 1.142, "group": "厨房", "motion": [
		["MotionWineLeft", "ry", -7.0, 0.74, "open"],
		["MotionWineRight", "ry", 7.0, 0.83, "open"]
	]},
	&"microwave_oven": {"name": "微波炉", "category": &"furniture", "size": Vector2(0.492, 0.391), "height": 0.304, "group": "厨房", "tabletop": true, "motion": [
		["MotionMicrowaveDoor", "ry", -6.5, 0.71, "open"]
	]},
	&"ice_cream_machine": {"name": "冰淇淋机", "category": &"furniture", "size": Vector2(0.346, 0.344), "height": 0.403, "group": "厨房", "tabletop": true, "motion": [
		["MotionIceCreamLever", "rx", 18.0, 0.65, "open"]
	]},
	&"hanging_cookware_rack": {"name": "挂式厨具架", "category": &"furniture", "size": Vector2(0.898, 0.218), "height": 0.478, "group": "厨房", "mount": &"wall", "motion": [
		["MotionSpatula", "rz", 6.0, 1.02, "swing"],
		["MotionLadle", "rz", -7.0, 1.18, "swing"],
		["MotionWhisk", "rz", 5.0, 0.91, "swing"]
	]},
	&"copper_kettle": {"name": "铜制水壶", "category": &"furniture", "size": Vector2(0.485, 0.292), "height": 0.381, "group": "厨房", "tabletop": true, "motion": [
		["MotionKettleLid", "y", 0.023, 0.61, "open"]
	]},
	&"catalog_glass_pendant": {"name": "玻璃挂灯", "category": &"light", "size": Vector2(0.408, 0.408), "height": 0.667, "group": "灯具", "mount": &"ceiling", "light_energy": 0.33, "light": Color(1, 0.79, 0.5), "motion": [
		["MotionPendant", "rx", 1.3, 5.4, "idle"],
		["MotionPendant", "rz", 1.9, 5.4, "idle", 1.3]
	]},
	&"catalog_vintage_chandelier": {"name": "复古吊灯", "category": &"light", "size": Vector2(0.749, 0.663), "height": 0.725, "group": "灯具", "mount": &"ceiling", "light_energy": 0.43, "light": Color(1, 0.74, 0.44), "motion": [
		["MotionPendant", "rx", 0.8, 6.9, "idle"],
		["MotionPendant", "rz", 1.15, 6.9, "idle", 1.6]
	]},
	&"catalog_crystal_chandelier": {"name": "水晶吊灯", "category": &"light", "size": Vector2(0.496, 0.496), "height": 0.678, "group": "灯具", "mount": &"ceiling", "light_energy": 0.4, "light": Color(0.88, 0.93, 1), "motion": [
		["MotionPendant", "rx", 1.05, 6.1, "idle"],
		["MotionPendant", "rz", 1.45, 6.1, "idle", 1.5]
	]},
	&"catalog_industrial_sconce": {"name": "工业壁灯", "category": &"light", "size": Vector2(0.229, 0.265), "height": 0.264, "group": "灯具", "mount": &"wall", "light_energy": 0.26, "light": Color(1, 0.76, 0.47)},
	&"catalog_star_garland": {"name": "星星串灯", "category": &"light", "size": Vector2(1.401, 0.053), "height": 0.282, "group": "灯具", "mount": &"wall", "light_energy": 0.16, "light": Color(1, 0.79, 0.45), "motion": [
		["MotionStar1", "rz", 2.58, 2.9000000000000004, "idle", 0.36],
		["MotionStar2", "rz", 2.96, 2.7, "idle", 0.72],
		["MotionStar3", "rz", 2.2, 2.9000000000000004, "idle", 1.08],
		["MotionStar4", "rz", 2.58, 2.7, "idle", 1.44],
		["MotionStar5", "rz", 2.96, 2.9000000000000004, "idle", 1.7999999999999998],
		["MotionStar6", "rz", 2.2, 2.7, "idle", 2.16],
		["MotionStar7", "rz", 2.58, 2.9000000000000004, "idle", 2.52]
	]},
	&"catalog_shoji_lamp": {"name": "日式纸灯", "category": &"light", "size": Vector2(0.49, 0.472), "height": 1.02, "group": "灯具", "light_energy": 0.31, "light": Color(1, 0.81, 0.53)},
	&"catalog_neon_sign": {"name": "霓虹灯牌", "category": &"light", "size": Vector2(0.86, 0.073), "height": 0.331, "group": "灯具", "mount": &"wall", "light_energy": 0.22, "light": Color(0.47, 0.76, 1)},
	&"catalog_lava_lamp": {"name": "熔岩灯", "category": &"light", "size": Vector2(0.243, 0.246), "height": 0.474, "group": "灯具", "tabletop": true, "light_energy": 0.17, "light": Color(1, 0.42, 0.59), "motion": [
		["MotionWax1", "y", 0.011, 4.9, "idle", 0.5],
		["MotionWax1", "sy", 0.1, 4.9, "idle", 1.7],
		["MotionWax2", "y", 0.024, 6.4, "idle", 2.2],
		["MotionWax2", "sy", 0.14, 6.4, "idle", 0.6],
		["MotionWax3", "y", 0.013, 5.7, "idle", 1.1],
		["MotionWax4", "y", 0.012, 7.2, "idle", 3.4],
		["MotionWax4", "sy", 0.12, 7.2, "idle", 1.6]
	]},
	&"catalog_mushroom_nightlight": {"name": "蘑菇夜灯", "category": &"light", "size": Vector2(0.354, 0.354), "height": 0.284, "group": "灯具", "tabletop": true, "light_energy": 0.17, "light": Color(1, 0.65, 0.38)},
	&"catalog_moon_jelly_lamp": {"name": "海月水母灯", "category": &"light", "size": Vector2(0.294, 0.298), "height": 0.403, "group": "灯具", "tabletop": true, "light_energy": 0.22, "light": Color(0.62, 0.73, 1), "motion": [
		["MotionJelly1", "y", 0.015, 3.9, "idle"],
		["MotionJelly1", "rz", 2.3, 3.9, "idle", 0.95],
		["MotionJelly1", "sx", 0.035, 3.9, "idle", 0.95],
		["MotionBubbles", "y", 0.022, 5.0, "idle", 1.1]
	]},
	&"catalog_goldfish_tank": {"name": "金鱼缸", "category": &"furniture", "size": Vector2(0.688, 0.398), "height": 0.458, "group": "水族装饰", "tabletop": true, "motion": [
		["MotionFish1", "x", 0.081, 6.2, "idle"],
		["MotionFish1", "y", 0.01, 6.2, "idle", 1.5],
		["MotionFish1", "ry", 9.0, 6.2, "idle", 1.5],
		["MotionFish2", "x", 0.063, 7.4, "idle", 2.1],
		["MotionFish2", "y", 0.013, 7.4, "idle", 0.3],
		["MotionFish2", "ry", 12.0, 7.4, "idle", 0.3],
		["MotionBubbles", "y", 0.037, 4.2, "idle", 0.9]
	]},
	&"catalog_planted_tank": {"name": "草缸", "category": &"furniture", "size": Vector2(0.868, 0.426), "height": 0.468, "group": "水族装饰", "tabletop": true, "motion": [
		["MotionFish1", "x", 0.063, 5.5, "idle", 0.25],
		["MotionFish2", "x", 0.063, 5.5, "idle", 0.5],
		["MotionFish3", "x", 0.063, 5.5, "idle", 0.75],
		["MotionFish4", "x", 0.063, 5.5, "idle", 1.0],
		["MotionFish1", "y", 0.009, 5.5, "idle", 1.6],
		["MotionFish2", "y", 0.009, 5.5, "idle", 1.85],
		["MotionFish3", "y", 0.009, 5.5, "idle", 2.1],
		["MotionFish4", "y", 0.009, 5.5, "idle", 2.35],
		["MotionBubbles", "y", 0.025, 4.8, "idle", 1.2]
	]},
	&"catalog_coral_tank": {"name": "海水珊瑚缸", "category": &"furniture", "size": Vector2(0.868, 0.488), "height": 0.518, "group": "水族装饰", "tabletop": true, "motion": [
		["MotionFish1", "x", 0.093, 7.9, "idle", 0.55],
		["MotionFish1", "y", 0.014, 7.9, "idle", 2.5],
		["MotionFish2", "x", 0.068, 6.4, "idle", 1.3],
		["MotionFish2", "y", 0.011, 6.4, "idle", 2.9],
		["MotionBubbles", "y", 0.041, 5.2, "idle"]
	]},
	&"catalog_jellyfish_tank": {"name": "圆柱形水母缸", "category": &"furniture", "size": Vector2(0.458, 0.458), "height": 0.637, "group": "水族装饰", "tabletop": true, "motion": [
		["MotionJelly1", "y", 0.024, 4.4, "idle"],
		["MotionJelly1", "rz", 3.0, 4.4, "idle", 1.1],
		["MotionJelly2", "y", 0.028, 5.7, "idle", 2.1],
		["MotionJelly2", "rz", -2.7, 5.7, "idle", 0.65],
		["MotionJelly3", "y", 0.019, 4.9, "idle", 2.4],
		["MotionJelly3", "sx", 0.045, 4.9, "idle", 1.2],
		["MotionBubbles", "y", 0.025, 5.4, "idle", 1.5]
	]},
	&"catalog_betta_tank": {"name": "桌面斗鱼缸", "category": &"furniture", "size": Vector2(0.428, 0.343), "height": 0.378, "group": "水族装饰", "tabletop": true, "motion": [
		["MotionFish1", "x", 0.035, 6.8, "idle"],
		["MotionFish1", "y", 0.009, 6.8, "idle", 1.7],
		["MotionFish1", "ry", 9.0, 6.8, "idle", 1.7],
		["MotionBubbles", "y", 0.022, 4.2, "idle", 0.7]
	]},
	&"catalog_wall_aquarium": {"name": "大型嵌墙鱼缸", "category": &"furniture", "size": Vector2(1.544, 0.308), "height": 0.576, "group": "水族装饰", "mount": &"wall", "motion": [
		["MotionFish1", "x", 0.09599999999999999, 7.0200000000000005, "idle", 0.51],
		["MotionFish2", "x", 0.086, 7.34, "idle", 1.02],
		["MotionFish3", "x", 0.09599999999999999, 7.66, "idle", 1.53],
		["MotionFish4", "x", 0.086, 7.98, "idle", 2.04],
		["MotionFish5", "x", 0.09599999999999999, 8.3, "idle", 2.55],
		["MotionFish1", "y", 0.012, 7.0200000000000005, "idle", 2.28],
		["MotionFish2", "y", 0.012, 7.34, "idle", 2.8899999999999997],
		["MotionFish3", "y", 0.012, 7.66, "idle", 3.5],
		["MotionFish4", "y", 0.012, 7.98, "idle", 4.109999999999999],
		["MotionFish5", "y", 0.012, 8.3, "idle", 4.72],
		["MotionBubbles", "y", 0.041, 5.7, "idle", 2.3]
	]},
	&"catalog_micro_ecosphere": {"name": "微型生态瓶", "category": &"furniture", "size": Vector2(0.269, 0.264), "height": 0.294, "group": "水族装饰", "tabletop": true, "motion": [
		["MotionBubbles", "y", 0.014, 5.8, "idle", 1.6]
	]},
	&"catalog_hanging_pothos": {"name": "吊挂绿萝", "category": &"furniture", "size": Vector2(0.678, 0.68), "height": 0.884, "group": "植物装饰", "mount": &"ceiling", "motion": [
		["MotionHangingPot", "rx", 1.1, 6.7, "idle"],
		["MotionHangingPot", "rz", 1.6, 6.7, "idle", 1.65]
	]},
	&"catalog_monstera": {"name": "龟背竹", "category": &"furniture", "size": Vector2(0.855, 0.523), "height": 1.311, "group": "植物装饰", "motion": [
		["MotionFrond1", "rz", 1.94, 4.6000000000000005, "idle", 0.42],
		["MotionFrond2", "rx", 2.1799999999999997, 4.800000000000001, "idle", 0.84],
		["MotionFrond3", "rz", 1.7, 5.0, "idle", 1.26],
		["MotionFrond4", "rx", 1.94, 5.2, "idle", 1.68],
		["MotionFrond5", "rz", 2.1799999999999997, 5.4, "idle", 2.1],
		["MotionFrond6", "rx", 1.7, 5.6000000000000005, "idle", 2.52]
	]},
	&"catalog_cactus_arrangement": {"name": "仙人掌组合", "category": &"furniture", "size": Vector2(0.406, 0.412), "height": 0.399, "group": "植物装饰", "tabletop": true, "motion": [
		["MotionBloom", "sx", 0.075, 5.3, "idle"],
		["MotionBloom", "sz", 0.075, 5.3, "idle"]
	]},
	&"catalog_bonsai": {"name": "室内盆景", "category": &"furniture", "size": Vector2(0.582, 0.353), "height": 0.596, "group": "植物装饰", "tabletop": true, "motion": [
		["MotionBranch1", "rz", 1.89, 4.51, "idle", 0.55],
		["MotionBranch2", "rx", 2.13, 4.82, "idle", 1.1],
		["MotionBranch3", "rz", 2.37, 5.13, "idle", 1.6500000000000001],
		["MotionBranch4", "rx", 2.61, 5.44, "idle", 2.2]
	]},
	&"catalog_moss_terrarium": {"name": "苔藓瓶", "category": &"furniture", "size": Vector2(0.328, 0.328), "height": 0.305, "group": "植物装饰", "tabletop": true, "motion": [
		["MotionMushroom1", "rz", 3.08, 5.14, "idle", 0.66],
		["MotionMushroom2", "rz", 3.36, 5.4799999999999995, "idle", 1.32],
		["MotionMushroom3", "rz", 3.6399999999999997, 5.82, "idle", 1.98]
	]},
	&"catalog_dried_bouquet": {"name": "干花束", "category": &"furniture", "size": Vector2(0.265, 0.385), "height": 0.744, "group": "植物装饰", "tabletop": true, "motion": [
		["MotionStalk2", "rx", 1.91, 5.5, "idle", 0.68],
		["MotionStalk5", "rz", 1.91, 5.2, "idle", 0.0],
		["MotionStalk6", "rx", 1.45, 5.5, "idle", 0.34],
		["MotionStalk10", "rx", 1.68, 5.5, "idle", 0.0],
		["MotionStalk13", "rz", 1.68, 5.2, "idle", 1.02]
	]},
	&"catalog_vine_wall": {"name": "藤蔓墙", "category": &"furniture", "size": Vector2(0.901, 0.108), "height": 0.71, "group": "植物装饰", "mount": &"wall", "motion": [
		["MotionVine1Leaf2", "ry", 5.699999999999999, 4.03, "idle", 0.71],
		["MotionVine1Leaf6", "ry", 5.699999999999999, 4.03, "idle", 1.27],
		["MotionVine2Leaf2", "ry", 5.3, 4.26, "idle", 1.1400000000000001],
		["MotionVine2Leaf6", "ry", 5.3, 4.26, "idle", 1.7000000000000002],
		["MotionVine3Leaf2", "ry", 4.8999999999999995, 4.49, "idle", 1.57],
		["MotionVine3Leaf6", "ry", 4.8999999999999995, 4.49, "idle", 2.13],
		["MotionVine4Leaf2", "ry", 4.5, 4.72, "idle", 2.0],
		["MotionVine4Leaf6", "ry", 4.5, 4.72, "idle", 2.56]
	]},
	&"catalog_greenhouse_cabinet": {"name": "玻璃温室柜", "category": &"furniture", "size": Vector2(0.86, 0.537), "height": 1.19, "group": "植物装饰", "motion": [
		["MotionDoorLeft", "ry", -25.0, 1.7, "open"],
		["MotionDoorRight", "ry", 25.0, 1.7, "open", 0.08],
		["MotionSprig1", "rz", 3.2, 4.6, "idle", 0.48],
		["MotionSprig3", "rz", 3.2, 4.6, "idle", 1.44],
		["MotionSprig6", "rz", 3.2, 4.6, "idle", 2.88]
	]},
	&"catalog_giant_mushroom": {"name": "巨型蘑菇盆栽", "category": &"furniture", "size": Vector2(0.688, 0.682), "height": 0.991, "group": "植物装饰", "motion": [
		["MotionMushroomCap", "sy", -0.11, 0.53, "press"],
		["MotionMushroomCap", "sx", 0.073, 0.53, "press"],
		["MotionMushroomCap", "sz", 0.073, 0.53, "press"]
	]},
	&"catalog_block_dog_plush": {"name": "方块小狗", "category": &"furniture", "size": Vector2(0.58, 0.366), "height": 0.574, "group": "毛绒玩具", "tabletop": true, "motion": [
		["MotionEarLeft", "rz", -13.0, 0.65, "swing"],
		["MotionEarRight", "rz", 11.0, 0.72, "swing", 0.045]
	]},
	&"catalog_sunflower_cushion": {"name": "巨大太阳花抱枕", "category": &"furniture", "size": Vector2(0.865, 0.25), "height": 0.866, "group": "毛绒玩具", "motion": [
		["MotionPetal1", "rx", 12.0, 0.64, "swing", 0.028],
		["MotionPetal3", "rx", 14.0, 0.64, "swing", 0.084],
		["MotionPetal5", "rx", 16.0, 0.64, "swing", 0.14]
	]},
	&"catalog_seedling_doll": {"name": "豆苗布偶", "category": &"furniture", "size": Vector2(0.318, 0.247), "height": 0.559, "group": "毛绒玩具", "tabletop": true, "motion": [
		["MotionTuft", "rz", 16.0, 0.73, "swing"],
		["MotionTuft", "rx", 9.0, 0.64, "swing", 0.035]
	]},
	&"catalog_shark_cushion": {"name": "鲨鱼抱枕", "category": &"furniture", "size": Vector2(1.032, 0.613), "height": 0.494, "group": "毛绒玩具", "motion": [
		["MotionTail", "ry", 16.0, 0.87, "swing"],
		["MotionTail", "rz", -6.0, 0.74, "swing", 0.065]
	]},
	&"catalog_teddy_bear": {"name": "巨型泰迪熊", "category": &"furniture", "size": Vector2(0.642, 0.471), "height": 0.935, "group": "毛绒玩具", "motion": [
		["MotionBow", "rz", 16.0, 0.69, "swing", 0.08]
	]},
	&"catalog_duck_plush": {"name": "鸭子玩偶", "category": &"furniture", "size": Vector2(0.366, 0.406), "height": 0.406, "group": "毛绒玩具", "tabletop": true, "motion": [
		["MotionWingLeft", "rz", -18.0, 0.58, "swing"],
		["MotionWingRight", "rz", 18.0, 0.62, "swing", 0.05]
	]},
	&"catalog_stitched_monster": {"name": "迷你缝布怪", "category": &"furniture", "size": Vector2(0.357, 0.195), "height": 0.395, "group": "毛绒玩具", "tabletop": true, "motion": [
		["MotionEarLeft", "rz", 17.0, 0.71, "swing"],
		["MotionEarRight", "rx", -20.0, 0.64, "swing", 0.09]
	]},
	&"catalog_carton_cat": {"name": "纸箱猫", "category": &"furniture", "size": Vector2(0.565, 0.469), "height": 0.519, "group": "毛绒玩具", "tabletop": true, "motion": [
		["MotionCatHead", "rx", 12.0, 0.68, "press"],
		["MotionCatHead", "rz", -9.0, 0.68, "press", 0.045]
	]},
	&"catalog_framed_painting": {"name": "挂画", "category": &"furniture", "size": Vector2(0.89, 0.06), "height": 0.626, "group": "墙面装饰", "mount": &"wall"},
	&"catalog_cork_board": {"name": "软木留言板", "category": &"furniture", "size": Vector2(0.85, 0.06), "height": 0.63, "group": "墙面装饰", "mount": &"wall", "motion": [
		["MotionNote1", "rx", -11.0, 1.24, "open"],
		["MotionNote3", "rx", -8.0, 1.16, "open", 0.11]
	]},
	&"catalog_world_map": {"name": "原创世界地图", "category": &"furniture", "size": Vector2(1.047, 0.06), "height": 0.671, "group": "墙面装饰", "mount": &"wall"},
	&"catalog_botanical_frame": {"name": "植物标本框", "category": &"furniture", "size": Vector2(0.621, 0.06), "height": 0.782, "group": "墙面装饰", "mount": &"wall"},
	&"catalog_insect_frame": {"name": "昆虫标本框", "category": &"furniture", "size": Vector2(0.657, 0.06), "height": 0.647, "group": "墙面装饰", "mount": &"wall"},
	&"catalog_deer_sculpture": {"name": "鹿头雕塑", "category": &"furniture", "size": Vector2(0.668, 0.34), "height": 0.843, "group": "墙面装饰", "mount": &"wall"},
	&"catalog_mechanical_wall_clock": {"name": "机械挂钟", "category": &"furniture", "size": Vector2(0.672, 0.097), "height": 0.672, "group": "墙面装饰", "mount": &"wall", "motion": [
		["MotionMinuteHand", "rz", -360.0, 96.0, "loop"],
		["MotionHourHand", "rz", -360.0, 1152.0, "loop"],
		["MotionGear1", "rz", -360.0, 19.5, "loop"],
		["MotionGear2", "rz", 360.0, 16.5, "loop"],
		["MotionGear3", "rz", -360.0, 15.0, "loop"]
	]},
	&"catalog_tapestry": {"name": "挂毯", "category": &"furniture", "size": Vector2(0.915, 0.07), "height": 1.005, "group": "墙面装饰", "mount": &"wall", "motion": [
		["MotionTapestry", "rx", 0.88, 4.9, "idle"]
	]},
	&"catalog_vinyl_wall": {"name": "黑胶唱片墙", "category": &"furniture", "size": Vector2(0.883, 0.057), "height": 0.708, "group": "墙面装饰", "mount": &"wall", "motion": [
		["MotionRecord1", "rz", -360.0, 1.52, "spin"],
		["MotionRecord2", "rz", -360.0, 1.68, "spin", 0.26]
	]},
	&"catalog_scattered_books": {"name": "散落的书籍", "category": &"furniture", "size": Vector2(0.596, 0.293), "height": 0.115, "group": "生活杂物", "tabletop": true, "motion": [
		["MotionPage", "rz", 29.0, 1.28, "open"]
	]},
	&"catalog_unfinished_coffee": {"name": "没喝完的咖啡", "category": &"furniture", "size": Vector2(0.255, 0.254), "height": 0.154, "group": "生活杂物", "tabletop": true, "motion": [
		["MotionCoffeeFoam", "ry", 360.0, 20.0, "loop"]
	]},
	&"catalog_slippers": {"name": "拖鞋", "category": &"furniture", "size": Vector2(0.324, 0.322), "height": 0.106, "group": "生活杂物"},
	&"catalog_headphones": {"name": "耳机", "category": &"furniture", "size": Vector2(0.37, 0.181), "height": 0.324, "group": "生活杂物", "tabletop": true, "motion": [
		["MotionCupLeft", "ry", -13.0, 0.74, "swing"],
		["MotionCupRight", "ry", 13.0, 0.74, "swing", 0.065]
	]},
	&"catalog_globe": {"name": "地球仪", "category": &"furniture", "size": Vector2(0.396, 0.356), "height": 0.516, "group": "生活杂物", "tabletop": true, "motion": [
		["MotionGlobe", "ry", 360.0, 1.65, "spin"]
	]},
	&"catalog_parcel": {"name": "快递箱", "category": &"furniture", "size": Vector2(0.418, 0.322), "height": 0.302, "group": "生活杂物", "tabletop": true},
	&"catalog_suitcase": {"name": "行李箱", "category": &"furniture", "size": Vector2(0.436, 0.296), "height": 0.738, "group": "生活杂物", "motion": [
		["MotionTelescopingHandle", "y", 0.046, 1.38, "open"]
	]},
	&"catalog_umbrella_stand": {"name": "雨伞桶", "category": &"furniture", "size": Vector2(0.434, 0.383), "height": 0.86, "group": "生活杂物", "motion": [
		["MotionUmbrella", "rz", -7.0, 0.87, "swing"]
	]},
	&"catalog_coat_rack": {"name": "衣帽架", "category": &"furniture", "size": Vector2(0.609, 0.605), "height": 1.63, "group": "生活杂物"},
	&"catalog_cat_scratcher": {"name": "猫抓板", "category": &"furniture", "size": Vector2(0.388, 0.647), "height": 0.244, "group": "生活杂物", "motion": [
		["MotionToyBall", "x", -0.094, 0.84, "swing"]
	]},
	&"catalog_marble_bust": {"name": "大理石半身像", "category": &"furniture", "size": Vector2(0.357, 0.326), "height": 0.634, "group": "艺术收藏", "tabletop": true},
	&"catalog_abstract_sculpture": {"name": "抽象雕塑", "category": &"furniture", "size": Vector2(0.724, 0.396), "height": 0.754, "group": "艺术收藏"},
	&"catalog_bronze_sculpture": {"name": "青铜雕塑", "category": &"furniture", "size": Vector2(0.459, 0.256), "height": 0.635, "group": "艺术收藏", "tabletop": true},
	&"catalog_classic_easel": {"name": "古典画架", "category": &"furniture", "size": Vector2(0.66, 0.652), "height": 1.48, "group": "艺术收藏"},
	&"catalog_unfinished_oil_painting": {"name": "未完成的油画", "category": &"furniture", "size": Vector2(0.521, 0.416), "height": 0.602, "group": "艺术收藏", "tabletop": true},
	&"catalog_antique_clock": {"name": "古董座钟", "category": &"furniture", "size": Vector2(0.506, 0.251), "height": 0.547, "group": "艺术收藏", "tabletop": true, "motion": [
		["MotionMinuteHand", "rz", -360.0, 117.0, "loop"],
		["MotionHourHand", "rz", -360.0, 1404.0, "loop"],
		["MotionPendulum", "rz", 8.3, 2.24, "idle"]
	]},
	&"catalog_hourglass": {"name": "沙漏", "category": &"furniture", "size": Vector2(0.247, 0.25), "height": 0.393, "group": "艺术收藏", "tabletop": true, "motion": [
		["MotionSandStream", "sy", 0.15, 1.43, "idle", 0.29]
	]},
	&"catalog_ceramic_vase": {"name": "陶瓷花瓶", "category": &"furniture", "size": Vector2(0.29, 0.29), "height": 0.387, "group": "艺术收藏", "tabletop": true},
	&"glass_partition": {"name": "玻璃隔断", "category": &"furniture", "size": Vector2(1.457, 0.446), "height": 1.77, "group": "建筑构件"},
	&"wooden_screen": {"name": "木质屏风", "category": &"furniture", "size": Vector2(1.3, 0.354), "height": 1.69, "group": "建筑构件", "motion": [
		["MotionScreenLeft", "ry", 16.0, 0.92, "open"],
		["MotionScreenRight", "ry", 19.0, 0.9, "open", 0.08]
	]},
	&"fireplace": {"name": "壁炉", "category": &"furniture", "size": Vector2(1.375, 0.744), "height": 1.186, "group": "建筑构件", "motion": [
		["MotionHearthLog", "rx", 7.0, 0.68, "swing"],
		["MotionHearthLog", "y", 0.012, 0.41, "press"]
	]},
	&"stained_glass_arch": {"name": "拱形彩绘玻璃窗", "category": &"furniture", "size": Vector2(1.33, 0.459), "height": 1.25, "group": "建筑构件", "mount": &"window"},
	&"round_porthole": {"name": "圆舷窗", "category": &"furniture", "size": Vector2(1.33, 0.455), "height": 1.25, "group": "建筑构件", "mount": &"window", "motion": [
		["MotionPortholeLeft", "rz", 28.0, 0.72, "open"],
		["MotionPortholeRight", "rz", -28.0, 0.69, "open", 0.09]
	]},
	&"louvered_window": {"name": "百叶窗", "category": &"furniture", "size": Vector2(1.33, 0.46), "height": 1.25, "group": "建筑构件", "mount": &"window", "motion": [
		["MotionLouverLever", "rz", 19.0, 0.95, "open"],
		["MotionSlatL00", "rx", 23.0, 0.78, "open", 0.06],
		["MotionSlatL01", "rx", 23.0, 0.78, "open", 0.066],
		["MotionSlatL02", "rx", 23.0, 0.78, "open", 0.072],
		["MotionSlatL03", "rx", 23.0, 0.78, "open", 0.078],
		["MotionSlatL04", "rx", 23.0, 0.78, "open", 0.084],
		["MotionSlatL05", "rx", 23.0, 0.78, "open", 0.09],
		["MotionSlatL06", "rx", 23.0, 0.78, "open", 0.096],
		["MotionSlatL07", "rx", 23.0, 0.78, "open", 0.102],
		["MotionSlatL08", "rx", 23.0, 0.78, "open", 0.108],
		["MotionSlatL09", "rx", 23.0, 0.78, "open", 0.114],
		["MotionSlatL10", "rx", 23.0, 0.78, "open", 0.12],
		["MotionSlatL11", "rx", 23.0, 0.78, "open", 0.126],
		["MotionSlatL12", "rx", 23.0, 0.78, "open", 0.132],
		["MotionSlatL13", "rx", 23.0, 0.78, "open", 0.138],
		["MotionSlatL14", "rx", 23.0, 0.78, "open", 0.144],
		["MotionSlatR00", "rx", 23.0, 0.78, "open", 0.1],
		["MotionSlatR01", "rx", 23.0, 0.78, "open", 0.106],
		["MotionSlatR02", "rx", 23.0, 0.78, "open", 0.112],
		["MotionSlatR03", "rx", 23.0, 0.78, "open", 0.118],
		["MotionSlatR04", "rx", 23.0, 0.78, "open", 0.124],
		["MotionSlatR05", "rx", 23.0, 0.78, "open", 0.13],
		["MotionSlatR06", "rx", 23.0, 0.78, "open", 0.136],
		["MotionSlatR07", "rx", 23.0, 0.78, "open", 0.142],
		["MotionSlatR08", "rx", 23.0, 0.78, "open", 0.148],
		["MotionSlatR09", "rx", 23.0, 0.78, "open", 0.154],
		["MotionSlatR10", "rx", 23.0, 0.78, "open", 0.16],
		["MotionSlatR11", "rx", 23.0, 0.78, "open", 0.166],
		["MotionSlatR12", "rx", 23.0, 0.78, "open", 0.172],
		["MotionSlatR13", "rx", 23.0, 0.78, "open", 0.178],
		["MotionSlatR14", "rx", 23.0, 0.78, "open", 0.184]
	]},
	&"quartz_picture_window": {"name": "石英落地窗", "category": &"furniture", "size": Vector2(1.33, 0.457), "height": 2.18, "group": "建筑构件", "mount": &"window", "motion": [
		["MotionQuartzHandle", "rz", -35.0, 0.82, "open"]
	]},
	&"bay_window": {"name": "飘窗", "category": &"furniture", "size": Vector2(1.33, 0.46), "height": 1.25, "group": "建筑构件", "mount": &"window", "motion": [
		["MotionBayLeft", "rz", -24.0, 0.63, "open"],
		["MotionBayRight", "rz", 24.0, 0.63, "open", 0.1]
	]},
	&"skylight": {"name": "天窗", "category": &"furniture", "size": Vector2(1.08, 0.901), "height": 0.276, "group": "建筑构件", "mount": &"ceiling", "motion": [
		["MotionSkylightSash", "rx", -9.0, 1.05, "open"]
	]},
	&"spiral_staircase": {"name": "旋转楼梯", "category": &"furniture", "size": Vector2(1.17, 1.958), "height": 4.051, "group": "建筑构件", "mount": &"stairs"},
	&"clothes_drying_rack": {"name": "晾衣架", "category": &"furniture", "size": Vector2(1.168, 0.688), "height": 1.14, "group": "户外与阳台", "motion": [
		["MotionDryingLinen", "rx", 4.0, 2.7, "idle"],
		["MotionDryingTowel", "rx", -3.0, 3.15, "idle", 0.54]
	]},
	&"wind_chime": {"name": "风铃", "category": &"furniture", "size": Vector2(0.224, 0.224), "height": 0.601, "group": "户外与阳台", "mount": &"ceiling", "motion": [
		["MotionChimeSail", "rx", -10.0, 1.73, "swing"],
		["MotionChimeSail", "rz", 5.0, 1.52, "swing"],
		["MotionChimeTube1", "rz", 6.0, 1.41, "swing", 0.035],
		["MotionChimeTube2", "rx", -7.0, 1.58, "swing", 0.085],
		["MotionChimeTube3", "rz", -5.0, 1.36, "swing", 0.139],
		["MotionChimeTube4", "rx", 7.0, 1.47, "swing", 0.109],
		["MotionChimeTube5", "rz", -6.0, 1.6, "swing", 0.059],
		["MotionChimeTube6", "rx", 5.0, 1.32, "swing", 0.021]
	]},
	&"freestanding_hammock": {"name": "吊床", "category": &"furniture", "size": Vector2(2.168, 0.813), "height": 0.962, "group": "户外与阳台", "motion": [
		["MotionHammockSling", "rx", 3.5, 1.57, "swing"]
	]},
	&"weighted_parasol": {"name": "遮阳伞", "category": &"furniture", "size": Vector2(1.416, 1.416), "height": 2.026, "group": "户外与阳台", "motion": [
		["MotionParasolCanopy", "ry", -8.0, 1.23, "swing"]
	]},
	&"pedestal_bird_feeder": {"name": "鸟食器", "category": &"furniture", "size": Vector2(0.554, 0.498), "height": 1.525, "group": "户外与阳台"},
	&"small_fountain": {"name": "小型喷泉", "category": &"furniture", "size": Vector2(0.774, 0.774), "height": 0.737, "group": "户外与阳台", "motion": [
		["MotionFountainJet", "sy", 0.18, 1.27, "idle"],
		["MotionFountainOverflow", "rx", 2.7, 1.69, "idle"]
	]},
	&"courtyard_stone_lantern": {"name": "庭院石灯", "category": &"light", "size": Vector2(0.404, 0.35), "height": 0.805, "group": "户外与阳台"},
	&"barbecue_grill": {"name": "烧烤炉", "category": &"furniture", "size": Vector2(0.604, 0.801), "height": 1.188, "group": "户外与阳台", "motion": [
		["MotionGrillLid", "rx", 7.0, 0.88, "open"]
	]},
	&"weather_station": {"name": "气象观测仪", "category": &"furniture", "size": Vector2(0.542, 0.458), "height": 1.563, "group": "户外与阳台", "motion": [
		["MotionWeatherCups", "ry", 360.0, 2.3, "loop"],
		["MotionWeatherVane", "ry", -11.0, 1.03, "swing"]
	]},
}
