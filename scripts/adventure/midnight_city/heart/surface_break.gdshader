shader_type canvas_item;
render_mode unshaded,blend_add;

#include "rain_lens.gdshaderinc"

// 真实命中的脚点、时间和技能序号。只在水膜与雨汽上成像，人物始终能挡住后面的喷流。
uniform vec4 origin;
uniform float quiet;
varying vec2 deck_point;

void vertex(){
	deck_point=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;
}

float band_at(float d,float w){
	return exp(-abs(d)/w);
}

void fragment(){
	vec2 p=deck_point-origin.xy;
	float age=origin.z;
	float id=origin.w;
	bool support=id>4.5;
	bool blast=id<.5||support;
	bool gold=id>1.5 && id<2.5;
	float duration=blast?1.14:(gold?.75:.59);
	float t=clamp(age/duration,.0,1.);
	float power=pow(1.-t,1.46);
	float open=1.-pow(1.-t,4.);
	float radius=blast?154.:(gold?62.:81.);
	float x=p.x-.063*p.y;
	vec2 film=vec2(x,p.y*1.91);
	float d=length(film);
	float phi=atan(film.y,film.x+.001);
	vec2 base=origin.xy*.1;
	float rough=billow(base+p*vec2(.08,.71)+vec2(age,age*3.09));
	float chop=billow(base+p*vec2(.068,.159)+vec2(-age*2.71,age*3.04));
	float wave=(gold||blast)?open:1.-open;
	float r=wave*radius;
	float offset=d-r+(rough-.5)*9.;
	float foam=.14+.81*chop+.37*rough;
	float ring=band_at(offset,1.39+rough*2.96);
	float caustic=band_at(offset+.12*r,5.8)*(.27+.53*rough);
	float forward=band_at(d/radius,.76)*rough;
	float jet=band_at(x,11.+rough*23.)*band_at(p.y-8.,25.);
	vec3 tint=blast?vec3(.689,.14,1.):(gold?vec3(1.,.57,.17):vec3(.147,.333,1.));
	if(support)tint=vec3(1.,.374,.087);
	vec3 hot=mix(tint,vec3(.95,1.,1.),.79);
	vec3 rgb=(tint*(.59*caustic+forward*.83+ring*.77)+hot*ring*.89)*foam;
	rgb+=hot*jet*rough*.83;
	// 冲击圈在灯光背面扬起水幕，水珠随风向车尾划开。
	float up=-p.y;
	float turn=sin(phi*17.+chop*9.+base.y);
	float scattered=mix(1.,foam+turn*.22,1.-quiet);
	float elevation=sin(PI*sqrt(t));
	float above=smoothstep(-11.,12.,up);
	float heat=exp(-t*8.9);
	float wind=x+.17*up;
	float cloud=billow(vec2(wind*.071,up*.051-age*3.18)+base);
	float water=0.;
	if(quiet<.5){
		water=rain_at(p,age,vec2(.221,1.65),vec2(7.,46.),blast?-312.:-514.,.23);
	}
	if(blast){
		float rim=band_at(offset-4.+elevation*17.,14.);
		float opening=band_at(wind,14.+53.*elevation)*band_at(up-57.*elevation,22.+elevation*58.);
		float impact=band_at(up,3.+4.*heat)*band_at(x,66.+51.*heat);
		float curl=abs(wind)-r*.64+.39*up+12.*(chop-.5);
		float veil=band_at(curl,12.)*band_at(up-18.,16.+41.*elevation)*elevation;
		float steam=opening*smoothstep(.27,.86,cloud+.18*chop)*above;
		float column=band_at(wind+5.*(chop-.5),6.7+6.*rough)*band_at(up-35.,94.)*above;
		rgb+=tint*(.43*rim*scattered+.93*veil*cloud+.97*steam+.81*column*heat);
		rgb+=hot*((1.2+water)*veil*above*scattered+.87*water*steam+.63*steam*heat);
		rgb+=hot*(1.96*impact+1.8*column)*heat;
		rgb+=(support?vec3(1.,.36,.054):vec3(1.,.024,.315))*(.44*rim+.78*steam*elevation);
	}else if(gold){
		// 从暗的门心迈出，金粉被吸在两侧，地面先留下两道灯痕。
		float threshold=band_at(abs(x)-26.*elevation,3.+2.17*chop);
		float extent=above*(1.-smoothstep(82.,131.,up));
		float gate=band_at(x,28.)*extent;
		rgb+=tint*threshold*(1.23*extent+.49*rough*band_at(up,61.));
		rgb+=hot*(.48*water*gate+threshold*extent*rough);
	}else{
		float prism=band_at(abs(wind)-29.*(1.-t),6.)*above*band_at(up-35.,64.);
		rgb+=vec3(.17,.79,1.)*(prism*scattered+ring*foam*.36);
		rgb+=hot*water*prism;
	}
	float seal=1.-smoothstep(radius*1.12,radius*1.47,abs(p.x));
	seal*=smoothstep(-263.,-197.,p.y)*(1.-smoothstep(79.,119.,p.y));
	COLOR=vec4(rgb,power*seal*(1.-.58*quiet)*(support?.64:1.));
}
