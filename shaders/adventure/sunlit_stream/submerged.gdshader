// 河槽中的圆石与沉水草。草根跟河床绑定，草尖的相位和偏角沿叶片长度增长。
shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_disable; // 卵石背面的细小青苔与水蚀砂点。
varying vec3 point; // 在水下的位置。
varying float light; // 林下照度。
varying float part; // 0 岩石，1 草叶，2 贴河底的细碎砂砾。
void vertex() {
	part=UV2.x;
	float s=UV2.y; // 距离草根的归一化弧长。
	if (part>1.5) {
		VERTEX.y += bed_relief(VERTEX.xz+vec2(travel,.0))+.002;
	} else if(part>.5) {
		float a = .88*seconds-5.*VERTEX.x+VERTEX.z; // 掠过的涡流。
		float force = s*s*.089; // 叶尖摆动强度，根部不移动。
		VERTEX.x += force*(.62+.47*cos(a));
		VERTEX.z += force*sin(a+4.*s);
		VERTEX.y += force*sin(1.42*a+s*2.);
	}
	point=VERTEX;
	light=clearing(point);
}
void fragment() {
	float spread = focus_sun(point.xz+vec2(.21,-.33)*point.y,-point.y); // 焦散落点。
	float exposed=abs(dot(normalize(NORMAL),normalize(vec3(.4,.7,.4)))); // 石面或水草朝光面。
	vec3 pigment=COLOR.rgb; // 砾石和水草各自的固有色。
	if (part>.5 && part<1.5) {
		float ribs = .23*smoothstep(.77,.998,cos(28.6*UV.y+.113*sin(16.*UV.x))); // 水草的平行叶脉。
		pigment *= .39+.92*UV.x+.16*cos(21.*UV.y)+ribs;
		pigment += vec3(.13,.26,.054)*pow(abs(UV.y),4.)*UV.x;
	} else {
		vec2 uv=fold((point.xz+vec2(travel,point.y*.53))*.67); // 卵石在水底固定的材质坐标。
		pigment*=.48+texture(grain,uv).rgb*1.06+.084*sin(point.x*73.+point.z*7.)*sin(point.z*41.);
		pigment*=.66+.52*smoothstep(.19,.86,UV.y);
		if (part>1.5) {
			float contact = max(.0,point.y+.96-bed_relief(point.xz+vec2(travel,.0))); // 沙砾从冲积层里露出的高度。
			pigment *= .624+.41*smoothstep(.0,.027,contact);
			pigment += vec3(.067,.043,.016)*smoothstep(.0,.08,contact);
		}
	}
	float wisp = 1.-smoothstep(.02,.4,CAMERA_POSITION_WORLD.y); // 下潜后增加水体漫射照度。
	float leaf = step(.5,part)*(1.-step(1.5,part)); // 限定在草叶的薄边。
	vec3 direct = pigment*(.177+wisp*.21+light*(.36+.57*exposed)*(.54+.49*spread)); // 朝光面的直接照明。
	direct += wisp*(.18+.46*light)*leaf*vec3(.316,.402,.06)*pow(clamp(UV.x,.0,1.),1.6);
	vec3 shade = mix(direct,vec3(.013,.16,.185),min(.68,-point.y*.42)); // 草根比叶稍暗。
	ALBEDO=skylight(in_water(shade,point,CAMERA_POSITION_WORLD),light);
}
