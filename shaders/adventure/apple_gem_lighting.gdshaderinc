// 材质反射率独立于画布底色。暗处的晶体依然可以接住入射点光，已经反射的环境光不会被重复照亮。
varying vec3 reflectance; // 由各自的片元阶段写入逐灯计算所需的矿物反射率。

void light() {
	float diffuse = max(dot(NORMAL, LIGHT_DIRECTION), 0.0); // 切面与入射方向的夹角。
	vec3 halfway = normalize(LIGHT_DIRECTION + vec3(0.0, 0.0, 1.0)); // 正交相机下的半程向量。
	float highlight = pow(max(dot(NORMAL, halfway), 0.0), 44.0); // 镜面仅在切角对准光源时闪亮。
	vec3 incident = LIGHT_COLOR.rgb * LIGHT_ENERGY; // 包含该灯的颜色和距离衰减。
	LIGHT = vec4(incident * (reflectance * diffuse + 1.18 * highlight), LIGHT_COLOR.a);
}
