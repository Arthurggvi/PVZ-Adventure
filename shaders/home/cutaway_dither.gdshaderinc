// 固定的8×8屏幕覆盖率，所有实体表面共用同一掩码。
// 不依赖帧号、节点或物体局部坐标；不向 ALPHA 写入实体墙。
float home_dither(vec2 pixel) {
	ivec2 point = ivec2(floor(pixel));
	int rank = 0;
	for (int bit = 0; bit < 3; bit++) {
		int x = (point.x >> bit) & 1;
		int y = (point.y >> bit) & 1;
		rank = rank * 4 + (((x ^ y) << 1) | y);
	}
	return (float(rank) + 0.5) / 64.0;
}