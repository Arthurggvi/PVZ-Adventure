// 连续树脂地表：按实际邻格连接边缘，局部材质不读取屏幕或使用全屏后处理。
shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform vec4 joins = vec4(0.0); // left,right,up,down
uniform float clock = 0.0;
uniform float age = 0.0;
uniform float opacity = 1.0;
uniform float thick = 0.0;
uniform float solvent = 0.0;
uniform float mechanical = 0.0;
uniform float derived = 0.0;
uniform vec2 origin = vec2(0.0);
uniform vec2 extent = vec2(80.0,80.0);

float hash21(vec2 p) {
	p=fract(p*vec2(123.34,456.21));
	p+=dot(p,p+45.32);
	return fract(p.x*p.y);
}
float noise21(vec2 p) {
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
float gaussian(float x,float width) {
	float d=x/width;
	return exp(-d*d);
}

void fragment() {
	vec2 p=UV*2.0-1.0;
	vec2 world=origin+UV*extent;
	// 同一连续世界坐标用于纹理，不在每格重复相同的流纹。
	vec2 q=world/vec2(37.0,22.0);
	float n=noise21(q*1.45);
	float fine=noise21(q*4.2+vec2(7.5,2.3));
	float side_x=p.x<0.0?joins.x:joins.y;
	float side_y=p.y<0.0?joins.z:joins.w;
	vec2 limits=vec2(mix(0.84,1.27,side_x),mix(0.79,1.27,side_y));
	float radius=mix(0.46,0.045,side_x*side_y);
	float opening=smoothstep(0.0,0.37,age);
	vec2 u=abs(p)/max(0.10,0.40+opening*0.60)-limits+radius;
	float d=length(max(u,vec2(0.0)))+min(max(u.x,u.y),0.0)-radius;
	d+=(n-0.5)*0.31+(fine-0.5)*0.062;
	float coverage=1.0-smoothstep(-0.015,0.045,d);
	float depth=1.0-smoothstep(-0.64,-0.06,d);
	float rim=gaussian(d+0.05,0.038);
	float inner=gaussian(d+0.115,0.047);
	float swell=0.5+0.5*sin(q.x*2.1+q.y*3.5+n*4.2+clock*0.62);
	float broad=0.5+0.5*sin(q.x*2.7-q.y*4.1+n*2.8-clock*0.35);
	// 深色边缘、中层蜂蜜色、半透明内部和局部镜面高光。
	vec3 base=mix(vec3(0.49,0.16,0.025),vec3(0.98,0.43,0.065),0.25+0.60*depth);
	base=mix(base,vec3(0.67,0.25,0.045),thick*0.36);
	base=mix(base,vec3(0.98,0.58,0.15),solvent*0.22);
	base+=vec3(0.24,0.14,0.032)*(n-0.45);
	base+=vec3(0.12,0.075,0.018)*swell*depth;
	float highlight=pow(broad,13.0)*smoothstep(0.26,0.72,n)*depth;
	base=mix(base,vec3(1.0,0.83,0.38),inner*(0.40+0.27*n));
	base=mix(base,vec3(0.30,0.095,0.025),rim*0.55);
	base+=vec3(0.37,0.25,0.10)*highlight;
	// 包裹在胶体中的小气泡，静态种子随真实世界平移；没有粒子节点。
	vec2 tile=floor(q*1.45);
	vec2 local=fract(q*1.45)-vec2(0.5);
	float h=hash21(tile);
	vec2 b=local-vec2(h-0.5,hash21(tile+12.0)-0.5)*0.53;
	float bubble_r=0.045+h*0.105;
	float bubble=gaussian(length(b)-bubble_r,0.016)*smoothstep(0.50,0.78,h);
	float shine=gaussian(length(b+vec2(0.027,0.035))-bubble_r*0.44,0.022);
	base=mix(base,vec3(0.96,0.76,0.28),(bubble*0.34+shine*bubble*0.48)*depth);
	// 车辆粘附配方偏厚重，溶剂仍使用琥珀色系而非无关的霓虹。
	float filaments=pow(0.5+0.5*sin(q.x*7.0+q.y*1.2+n*4.0),16.0)*depth;
	base+=vec3(0.14,0.07,0.015)*filaments*mechanical;
	float alpha=coverage*opacity*opening*mix(0.83,0.91,thick)*mix(1.0,0.85,derived);
	COLOR=vec4(clamp(base,vec3(0.0),vec3(1.0)),alpha);
}
