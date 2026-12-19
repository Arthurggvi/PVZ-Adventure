shader_type canvas_item;
render_mode unshaded;

// 正交绘制的花田只有一层纯地貌，没有预烘焙的远近尺度。
uniform sampler2D ground_plane : source_color, filter_linear_mipmap, repeat_enable;
// 虚拟相机俯仰、横滚（弧度）和下沉（本关世界像素）。
uniform vec3 view_pose = vec3(0.0);
// 只改变环境垂直视场，单位为半画幅焦距。
uniform float view_focal = 1.73205;
// 整圈等价的虚拟平面相位和地面贴图尺寸。
uniform vec2 ground_motion = vec2(0.0);
uniform vec2 terrain_extent = vec2(3550.0, 5680.0);
// 视口光场是未经颜色转换的归一化数据，RGB 分别为直射、散射与余辉。
uniform sampler2D light_field : filter_linear, repeat_disable;
// 无照明时保持原采样路径，跳过光场读取和颜色运算。
uniform bool light_field_active = false;
// 贴图云沿用原图透明度，天空与花田用原有虚拟相机投影。
uniform bool cloud_only = false;
// 三个通道分别标定该景深的直射、散射与余辉响应。
uniform vec3 cloud_response = vec3(0.22, 0.74, 0.65);
// 原天幕覆盖全部战斗机位，天空映射另留姿态采样余量。
uniform vec2 sky_extent = vec2(2093.32, 1046.66);
// 与下方云位置共用左手画布坐标中的地平线和 60° 垂直视场。
const vec2 VIEW_ORIGIN = vec2(620.0, 408.0);
const float HALF_HEIGHT = 428.57;
const float BASE_FOCAL = 1.73205;
const float CAMERA_HEIGHT = 1560.0;
const float HEIGHT_PER_HEAVE = 3.9;
const vec3 ATMOSPHERE = vec3(0.62, 0.77, 0.87);
// 颜色常量在本地近似线性空间计算，供 Compatibility 的画布贴图合成使用。
const vec3 CRIMSON = vec3(0.98, 0.079, 0.043); // 低空齐射重叠时的深猩红。
const vec3 DISTANT_HAZE = vec3(0.51, 0.055, 0.112); // 远处与散射边缘的低饱和酒红。
const vec3 WARM_RIM = vec3(1.0, 0.31, 0.117); // 薄云和点火核外缘的琥珀色。
const vec3 WARM_CORE = vec3(1.0, 0.89, 0.71); // 发射点的白热中心。
const vec3 GROUND_BOUNCE = vec3(0.92, 0.26, 0.106); // 花田及背光云底的反照。
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722); // 用原画亮度近似表面结构。

varying vec2 world_point;
varying vec4 sprite_color;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	sprite_color = COLOR;
}

// 只压缩新增能量。共享分母保留各色分量的比例，高光按剩余亮度逐渐收敛。
vec3 expose_light(vec3 transmitted, vec3 energy) {
	float peak = max(energy.r, max(energy.g, energy.b)); // 新能量的峰值决定肩部压缩。
	vec3 headroom = 1.0 - transmitted; // 保留原画高光亮度，只填入剩余的亮度空间。
	return sqrt(transmitted + headroom * energy / (1.0 + peak));
}

// 只有最靠近发射点的直射核接近白热，周围仍是偏橙的直接光。
vec3 direct_color(float energy) {
	return mix(WARM_RIM, WARM_CORE, smoothstep(0.19, 0.72, energy));
}

// 地平线附近气层最厚。既有地表投影和原画明暗共同决定暖光能留在哪里。
vec3 light_background(vec3 original, vec3 field, float down, float ground_weight, float screen_y) {
	float surface = ground_weight * smoothstep(0.10, 0.64, down); // 越接近花田，地表反照占比越高。
	float horizon = smoothstep(-0.58, -0.12, down) * (1.0 - smoothstep(0.32, 0.86, down)); // 随相机姿态移动的低空气层。
	float air = mix(0.16, 1.0, horizon) * (1.0 - 0.90 * surface); // 头顶和近地保留较多原来的冷光。
	float luma = dot(original, LUMA); // 保留原画的云隙、云脊与地表纹理。
	float cloud_art = (1.0 - ground_weight) * smoothstep(0.57, 0.86, luma)
			* (1.0 - smoothstep(0.065, 0.30, original.b - original.r)); // 天幕原画中偏中性的高亮轮廓是远云。
	float slope = -dFdy(luma) / max(600.0 * abs(dFdy(screen_y)), 0.001); // 暗向下落的方向是露出的云底。
	float rim = cloud_art * smoothstep(0.002, 0.032, slope); // 保留原云脊，在朝向发射点的肩部接暖光。
	if (max(field.r, max(field.g, field.b)) <= 0.002) {
		return original;
	}
	float scatter = field.g * air; // 大片光能经气层厚度衰减。
	float afterglow = field.b * air; // 入射退去后，远端残光更淡。
	float optical_depth = scatter * mix(0.69, 1.26, smoothstep(0.38, 0.85, luma)) + 0.16 * afterglow; // 原画的亮薄雾接受更多散射。
	vec3 extinction = mix(vec3(0.80, 4.55, 5.82), vec3(0.27, 0.93, 1.92), cloud_art); // 浓雾可深红，云脊保留原有明暗。
	vec3 transmitted = original * original / (1.0 + optical_depth * extinction); // 近似线性空间中的原画透射。
	float near_glow = smoothstep(0.11, 0.56, scatter + 0.18 * field.r); // 场心的酒红过渡到低饱和余辉。
	vec3 haze = mix(DISTANT_HAZE, CRIMSON, near_glow); // 远处冷色边缘接到温暖的场心。
	vec3 radiance = haze * (1.20 * scatter * (1.0 - 0.67 * cloud_art)); // 发光的雾被本来更厚的云片截去一部分。
	radiance += WARM_RIM * (scatter * (0.13 * cloud_art + 1.32 * rim)); // 云底薄层的短时杏金散射。
	radiance += DISTANT_HAZE * (0.30 * afterglow);
	radiance += direct_color(field.r) * (field.r * mix(0.79, 0.25, surface)); // 局部白热点火。
	float ground_glint = field.r * field.r * 0.61; // 短时亮起花田里正贴近发射口的纹理。
	radiance += GROUND_BOUNCE * ((ground_glint + 0.19 * field.g + 0.21 * field.b) * surface * (0.35 + 0.65 * luma));
	return expose_light(transmitted, radiance);
}

// 从原画的明暗、下侧和透明度梯度取云体结构。薄缘暖，厚云仅稍微改变环境反照。
vec3 light_cloud(vec4 cloud, vec2 uv, vec2 screen_uv, vec3 field) {
	// 光场横向梯度估计光源方向，尺度以画幅归一。
	float source_gradient = clamp(dFdx(field.g) / max(3.0 * abs(dFdx(screen_uv.x)), 0.00002), -0.85, 0.85);
	float lower_slope = dFdy(cloud.a) * sign(dFdy(screen_uv.y)) * (0.022 / max(fwidth(uv.y), 0.00015));
	float side_slope = dFdx(cloud.a) * source_gradient * (0.016 / max(fwidth(uv.x), 0.00015));
	if (cloud.a <= 0.025 || max(field.r, max(field.g, field.b)) <= 0.002) {
		return cloud.rgb;
	}
	float lit_rim = smoothstep(0.02, 0.26, -lower_slope - side_slope); // alpha 向光源降低时视为迎光云缘。
	float underside = smoothstep(0.13, 0.86, uv.y); // 云肩到云底的曲面方向权重。
	float thin = smoothstep(0.06, 0.29, cloud.a) * (1.0 - smoothstep(0.50, 0.94, cloud.a)); // 云边与空隙稀薄处更易透光。
	float rim = thin * (0.18 + 0.82 * underside) * (0.24 + 0.76 * lit_rim); // 减弱云肩及背光一侧的暖边。
	float thickness = smoothstep(0.16, 0.82, cloud.a); // 不透明部分保留连续的云体厚度。
	float relief = smoothstep(0.43, 0.94, dot(cloud.rgb, LUMA)); // 由原画亮度区分凸起、云褶及背光暗面。
	float face = underside * (0.22 + 0.78 * relief) * mix(0.52, 1.0, thickness); // 云面反射沿原本的明暗分布。
	float surround = field.g * cloud_response.g; // 每个景深组分别控制环境暖光。
	float extinction = surround * (0.055 + 0.29 * face + 1.28 * rim); // 厚云顶端仍能透出原有蓝灰。
	float shadow = surround * thickness * (1.0 - underside) * mix(0.38, 0.13, relief); // 方向性的环境对比只作用于实云。
	vec3 transmitted = cloud.rgb * cloud.rgb * (1.0 - shadow) * (1.0 - extinction * vec3(0.09, 0.38, 0.77)); // 保留背光面蓝灰。
	vec3 radiance = field.r * cloud_response.r * (0.26 * face + 1.10 * rim) * direct_color(field.r); // 瞬态白热光集中于薄缘。
	vec3 cloud_scatter = mix(DISTANT_HAZE, WARM_RIM, clamp((0.51 * face + rim) * cloud_response.g, 0.0, 1.0)); // 近云薄缘更暖。
	radiance += surround * (0.07 + 0.51 * face + 1.38 * rim) * cloud_scatter; // 细暖边顺着发亮云褶出现。
	radiance += field.b * cloud_response.b * (0.06 + 0.32 * face + 0.32 * rim) * DISTANT_HAZE;
	return expose_light(transmitted, radiance);
}

// 投影只返回几何参数；内建采样器由 fragment 阶段直接读取。
void project_background(vec2 uv, out vec2 sky_uv, out vec2 terrain_uv, out float down, out float ground_weight, out float clear_air) {
	vec2 q = (world_point - VIEW_ORIGIN) / HALF_HEIGHT;
	float bank_sin = sin(view_pose.y);
	float bank_cos = cos(view_pose.y);
	vec2 banked = vec2(bank_cos * q.x - bank_sin * q.y, bank_sin * q.x + bank_cos * q.y);
	float pitch_cos = cos(view_pose.x);
	float pitch_sin = sin(view_pose.x);
	// Godot 画布 Y 向下。把虚拟相机视线还原为 Y 向上的平面坐标。
	vec3 ray = vec3(banked.x, -banked.y * pitch_cos - view_focal * pitch_sin,
			view_focal * pitch_cos - banked.y * pitch_sin);
	down = -ray.y;
	// 原画只绘制天空和远山。与地面使用同一倾角，但保留天空自己的取样比例。
	vec2 sky_direction = vec2(ray.x, -ray.y) * (BASE_FOCAL / max(ray.z, 0.55));
	vec2 sky_offset = (sky_direction - q) * HALF_HEIGHT / sky_extent;
	sky_uv = vec2(0.5, 0.534) + (uv - vec2(0.5, 0.534) + sky_offset) * vec2(0.87, 0.92);
	ground_weight = smoothstep(0.012, 0.162, down);
	// 以未取模的连续坐标计算 mip 梯度。repeat 由纹理处理，地平线处的相交长度有上限。
	float height = CAMERA_HEIGHT - clamp(view_pose.z, -56.0, 56.0) * HEIGHT_PER_HEAVE;
	float ray_scale = height / max(down, 0.048);
	terrain_uv = ground_motion.xy + ray.xz * ray_scale / terrain_extent;
	clear_air = 0.0;
	if (ground_weight > 0.0) {
		float distance_to_ground = ray_scale * length(ray);
		clear_air = exp(-distance_to_ground / 9400.0) * mix(0.46, 1.0, smoothstep(0.17, 0.65, down));
	}
}

#include "res://shaders/canvas_frame.gdshaderinc"

void fragment() {
	vec3 field = vec3(0.0); // 未发布活动点火时，无需读取额外纹理。
	if (light_field_active) {
		field = texture(light_field, game_uv(SCREEN_UV)).rgb;
	}
	vec4 paint; // 复用原画采样及 alpha，仅对有光的像素修改 RGB。
	if (cloud_only) {
		paint = texture(TEXTURE, UV);
		if (light_field_active) {
			paint.rgb = light_cloud(paint, UV, game_uv(SCREEN_UV), field);
		}
	} else {
		// 采样只在 fragment 中进行，保持原投影和光照公式。
		vec2 sky_uv;
		vec2 terrain_uv;
		float down;
		float ground_weight;
		float clear_air;
		project_background(UV, sky_uv, terrain_uv, down, ground_weight, clear_air);
		vec2 dx = dFdx(terrain_uv);
		vec2 dy = dFdy(terrain_uv);
		if (ground_weight > 0.0) {
			vec3 terrain = textureGrad(ground_plane, terrain_uv, dx, dy).rgb;
			paint = vec4(mix(ATMOSPHERE, terrain, clear_air), 1.0);
			if (ground_weight < 1.0) {
				paint = mix(texture(TEXTURE, sky_uv), paint, ground_weight);
			}
		} else {
			paint = texture(TEXTURE, sky_uv);
		}
		if (light_field_active) {
			paint.rgb = light_background(paint.rgb, field, down, ground_weight, game_uv(SCREEN_UV).y);
		}
	}
	COLOR = paint * sprite_color;
}
