## XIII 题铭。钟点、警句和黄道尺以同一套刻刀走线，在眼睑和残羽自己的弧面坐标里凹刻。
extends RefCounted

## 仿石刻方体的笔路。十单位字高，坐标每两位给出一处拐点，分隔为不同笔画。
const CUTS := {
	"A":"084088 2666 0728 5888", "C":"7270512011020718587776", "D":"1018 104061728476685818 0030 0838",
	"E":"1070 1018 1454 1878 6062 5355 6778 0030 0838", "F":"1070 1018 1454 6062 5355 0030 0838",
	"G":"7270512002040718587774 5474", "H":"1018 7078 1474 0030 5080 0838 5888",
	"I":"2028 0040 0848", "L":"1018 1878 6768 0030 0838", "M":"1018 104770 7078 0020 6080 0838 5888",
	"N":"1018 1078 7078 0020 5080 0838", "O":"205071767758281706021120",
	"P":"1018 105071735414 0030 0838", "R":"1018 105071735414 4478 0030 0838 5888",
	"S":"71605020211223345566775828170705", "T":"0070 3038 0002 7072 1858",
	"V":"003870 0020 5080", "X":"1078 7018 0030 5080 0838 5888", "Y":"103470 3438 0030 5080 1858",
	"·":"1513","−":"1464"
}
## 每一行有独立的起始位。字模仅提供凹深，不携带颜色、光照或动画帧。
const TEXT := [
	"I · II · III · IV · V · VI · VII · VIII · IX · X · XI · XII · XIII",
	"OMNES VVLNERANT · VLTIMA NECAT · OMNES VVLNERANT",
	"TEMPVS · XIII · AETERNITAS · XIII · TEMPVS · XIII",
	"X X − X Y − Y Y · VII · I II VI IV V I III · VII"
]
## 竖向每条字带有足够的纹理过滤留白。
const SIZE := Vector2i(1536,224)

## 生成带多级缩小过滤的刻深场，不需要盘上的贴花图片。
static func plate() -> PackedByteArray:
	var mask := Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_R8) # 首领的各个网格共享这一块刻刀。
	for row: int in range(TEXT.size()): # 四轮铭文可独立读取。
		var text: String = TEXT[row] # 刻字之间的自然间隔按字宽推进。
		var width := .0 # 统计长度后居中。
		for c: String in text: # I、间隔点与空白需要更窄。
			width += 6. if c in "I ·" else 10.
		var scale := Vector2(1514./width,4.6) # 矩阵在眼睑的弯曲表面重新校正长宽。
		var baseline := Vector2(11.,56.*row+9.) # 离边界至少两个像素。
		for c: String in text: # 每个笔画给出可独立断开的刻刀走线。
			if CUTS.has(c):
				for stroke: String in CUTS[c].split(" "): # 石刻的细竖、粗竖和横向衬线。
					var a := Vector2.ZERO # 前一条线的刀尖。
					for i: int in range(0,stroke.length(),2): # 点表以十进制单字宽度存储。
						var b := baseline+Vector2(int(stroke[i]),int(stroke[i+1]))*scale # 沿线的下一个停点。
						if i>0:
							_groove(mask,a,b,1.81 if absf(b.y-a.y)>13. and b.x>=a.x else .814)
						a = b
			baseline.x += (6. if c in "I ·" else 10.)*scale.x
	mask.generate_mipmaps()
	return mask.get_data()

## 将 [param a] 到 [param b] 的刻深写入 [param mask]，[param width] 是半刀宽。
static func _groove(mask: Image,a: Vector2,b: Vector2,width: float) -> void:
	var count := maxi(1,ceili(a.distance_to(b))) # 每像素最多一段。
	var reach := ceili(width) # 对角线较粗时也覆盖完整的边缘。
	for i: int in range(count+1): # 端点必须闭合。
		var p := Vector2i(a.lerp(b,float(i)/count).round()) # 局部切削点。
		for y: int in range(-reach,reach+1): # 圆头刀的纵径。
			for x: int in range(-reach,reach+1): # 圆头刀的横径。
				if x*x+y*y<=(width+.24)*(width+.24):
					mask.set_pixel(p.x+x,p.y+y,Color.WHITE)

## 同一块三维噪声的相邻两层放入 R、G，深度混合只需一次双线性采样。
static func density() -> PackedByteArray:
	var field := PackedByteArray() # 256 平方个小体素。
	field.resize(131072)
	var generator := RandomNumberGenerator.new() # 不得消耗波次及回溯的随机序列。
	generator.seed = 132763
	for i: int in range(65536): # 写入离散格点。
		field[2*i] = generator.randi()&255
	for y: int in range(256): # 纵向相差 23 格。
		for x: int in range(256): # 横向相差 41 格。
			field[2*(256*y+x)+1] = field[2*(256*((y+23)&255)+((x+41)&255))]
	return field
