// 流动线源的局部波包。主轴沿指尖轨迹，另两道波向左右传播，各实例只写入受力的小区域。
shader_type canvas_item;
render_mode unshaded, blend_add;
varying vec4 packet; // 横向单位向量乘振幅、实际传播时间、在相邻样点间的覆盖宽度。

void vertex() {
	packet = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 st = UV*2.-1.; // 主轴对齐划过的路径。
	float age = packet.z; // 真实时间，秒。
	float lead = .054+age*(.721-.15*age); // 长波先行，粘性减速。
	float reach = lead+.105+.071*age; // 实例离轨道中心最远的世界距离。
	float y = st.y*reach; // 横向米数。
	float spacing = packet.w+.096*age; // 扩散过程中短波逐渐消失。
	float t = (lead-abs(y))/spacing; // 落后于前缘的波长数。
	float phase = t*(5.31+.45*max(t,.0)); // 拖尾变密。
	float mask = smoothstep(-.45,.036,t)*(1.-smoothstep(.875,1.,abs(st.y))); // 波头的光滑包络。
	float weight = exp(-3.62*st.x*st.x)*(1.-smoothstep(.81,1.,abs(st.x))); // 沿运动方向积分，与相邻包平滑交接。
	float ridges = cos(phase)*exp(-.811*max(.0,t))*mask; // 波列两侧明暗反转。
	float furrow = .81*exp(-abs(y)*25.-age*7.4); // 指尖后方被压低的沟。
	float slope = (ridges-furrow)*weight*clamp(y/.025,-1.,1.); // 对称的两侧水唇。
	vec2 n = slope*packet.xy; // 转回世界 XZ 坐标的局部斜率。
	float base = max(abs(n.x),abs(n.y)); // 与所有环波共享的加法缓冲编码。
	COLOR = vec4(n+base,base,1.);
}
