// 雪地密集环境撞击：原始纹理、片数、速度/重力/缩放曲线，按实例共享提交。
// 不使用引擎全局TIME，暂停与寿命由原战场时钟发布。
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D splat_atlas : source_color, filter_linear, repeat_disable;
uniform sampler2D size_curve : filter_linear, repeat_disable;
uniform float lifetime = 1.0;
uniform vec2 velocity_range = vec2(50.0,80.0);
uniform vec2 gravity = vec2(0.0,100.0);
varying flat float fragment_kind;
varying flat float enabled_piece;
varying vec2 atlas_uv;
varying vec4 tint;

// 每次环境接触有独立种子，每枚碎片的方向、速度及图集索引独立抽样。
float random_piece(float seed, float index, float channel) {
	vec3 p = fract(vec3(seed,index*0.173+channel*0.137,seed+channel*0.317)*vec3(17.17,31.71,13.13));
	p += dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}

void vertex() {
	float index = floor(UV.y);
	vec2 uv = vec2(UV.x,(fract(UV.y)-0.1)/0.8);
	fragment_kind = index;
	tint = COLOR;
	float age = INSTANCE_CUSTOM.x;
	float seed = INSTANCE_CUSTOM.y;
	if (index < 0.5) {
		enabled_piece = INSTANCE_CUSTOM.z;
		atlas_uv = vec2(uv.x*0.25,uv.y);
	} else {
		float progress = clamp(age/max(lifetime,0.001),0.0,1.0);
		// 原材质disable_z=false、flatness=0、direction=+Y；必须投影三维散射而非用全速平面圆。
		float a = (random_piece(seed,index,1.0)*2.0-1.0)*PI;
		float b = (random_piece(seed,index,2.0)*2.0-1.0)*PI;
		float z = cos(b);
		z = sign(z)*sqrt(abs(z));
		vec3 spread = normalize(vec3(-sin(b),cos(a)*z,sin(a)*z));
		float speed = mix(velocity_range.x,velocity_range.y,random_piece(seed,index,3.0));
		vec2 velocity = spread.xy*speed;
		float size = texture(size_curve,vec2(progress,0.5)).r;
		VERTEX = VERTEX*size+velocity*age+gravity*(0.5*age*age);
		float frame = min(2.0,floor(random_piece(seed,index,4.0)*3.0));
		atlas_uv = vec2((uv.x+frame)/3.0,uv.y);
		enabled_piece = float(age < lifetime);
	}
	// 已过期片元不再占用可见覆盖；保留剩余真实接触的几何。
	enabled_piece *= INSTANCE_CUSTOM.w; // 准备阶段的透明实例只编译实际绘制管线。
	if (enabled_piece < 0.5) { VERTEX = vec2(0.0); }
}

void fragment() {
	vec4 sample_color = fragment_kind < 0.5 ? texture(splat_atlas,atlas_uv) : texture(TEXTURE,atlas_uv);
	COLOR = sample_color*tint*enabled_piece;
}
