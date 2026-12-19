// 统一投影的湿路：只反射明确的发光表面，不从成品背景猜测亮区。
shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/adventure/midnight_city/city_overflight.gdshaderinc"
uniform sampler2D frontage : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skyline : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D middle_glow : source_color, filter_linear, repeat_enable;
uniform sampler2D street_glow : source_color, filter_linear, repeat_enable;
uniform sampler2D street_light : source_color, filter_linear, repeat_enable;
uniform sampler2D tarmac : source_color, filter_linear_mipmap, repeat_enable;
uniform float travel = 0.0;
uniform vec4 projection = vec4(0.375,1.15,390.0,800.0);
uniform float road_center_x = 670.0;
uniform vec2 search_pool = vec2(-2000.0);
uniform vec2 screen_center = vec2(-2000.0);
uniform float street_width = 4096.0;
uniform float street_period = 4096.0;
uniform float street_phase = 0.0;
uniform float horizon_offset = 0.0;
uniform float middle_phase = 0.0;
uniform float bridge_origin = 0.0;
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

vec3 reflected(sampler2D source, float x, float y, float spread, float mip) {
	// 水膜为沿视线拉伸的粗糙反射，而不是清晰的倒立大楼。
	return textureLod(source, vec2(x, y), mip).rgb * 0.60 +
		(textureLod(source, vec2(x-spread,y),mip).rgb +
		 textureLod(source, vec2(x+spread,y),mip).rgb) * 0.20;
}
void fragment() {
	float depth = clamp((world.y-projection.z)/(projection.w-projection.z),0.0,1.0);
	float scale = mix(projection.x,projection.y,depth);
	float plane_y = (1.0/projection.x-1.0/scale)/(1.0/projection.x-1.0/projection.y);
	vec2 ground = vec2((world.x-road_center_x)/scale-travel,plane_y*1030.0);
	vec3 grain = texture(tarmac, ground / vec2(480.0,390.0)).rgb;
	float grit = dot(grain,vec3(0.28,0.49,0.23));
	vec3 asphalt = vec3(0.019,0.025,0.038) + grain * 0.52;
	float stripe_y = abs(fract(plane_y * 6.0 + 0.5) - 0.5);
	float aa = max(fwidth(plane_y * 6.0), 0.003);
	float stripe = (1.0 - smoothstep(0.009,0.009+aa,stripe_y))
		* smoothstep(0.003,0.022,plane_y) * (1.0-smoothstep(0.978,0.997,plane_y));
	float dash = abs(fract(ground.x / 245.0 + 0.5) - 0.5);
	asphalt += vec3(0.33,0.34,0.35)*stripe*(1.0-smoothstep(0.19,0.20,dash));
	float breakup = texture(tarmac,ground/vec2(860.0,450.0)).r;
	float water = smoothstep(0.08,0.33,breakup + 0.11*sin(ground.x*0.009+ground.y*0.025));
	float ripple = (sin(world.y*0.76+ground.x*0.012)+sin(ground.y*0.53+ground.x*0.06))*(1.5+depth*5.0);
	float rx = world.x + ripple + (breakup-0.1)*46.0;
	// The exact same horizontal phase as each architectural plane.
	float y = clamp(1.0 - pow(depth,0.76)*0.52,0.01,0.997);
	float rough = mix(4.1,2.1,water) + depth*1.8;
	vec3 street = reflected(frontage,(rx-street_phase)/street_width,y,0.002+depth*0.003,rough);
	vec3 middle = texture(middle_glow,vec2((rx-middle_phase)/3072.0,y)).rgb;
	vec3 local_glow = texture(street_glow,vec2((rx-street_phase)/street_width,y)).rgb;
	vec3 far_light = textureLod(skyline,vec2((rx-horizon_offset)/2048.0,y),rough+1.5).rgb;
	vec3 local = texture(street_light,vec2((world.x-street_phase)/street_period,0.5)).rgb;
	float streak = 0.58 + 0.55 * smoothstep(0.09,0.37,breakup) + 0.10 * sin(ground.y*0.18 + breakup*19.0);
	float fade = exp(-depth*1.75);
	vec3 radiance = street*1.20+middle*0.27+far_light*0.12+local_glow*0.35;
	asphalt += (radiance*streak*(0.42+water*0.80) + local*0.28) * fade;
	// 高架的遮挡作用同时作用于路面及反射光。
	float bridge_x = mod(world.x-bridge_origin+45.0+depth*50.0,3680.0)-45.0;
	float shade = smoothstep(-38.0,38.0,bridge_x)*(1.0-smoothstep(865.0,954.0,bridge_x));
	asphalt *= 1.0-shade*(0.31+0.09*cos(bridge_x/112.0*6.283));
	asphalt *= 1.0-rotor_penumbra(world,vec2(69.0,30.0),vec2(1.29,1.03));
	vec2 wall_offset = (world-vec2(screen_center.x,445.0))/vec2(163.0,132.0);
	asphalt += vec3(0.08,0.19,0.23)*exp(-dot(wall_offset,wall_offset))*streak;
	vec2 spot_offset = (world-search_pool)/vec2(86.0,29.0);
	asphalt += vec3(0.36,0.45,0.53)*exp(-dot(spot_offset,spot_offset))*(0.5+grit);
	COLOR = vec4(asphalt,1.0);
}
