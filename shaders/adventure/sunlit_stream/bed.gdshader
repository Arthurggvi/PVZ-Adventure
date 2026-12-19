// 可连续前进的河床，起伏、水草、光束、鱼和水面共用米制坐标。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"

uniform sampler2D gravel : source_color, filter_linear_mipmap, repeat_disable; // 砾石底质。
varying vec3 world; // 河床表面。
varying float light; // 从树冠到河底的光。

void vertex() {
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	world = project_grid(world,VERTEX.xz/vec2(15.,19.5),PROJECTION_MATRIX,INV_VIEW_MATRIX,CAMERA_POSITION_WORLD,1.29);
	vec2 p = world.xz+vec2(travel,0.); // 固定在地面的坐标。
	float h = bed_relief(p); // 小片沙洲与沟槽。
	world.y += h;
	VERTEX = world-MODEL_MATRIX[3].xyz;
	light = clearing(world);
}
void fragment() {
	vec2 uv = (world.xz+vec2(travel,0.))*vec2(.079,.118)+vec2(.28,.5); // 真实底质的平面坐标。
	vec3 stone = texture(gravel,fold(uv),.9).rgb; // 水下扩散预滤波。
	float sun = focus_sun(world.xz+vec2(.21,-.33)*world.y,-world.y); // 河床接收的几何聚光强度。
	vec3 normal = normalize(cross(dFdy(world),dFdx(world))); // 朝上照度，表面法线。
	float top = clamp(.82-abs(normal.x)*.64+normal.z*.27,.25,1.); // 沟槽遮挡的近似。
	vec3 ambient = vec3(.018,.13,.155) + vec3(.074,.195,.202)*light; // 水中散射。
	vec3 pool = ambient+stone*vec3(.89,.93,.79)*(.22+top*light*(.65+.65*sun)); // 水上视角的通透底色。
	if (CAMERA_POSITION_WORLD.y<.41) {
		float wet = 1.-smoothstep(-.126,.41,CAMERA_POSITION_WORLD.y); // 贴水之后的曝光。
		vec3 near = texture(gravel,fold(uv*2.64)).rgb; // 近摄河床的细碎砂砾。
		vec3 bank = mix(stone,near,.73)*(.532+top*light*(.63+.34*min(2.9,sun))); // 限制水下焦散的强度。
		pool = in_water(mix(pool,bank,wet),world,CAMERA_POSITION_WORLD);
	}
	ALBEDO = skylight(pool,light);
}
