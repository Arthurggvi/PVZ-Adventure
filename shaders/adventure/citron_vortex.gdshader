// Local accretion flow. No screen readback; the field is a bounded transparent quad.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform float age = 0.0;
uniform float lifetime = 5.0;
uniform float seed_phase = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
float gauss(float x, float w) { float d=x/w; return exp(-d*d); }
vec4 over(vec4 dst, vec3 rgb, float opacity) {
	float a = clamp(opacity, 0.0, 1.0);
	return vec4(rgb*a + dst.rgb*(1.0-a), a+dst.a*(1.0-a));
}

void fragment() {
	float open = smoothstep(0.0,0.19,age);
	float close = smoothstep(0.0,0.40,lifetime-age);
	float expansion = max(0.02,(0.55+0.45*open)*close);
	vec2 p = (UV-0.5)*2.0/expansion;
	float r = length(p);
	float angle = atan(p.y,p.x);
	float fade = open*close*(1.0-smoothstep(0.82,1.0,r));
	float theta = angle + seed_phase;
	float n = noise21(p*9.0 + vec2(age*0.5,-age*0.3))*0.70 + noise21(p*22.0-vec2(age*0.55))*0.30;
	float spiral = theta*3.0 + 11.0*log(max(r,0.13)) + age*5.2 + (n-0.5)*1.4;
	float tendril = pow(0.5+0.5*sin(spiral),6.0);
	float fine = pow(0.5+0.5*sin(spiral*2.1+theta*4.0+n*4.0),15.0);
	float band = smoothstep(0.24,0.36,r)*(1.0-smoothstep(0.52,0.94,r));
	float pulse = pow(max(0.0,cos(age*6.283185)),13.0);
	vec4 c = vec4(0.0);
	c = over(c, vec3(0.025,0.012,0.105),gauss(r-0.39,0.36)*0.62*fade);
	c = over(c, vec3(0.19,0.12,0.75),band*(0.12+0.42*tendril)*fade);
	c = over(c, vec3(0.13,0.63,1.0),band*(tendril*0.80+fine*0.20)*fade);
	c = over(c, vec3(0.66,0.91,1.0),band*fine*(0.28+0.36*n)*fade);
	// Inclined accretion disk, brighter on the approaching side.
	vec2 d = mat2(vec2(0.94,0.342),vec2(-0.342,0.94))*p;
	float disk = length(d*vec2(1.0,2.5));
	float stream = gauss(disk-(0.55+0.017*sin(theta*9.0+age*4.0)),0.047);
	float doppler = 0.37+0.63*smoothstep(-0.6,0.55,d.x);
	c = over(c,vec3(0.36,0.19,0.95),gauss(disk-0.55,0.16)*0.28*fade);
	c = over(c,vec3(0.25,0.76,1.0),stream*doppler*0.88*fade);
	// A truly dark event horizon, narrow white photon ring and asymmetrical lens halo.
	float edge = 0.24+0.006*sin(theta*5.0+age*3.0);
	c = over(c,vec3(0.003,0.002,0.018),(1.0-smoothstep(edge-0.025,edge+0.014,r))*0.99*fade);
	c = over(c,vec3(0.34,0.23,1.0),gauss(r-edge,0.086)*0.52*fade);
	c = over(c,vec3(0.18,0.82,1.0),gauss(r-edge-0.016,0.033)*0.83*fade);
	c = over(c,vec3(0.97,0.99,1.0),gauss(r-edge-0.007,0.011)*(0.80+0.18*cos(theta-age*2.0))*fade);
	// Infalling luminous grains, advected in polar coordinates without particle nodes.
	float sector=fract((theta+age*0.52)/6.2831853)*32.0;
	float id=floor(sector);
	float variation=hash21(vec2(id,seed_phase));
	float travel=fract(variation-age*(0.32+variation*0.28));
	float grain_r=mix(0.29,0.93,travel);
	float grain=gauss(r-grain_r,0.018+variation*0.007)*gauss(fract(sector)-0.5,0.105);
	c = over(c,vec3(0.58,0.88,1.0),grain*(0.26+variation*0.67)*fade);
	c = over(c,vec3(0.32,0.75,1.0),gauss(r-0.49,0.034)*pulse*0.65*fade);
	COLOR = c;
}
