shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"

// 世界方向在顶点间插值，天空采样与镜头位置及街区行程无关。
varying vec3 sky_direction;

void vertex() {
	// 反推视线时保留实际投影矩阵的符号，兼容离屏视口的竖向翻转。
	vec2 slope = (VERTEX.xy + PROJECTION_MATRIX[2].xy) / vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]); // 当前视口的横向和竖向视线斜率。
	if (main_lens(CAMERA_POSITION_WORLD)||reflected_lens(CAMERA_POSITION_WORLD)) {
		// 与 cinematic_position 的远景投影互逆，镜头参数取同一帧的投影数据。
		vec4 lens = urban_lens(); // z 为远景焦距，w 为俯仰弧度。
		bool mirror=reflected_lens(CAMERA_POSITION_WORLD);
		if(mirror){slope.y=-slope.y;}
		slope.y-=CITY_SENSOR_SHIFT/BOARD_FOCAL;
		slope*=BOARD_FOCAL/lens.z;
		float pitch_sin=sin(lens.w);
		float pitch_cos=cos(lens.w);
		sky_direction=vec3(slope.x,slope.y*pitch_cos+pitch_sin,slope.y*pitch_sin-pitch_cos);
		if(mirror){sky_direction.y=-sky_direction.y;}
	} else {
		// 城市反射视口使用自己的透视和旋转，采样同一片天空。
		sky_direction = mat3(INV_VIEW_MATRIX) * vec3(slope, -1.0);
	}
	// 保持在远裁剪面内侧，保留原生深度测试，楼体可以自然遮住天空。
	POSITION = vec4(VERTEX.xy, CLIP_SPACE_FAR + 0.000001, 1.0);
}

// 用云层平面上的整数格点生成稳定的密度种子。
float cloud_hash(vec2 cell) {
	vec3 seed = fract(vec3(cell.xyx) * 0.1031); // 混合格点坐标，打散相邻密度。
	seed += dot(seed, seed.yzx + 33.33);
	return fract((seed.x + seed.y) * seed.z);
}

// 平滑插值后，云层横跨格点仍保持连续。
float cloud_noise(vec2 p) {
	vec2 cell = floor(p); // 当前采样落入的云层格点。
	vec2 blend = fract(p); // 格内插值权重。
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(
		mix(cloud_hash(cell), cloud_hash(cell + vec2(1.0, 0.0)), blend.x),
		mix(cloud_hash(cell + vec2(0.0, 1.0)), cloud_hash(cell + vec2(1.0, 1.0)), blend.x),
		blend.y
	);
}

void fragment() {
	vec3 ray = normalize(sky_direction); // 当前像素朝向天空的世界射线。
	float horizon = exp(-abs(ray.y) * 6.0); // 贴近地平线的低空散射。
	float warm_glow = 0.0; // 远处街区的暖色天光。
	vec3 sky = mix(vec3(0.005, 0.008, 0.019), vec3(0.028, 0.034, 0.060), horizon); // 从深靛蓝过渡到靠近楼顶的蓝灰色。
	sky += vec3(0.027, 0.012, 0.005) * warm_glow;

	float cloud_visibility = smoothstep(0.015, 0.16, ray.y); // 云层逐渐融入地平线的灯雾。
	if (cloud_visibility > 0.0) {
		vec2 cloud_plane = ray.xz / (0.30 + ray.y); // 按视线高度压缩云层近地平线的透视。
		cloud_plane = mat2(vec2(0.94, -0.34), vec2(0.34, 0.94)) * cloud_plane;
		vec2 veil_uv = cloud_plane * vec2(0.90, 6.2) + vec2(-16.0, 5.0); // 较远、较薄的拉长云带。
		float veil = 0.72 * cloud_noise(veil_uv) + 0.28 * cloud_noise(veil_uv * 2.16); // 两级稀疏高云密度。
		sky += vec3(0.014, 0.021, 0.046) * smoothstep(0.35, 0.76, veil) * cloud_visibility;

		vec2 bank_uv = cloud_plane * vec2(1.7, 3.55) + vec2(7.0, 19.0); // 较低的积云团及细尺度云缘。
		float bank = 0.54 * cloud_noise(bank_uv) // 三个尺度叠出低云团块。
			+ 0.29 * cloud_noise(bank_uv * 2.13 + vec2(29.0, 12.0))
			+ 0.17 * cloud_noise(bank_uv * 4.22 + vec2(11.0, 7.0));
		float cover = smoothstep(0.36, 0.63, bank) * cloud_visibility; // 低云对底层天空的覆盖率。
		vec3 underside = mix(vec3(0.009, 0.012, 0.025), vec3(0.032, 0.035, 0.071), smoothstep(0.38, 0.72, bank)); // 云底的暗部与散射亮部。
		underside += vec3(0.021, 0.010, 0.006) * warm_glow;
		sky = mix(sky, underside, cover);
	}

	// 地平线下的背景逐渐压暗，湿路反射仍沿用关卡的线性辐射度编码。
	sky *= mix(0.13, 1.0, smoothstep(-0.28, 0.0, ray.y));
	// Trace the *same* world medium as the opaque surfaces. The ray ends
    // beyond the physical city boundary, so a deep light court can show
    // through a building gap without a screen-space tinted background.
    if(ray.z<-.12){
        vec4 lens=urban_lens();
        bool mirror=reflected_lens(CAMERA_POSITION_WORLD);
        vec3 eye=(main_lens(CAMERA_POSITION_WORLD)||mirror)?vec3(0,lens.x*(mirror?-1.0:1.0),lens.y):CAMERA_POSITION_WORLD;
        if(mirror&&ray.y>.001&&eye.y<0.0){eye+=ray*(-eye.y/ray.y);}
        float distance=min(2400.0,max(0.0,(-1540.0-eye.z)/ray.z));
        vec4 path=city_path(eye,eye+ray*distance);
        sky=sky*path.a+path.rgb;
    }
    ALBEDO = rad_encode(sky);
}
