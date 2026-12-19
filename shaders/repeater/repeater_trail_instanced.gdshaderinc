// 原有双发尾迹的直线路径实例化。实际头尾距离由真实历史提供，曲线在GPU按原公式展开。
uniform bool glow_layer=false;
uniform int style=0; // 0 普通,1 晨星,2 辉夜,3 派生,4 地狱
uniform int quality=0;
uniform float plain_halo=19.0;
uniform vec4 middle_tint : source_color;
uniform vec4 light_tint : source_color;
varying vec4 paint;
varying vec2 halo_coord;
varying float is_halo;
const float PI_=3.14159265359;
const float TAU_=6.28318530718;
vec2 rotate_p(vec2 p,float angle){
	float c=cos(angle),s=sin(angle);
	return vec2(c*p.x-s*p.y,s*p.x+c*p.y);
}
float smooth5(float value){
	float t=clamp(value,0.0,1.0);
	return t*t*t*(t*(t*6.0-15.0)+10.0);
}
vec2 wave_point(float u,float length_,float age,float phase,float amplitude,float width,float side){
	float w=sin(u*TAU_*1.45-age*14.0+phase)*amplitude*sin(u*PI_);
	float slope=amplitude*(cos(u*TAU_*1.45-age*14.0+phase)*TAU_*1.45*sin(u*PI_)+sin(u*TAU_*1.45-age*14.0+phase)*PI_*cos(u*PI_));
	vec2 normal=normalize(vec2(-slope,max(length_,0.001)));
	float taper=pow(u,0.72)*(0.80+0.20*sin(u*PI_));
	return vec2((u-1.0)*length_,w)+normal*width*taper*side;
}
void vertex(){
	float age=INSTANCE_CUSTOM.x,phase=INSTANCE_CUSTOM.y,L=INSTANCE_CUSTOM.z;
	bool live=INSTANCE_CUSTOM.w>0.0;
	bool daughter=style==3;
	bool celestial=style>=1&&style<=3;
	bool ornate=style!=0;
	float role=UV.y,u=VERTEX.x,side=VERTEX.y;
	vec2 point=VERTEX;
	vec4 c=vec4(0.0);
	float onset=smooth5(age/(ornate?0.08:0.07));
	vec4 shine=celestial?vec4(1.0,0.86,0.55,onset*0.64):vec4(1.0,0.46,0.15,onset*0.64);
	if(style==2)shine=vec4(0.51,0.85,1.0,onset*0.69);
	is_halo=0.0;
	halo_coord=vec2(0.0);
	if(!glow_layer){
		if(role<3.0){
			if(!ornate){
				if(role<0.5){
					point=vec2((u-1.0)*L,side*(0.5+2.0*u));
					c=vec4(middle_tint.rgb,u*u*0.42);
				}
			}else{
				float width=daughter?5.0:(celestial?9.5:12.0);
				vec4 tail=celestial?vec4(0.055,0.025,0.13,0.0):vec4(0.11,0.016,0.025,0.0);
				vec4 head=celestial?vec4(0.22,0.10,0.48,0.62):vec4(0.28,0.025,0.065,0.73);
				if(role>0.5&&role<1.5){
					width*=0.56;
					tail=celestial?vec4(0.28,0.15,0.76,0.0):vec4(0.58,0.04,0.08,0.0);
					head=celestial?vec4(0.45,0.65,0.96,0.62):vec4(1.0,0.28,0.055,0.78);
					if(daughter){tail=vec4(middle_tint.rgb,0.0);head=vec4(mix(light_tint.rgb,vec3(0.45,0.65,0.96),0.28),0.62);}
				}else if(role>1.5){
					width*=0.16;
					head=celestial?vec4(1.0,0.84,0.47,0.82):vec4(1.0,0.79,0.30,0.88);
					if(style==2)head=vec4(0.67,0.91,1.0,0.84);
					tail=vec4(head.rgb,0.0);
				}
				point=wave_point(u,L,age,phase,celestial?1.2:2.8,width,side);
				c=mix(tail,head,u);
			}
			if(L<0.05)c.a=0.0;
		}else if(role<3.5&&live&&(style==1||style==2)){
			float angle=u*TAU_*0.72+age*2.7+phase;
			vec2 center=vec2(cos(angle)*19.0,sin(angle)*6.5);
			vec2 normal=normalize(vec2(cos(angle)*6.5,sin(angle)*19.0));
			point=rotate_p(center+normal*side*1.25,-0.55);
			c=vec4(0.23,0.12,0.43,0.78);
		}
	}else{
		if(role<2.0){
			if(!ornate&&role<0.5){
				point=vec2((u-1.0)*L,side*(0.6+0.9*u));
				c=vec4(light_tint.rgb,u*u*0.22);
			}else if(ornate&&(role<0.5||(!daughter&&quality!=2))){
				vec4 hue=celestial&&role<0.5?vec4(0.42,0.64,1.0,0.40):shine;
				point=wave_point(u,L,age,phase+role*PI_,celestial?4.0:6.0,daughter?0.75:1.1,side);
				c=vec4(hue.rgb,hue.a*u);
			}
			if(L<0.05)c.a=0.0;
		}else if(role<2.5&&live){
			halo_coord=VERTEX;
			is_halo=1.0;
			vec2 size_=ornate?(daughter?vec2(15.0,13.0):vec2(24.0,17.0)):vec2(plain_halo);
			point=VERTEX*size_;
			float pulse=0.85+0.15*sin(age*6.0);
			c=ornate?vec4(shine.rgb,onset*0.24):vec4(light_tint.rgb,0.24*onset*pulse);
		}else if(role<3.5&&live&&celestial){
			point=rotate_p(VERTEX*(daughter?9.0:16.0),age*0.12);
			c=vec4(style==2?vec3(0.72,0.94,1.0):vec3(1.0,0.91,0.67),onset*(daughter?0.58:0.76));
		}else if(role<4.5&&live&&style==2){
			point=rotate_p(VERTEX*10.0,PI_*0.25-age*0.18);
			c=vec4(0.45,0.58,1.0,onset*0.42);
		}else if(role<5.5&&live&&(style==1||style==2)){
			float angle=u*TAU_*0.72+age*2.7+phase;
			point=rotate_p(vec2(cos(angle)*19.0,sin(angle)*6.5)+normalize(vec2(cos(angle)*6.5,sin(angle)*19.0))*side*0.425,-0.55);
			c=vec4(0.60,0.76,1.0,onset*0.46);
		}else if(role>=6.0&&role<10.0&&celestial&&L>0.05){
			float i=role-6.0;
			if(i<2.0||(!daughter&&quality==0)){
				float unit=0.18+i*0.19;
				float p=phase+i*2.73;
				float pulse=pow(0.5+0.5*sin(age*9.0+p),3.0);
				point=vec2((unit-1.0)*L,sin(age*4.0+p)*(6.0+unit*7.0))+rotate_p(VERTEX*(1.5+pulse*(daughter?2.0:3.2)),p);
				c=vec4(0.73,0.83,1.0,unit*pulse*0.78);
			}
		}else if(role>=10.0&&role<14.0&&style==4&&L>0.05){
			float i=role-10.0;
			if(i<2.0||quality==0){
				float unit=0.18+i*0.19,p=phase+i*2.73;
				float pulse=pow(0.5+0.5*sin(age*9.0+p),3.0);
				point=vec2((unit-1.0)*L+VERTEX.x*0.575,sin(age*4.0+p)*(6.0+unit*7.0)-VERTEX.y*(2.0+pulse*3.0));
				c=vec4(1.0,0.49+pulse*0.25,0.12,unit*pulse*0.85);
			}
		}else if(role>=14.0&&live&&style==4){
			point=vec2(mix(-9.0,5.0,u),side);
			c=vec4(1.0,0.81,0.38,onset*0.74);
		}
	}
	VERTEX=point;
	paint=vec4(c.rgb,c.a*COLOR.a);
}
void fragment(){
	vec4 result=paint;
	if(is_halo>0.5){
		float r=length(halo_coord);
		float a=r<0.26?mix(0.9,0.40,r/0.26):(r<0.65?mix(0.40,0.08,(r-0.26)/0.39):mix(0.08,0.0,clamp((r-0.65)/0.35,0.0,1.0)));
		result.a*=a;
	}
	COLOR=result;
}
