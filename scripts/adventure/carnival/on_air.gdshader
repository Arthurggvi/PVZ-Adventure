// 大屏的双色裁纸、光斑与几个由信号台直接切入的片源，按导播时钟运行。
shader_type canvas_item;
render_mode unshaded;

uniform float clock; // 转播秒数，噪点与横向错位使用不同帧率。
uniform float pressure; // 局部反光，只让玻璃后的主色在节拍上生亮。
uniform int mode; // 0 直播，1 测试卡，2 断讯，3 黑白印刷。
uniform float late; // 两幕之间的色温选择。
uniform float glitch; // 播出事故的瞬时干扰量，正常转播归零。
uniform vec4 base_color : source_color = vec4(0.13,0.05,0.14,1.0); // 节目底色。
uniform vec4 ray_color : source_color = vec4(0.41,0.08,0.22,1.0); // 第二套印刷色，供扇形裁纸使用。
uniform vec2 pole = vec2(0.706,0.52); // 放射中心，随特写构图移动。

// 对离散的位置和帧号 p 生成固定噪点。
float hash(vec2 p){
	vec3 p3=fract(vec3(p.xyx)*0.1031); // 将二维信号打散到三个通道。
	p3+=dot(p3,p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}
void fragment(){
	vec2 uv = UV; // 原始玻璃坐标，事故时才按行扭动。
	float noise = hash(floor(uv*vec2(580.0,180.0))+floor(clock*24.0)); // 每秒 24 次的细颗粒采样。
	uv.x += (hash(vec2(floor(clock*16.0),floor(uv.y*14.0)))-0.5)*glitch*0.3;
	vec2 p = (uv-pole)*vec2(3.95,1.0); // 校正扁长画幅后相对放射中心的位置。
	vec2 q = (uv-0.5)*vec2(1.26,1.0); // 玻璃暗角使用独立的正中心。
	float t = clock * PI * 0.25; // 两小节缓缓转一面滤镜。
	float rays = sin(atan(p.y,p.x)*6.0-t); // 六块大扇面，避开人脸和嘴片。
	float div = smoothstep(-0.034,0.034,rays); // 裁纸的明暗边。
	float radius = length(p); // 发光的亮斑。
	vec3 c = mix(base_color.rgb,ray_color.rgb,0.23+div*0.22+0.27*pressure); // 双色胶版。
	c += (1.0-smoothstep(0.71,0.76,radius))*mix(vec3(0.07,0.16,0.22),vec3(0.38,0.033,0.084),late);
	if (mode==1){
		float x = floor(uv.x*7.0); // 七根彩条的序号，下面另画灰阶。
		c = vec3(0.88);
		if(x==1.0){c=vec3(0.95,0.81,0.04);}
		else if(x==2.0){c=vec3(0.04,0.75,0.87);}
		else if(x==3.0){c=vec3(0.08,0.66,0.35);}
		else if(x==4.0){c=vec3(0.89,0.08,0.49);}
		else if(x==5.0){c=vec3(0.86,0.09,0.15);}
		else if(x==6.0){c=vec3(0.09,0.25,0.68);}
		if(uv.y>0.68){c=vec3(0.021,0.024,0.05)+vec3(fract(x*0.52))*0.54;}
		if(uv.y>0.79){c=vec3(floor(uv.x*9.0)/10.0);}
		c = mix(c,vec3(noise),glitch*0.6+0.06);
	} else if (mode==2) {
		c=vec3(0.012,0.009,0.018)+noise*0.014;
	} else if (mode==3) {
		c=vec3(dot(c,vec3(0.299,0.587,0.114)))*vec3(1.08,1.03,0.98);
	}
	c *= 1.0-smoothstep(0.34,0.86,length(q))*0.79;
	c *= 0.99+0.01*sin(uv.y*441.0+clock*3.0);
	c += (noise-0.5)*0.015;
	COLOR=vec4(clamp(c,vec3(0.0),vec3(1.0)),1.0);
}
