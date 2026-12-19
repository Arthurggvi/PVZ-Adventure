shader_type canvas_item;
render_mode unshaded,blend_add;
#include "beam_optics.gdshaderinc"

// 镜头射线和圆锥求交。以焦平面为参数零点减少相减误差，在甲板背面与灯口后方截断光路。
// 返回可见厚度、横截面相对距离、沿程进度和雾的取样位置。
vec4 chord(vec3 origin,vec3 ray,vec3 axis,float k){
	vec3 offset=origin-emitter_m;
	float along=dot(offset,axis);
	float pitch=dot(ray,axis);
	vec3 radial=offset-along*axis;
	vec3 transverse=ray-pitch*axis;
	float radius=PUPIL+along*k;
	float a=max(dot(transverse,transverse)-k*k*pitch*pitch,.001);
	float b=dot(radial,transverse)-k*pitch*radius;
	float mid=-b/a;
	float z=along+mid*pitch;
	float r=max(PUPIL*.6,PUPIL+k*z);
	vec3 nearest=radial+transverse*mid;
	float u=length(nearest)/r;
	float half_path=sqrt(max(0.,1.-u*u)/a)*r;
	float start=mid-half_path;
	float stop=min(0.,mid+half_path);
	float sample_t=(start+stop)*.5;
	float depth=max(0.,stop-start)*length(ray)/(2.*r);
	float cap=smoothstep(-.065,.12,z);
	return vec4(clamp(depth,0.,1.32)*cap,u,z/max(.1,length(focus_m.xyz-emitter_m)),min(.0,sample_t));
}

void fragment(){
	vec3 surface=on_plane(eye_ray);
	vec4 volume=chord(surface,eye_ray,axis_m,slope);
	float t=light.z;
	float hit=light.w;
	float kind=mark.w;
	float u=volume.y;
	float z=clamp(volume.z,0.,1.);
	float r=max(1.,light.x);
	float lower=length(at-track.zw)/r;
	float reach=1.-smoothstep(1.78,2.51,lower)*smoothstep(.95,1.12,volume.z);
	vec3 sample_m=surface+eye_ray*volume.w;
	// 同一团雾通过交错的两束灯时只改变亮度与色温，风向、尺度、流速不跟着灯转。
	vec2 wind=vec2(t*1.43,-t*.33);
	vec2 flow=sample_m.xy+sample_m.z*vec2(-.48,.51);
	float cloud=billow(flow*vec2(.43,.86)-wind*.49);
	float eddy=billow(flow*vec2(1.27,2.08)-wind*.91+cloud*.49);
	float density=.39+.78*cloud+.49*eddy;
	float neck=1./(.32+z*1.76);
	float hot=exp(-u*u*3.04);
	float body=volume.x*reach;
	float veil=body*(.372+.19*hot)*neck*density;
	float spill=exp(-u*u*1.19)*smoothstep(-.01,.041,volume.z)*(1.-smoothstep(.86,1.055,volume.z));
	// 光束越靠近菲涅尔镜片越白，远处由滤色片主色和雨雾接管。
	vec3 dye=hue.rgb;
	vec3 lamp=mix(dye,vec3(1.),.69);
	vec3 core=mix(dye,lamp,.061+.67*exp(-z*5.68)+.086*hot);
	float strength=kind<-.5?.71:1.;
	vec3 rgb=core*veil*(1.+.23*pulse.x+.28*hit)+dye*spill*(.084+.143*cloud);
	float travel=.0;
	if(pulse.w<.5 && body>.001){
		vec2 fall=kind==3.?vec2(-.078,1.52):vec2(.284,8.13);
		float speed=kind==3.?-719.:946.;
		travel=rain_at(at,t,fall,vec2(9.,86.),speed,.167);
		float fine=rain_at(at,t,fall*.89,vec2(16.,97.),speed*.71,.113);
		rgb+=lamp*body*(travel*1.66+fine*.93)*(.71+.71*eddy);
	}
	vec2 local=(at-track.zw)/r;
	float mist=exp(-1.17*local.x*local.x-abs(local.y+.42)*1.44)*smoothstep(-.68,.06,-local.y);
	float steam=mist*cloud*(.35+eddy);
	rgb+=dye*steam*.29;
	if(kind==0.){
		// 末拍在紫色光束中逐渐聚焦，爆发前白芯收窄。
		float focus=exp(-u*u*(2.+mark.z*6.));
		rgb+=mix(dye,lamp,.26)*body*focus*mark.z*(.29+.17*sin(pulse.z*15.));
	}else if(kind==1.){
		// 燃烧的高色温灯芯越过水膜，后方留下被照亮的蒸汽。
		rgb+=lamp*body*.29*exp(-u*u*10.)+dye*(steam*.62+body*.095);
	}else if(kind==2.){
		// 召唤前背光从光斑深处打开，光中先看到升腾的金色雨点。
		float opening=exp(-2.3*local.x*local.x-1.07*abs(local.y+1.16));
		rgb+=lamp*opening*hit*(.35+.81*eddy)*body+dye*steam*.39;
	}else if(kind==3.){
		// 靛蓝灯重启时由下向上照亮逆行的雨。
		rgb+=vec3(.16,.68,1.)*body*(travel+.43*glow(z-hit,.12));
	}else if(kind==4.){
		rgb+=dye*body*(.07+.18*glow(z-fract(t*.69),.062))*eddy;
	}
	// 灯罩边缘散射与镜片横向衍射固定在真实镜头位置，开闸时有一次短暂过曝。
	vec2 d=at-track.xy;
	float distance_px=length(d);
	float bloom=(1.57*glow(distance_px,9.)+.48*glow(distance_px,27.))*(1.-smoothstep(64.,86.,distance_px));
	float flare=glow(d.y,1.68)*glow(d.x,32.)*(1.-smoothstep(64.,86.,abs(d.x)));
	vec3 lens=(lamp*(bloom+.77*flare)+vec3(1.63)*exp(-dot(d,d)*.021))*(1.+.31*pulse.x+hit*.65);
	// 压住高曝光肩部，交叉的光仍能保留各自的颜色，只有发光镜片允许过曝。
	float peak=max(rgb.r,max(rgb.g,rgb.b))*light.y;
	rgb/=1.+.68*max(peak-.46,.0);
	COLOR=vec4(rgb*strength+lens,light.y*(1.-.17*pulse.w));
}
