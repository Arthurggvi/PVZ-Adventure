// 雪山地形绘制轮廓、行间雪线与坍塌断面，并复用冻土覆雪合成。
shader_type canvas_item;

#include "res://shaders/weather/snow_surface.gdshaderinc"
#include "res://shaders/weather/snow_ground_ridge.gdshaderinc"
#include "res://shaders/weather/snow_storm_fields.gdshaderinc"

uniform vec2 snow_ridge_weather = vec2(0.0); // 当前能见度损失、世界雪墙周期。
uniform float snow_slab_top = -2500.0; // 落下去的板块只取裂口近端的源图。
uniform float snow_slab_rim = 2500.0; // 原始棋盘纵深，超过近端边界露出裂面。
uniform vec2 snow_lane_span = vec2(0.0); // 有效战区的左右世界界线；相等时隐藏行间雪线。
uniform vec3 snow_lane_edges = vec3(0.0, 0.0, 1.0); // 展平坡面后的首末内侧行界和行距，单位为世界像素。
varying vec2 ground_world; // 当前地板片元的世界位置。
varying vec4 ground_tint; // 取边缘补色时沿用精灵的颜色和透明度。

void vertex() {
	snow_surface_uv = snow_surface_vertex(VERTEX);
	ground_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	ground_tint = COLOR;
}

// 用网格编号生成固定的裂口和岩层起伏。
float fracture_hash(vec2 cell) {
	vec3 p = fract(vec3(cell.x, cell.y, cell.x) * vec3(0.1031, 0.11369, 0.13787)); // 由网格坐标构造散列输入。
	p += vec3(dot(p, p.yzx + vec3(19.19)));
	return fract((p.x + p.y) * p.z);
}

// 只在坍塌断面处采样连续起伏。
float fracture_noise(vec2 uv) {
	vec2 cell = floor(uv); // 对应岩层起伏的网格。
	vec2 f = fract(uv); // 当前样本在网格内的位置。
	vec2 t = f * f * (3.0 - 2.0 * f); // 插值在网格边界连续。
	float a = fracture_hash(cell); // 左上角起伏。
	float b = fracture_hash(cell + vec2(1.0, 0.0)); // 右上角起伏。
	float c = fracture_hash(cell + vec2(0.0, 1.0)); // 左下角起伏。
	float d = fracture_hash(cell + vec2(1.0)); // 右下角起伏。
	return mix(mix(a, b, t.x), mix(c, d, t.x), t.y);
}

// 在相邻攻击行之间画浅亮雪线与背光细边，随地板一起下沉。
vec3 snow_lane_light(vec3 snow, float along) {
	float x = ground_world.x; // 与棋盘列界共用世界横坐标。
	if (x <= snow_lane_span.x || x >= snow_lane_span.y) {
		return snow;
	}
	float row = floor((along - snow_lane_edges.x) / snow_lane_edges.z + 0.5); // 最近的内侧行界序号。
	float edge = snow_lane_edges.x + row * snow_lane_edges.z; // 展平坡面后的行界纵深。
	if (edge < snow_lane_edges.x || edge > snow_lane_edges.y + 0.25
			|| edge <= snow_slab_top + 0.25 || edge >= snow_slab_rim - 0.25) {
		return snow;
	}
	float gap = along - edge; // 正值朝镜头，对应雪线的背光侧。
	if (abs(gap) > 12.0) {
		return snow;
	}
	float phase = x * 0.019 + edge * 0.058; // 各行固定的轻微起伏相位。
	gap += sin(phase) * 1.15 + sin(x * 0.047 - edge * 0.031) * 0.45;
	float crest = 1.0 - smoothstep(0.0, 4.4, abs(gap + 1.35)); // 迎光侧窄亮边。
	float lee = smoothstep(-0.65, 3.0, gap) * (1.0 - smoothstep(3.2, 10.4, gap)); // 背光侧稍宽的浅影。
	float ends = smoothstep(0.0, 77.0, x - snow_lane_span.x)
		* smoothstep(0.0, 87.0, snow_lane_span.y - x); // 两端在战区内淡出。
	float strength = ends * (0.86 + 0.14 * sin(phase * 0.57)); // 轻微明暗变化保留底图质感。
	return snow + (vec3(0.035, 0.042, 0.046) * crest - snow * vec3(0.077, 0.062, 0.046) * lee) * strength;
}

// 雪壳下露出有层理的深色冰岩。沿真实裂线接上碎雪和向下衰减的吹雪。
vec3 snow_fracture_face(float depth, vec3 snow) {
	vec2 rock = vec2(ground_world.x * 0.032 + depth * 0.006, depth * 0.023); // 岩层尺度与沿裂口的世界坐标。
	float variation = fracture_noise(rock); // 岩面不规则明暗。
	float layer_fold = fracture_noise(vec2(rock.x * 0.52, rock.y * 1.34 + 12.0)); // 条带偏移。
	float bedding = 0.5 + 0.5 * sin(depth * 0.24 + layer_fold * 6.2); // 冰岩的层理走向。
	float groove = smoothstep(0.81, 0.98, bedding) * smoothstep(0.16, 0.57, variation); // 间断的细暗槽。
	vec3 rock_color = mix(snow * vec3(0.67, 0.76, 0.83), vec3(0.39, 0.53, 0.66), 0.47); // 从地板底图过渡到冷灰冰岩。
	rock_color *= 0.91 + variation * 0.23 - groove * 0.14;
	float ledge = 1.0 - smoothstep(2.5, 10.0 + variation * 6.4, depth); // 断口紧邻地表的亮层。
	rock_color = mix(rock_color, min(vec3(1.0), snow * vec3(0.94, 1.04, 1.13)), ledge);
	float air = smoothstep(23.0, 185.0, depth); // 深处冰岩融入雾色。
	return mix(rock_color, SNOW_RIDGE_AIR * 0.88, air * (0.64 + layer_fold * 0.17));
}

void fragment() {
	vec4 paint = COLOR; // 原图和精灵自色。
	float brightness = max(paint.r, max(paint.g, paint.b)); // 动态粉雪的原图容量提示。
	if (!snow_has_ridge()) {
		float coverage = smoothstep(0.06, 0.42, brightness); // 无连续雪线的素材仍按原方式渲染。
		COLOR = vec4(snow_surface_color(paint.rgb / max(coverage, 0.5), brightness, 1.0), paint.a * coverage);
	} else {
		vec2 elevations = snow_ridge_projection(ground_world.x); // 同一份实测轮廓和棋盘坡面。
		float depth = ground_world.y - elevations.x; // 沿绘制方向到山脊的有符号距离。
		float along = ground_world.y - snow_ridge_descent - elevations.y; // 用当前坡面投影把行界和裂口换算到同一纵深。
		float coverage = smoothstep(-0.65, 4.9, depth); // 羽化几像素去掉硬边，不移动雪面主体。
		float rim = -1e4; // 正值表示已越过近端断口，只有坍塌时会出现。
		if (snow_slab_top > -2000.0 || snow_slab_rim < 2000.0) {
			float ragged = (fracture_noise(vec2(ground_world.x * 0.040, 4.2)) - 0.5) * 9.0; // 沿裂口的碎边偏移。
			float slab_depth = along + ragged; // 用于剪裁坠落的板块和当前地板。
			coverage *= smoothstep(snow_slab_top - 0.6, snow_slab_top + 2.1, slab_depth);
			rim = slab_depth - snow_slab_rim;
		}
		// 片元处理器用分支输出颜色，雪线以上透明以露出天空。
		if (coverage > 0.0) {
			float edge = 1.0 - smoothstep(1.0, 10.0, depth); // 只在带黑底的雪线边缘从实雪恢复颜色。
			if (edge > 0.0) {
				vec4 clean_snow = texture(TEXTURE, UV + vec2(0.0, 8.0 * TEXTURE_PIXEL_SIZE.y)) * ground_tint; // 从雪线下方取实雪颜色。
				paint = mix(paint, clean_snow, edge);
			}
			vec3 ground = rim > 0.0 ? snow_fracture_face(rim, paint.rgb)
				: snow_lane_light(snow_surface_color(paint.rgb, brightness, 1.0), along); // 在可行走的坡面上叠加行间雪线。
			if (depth < 96.0) {
				float wall = snow_wall_field(ground_world, snow_ridge_weather.y); // 与背后天幕共享的风雪遮蔽。
				ground = mix(ground, SNOW_RIDGE_AIR, snow_ridge_haze(depth, snow_ridge_weather.x, wall));
			}
			COLOR = vec4(ground, paint.a * coverage);
		} else {
			COLOR = vec4(0.0);
		}
	}
}
