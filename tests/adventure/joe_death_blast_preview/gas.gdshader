shader_type canvas_item;
render_mode unshaded,blend_mix;
uniform sampler2D gas_noise:filter_linear,repeat_enable;
varying vec4 info;
void vertex(){info=COLOR;}
float noise3(vec2 p,float k){
 vec3 n=texture(gas_noise,p*.44+vec2(k,k*.67)).rgb;
 float m=texture(gas_noise,p*1.13+vec2(k*.53,-k*.91)).g;
 float s=texture(gas_noise,p*2.7+vec2(-k*.2,k*1.1)).b;
 return n.r*.62+m*.28+s*.10;
}
float density(vec2 p,float age,float seed){
 vec2 adv=vec2(age*.38,-age*.24);
 vec2 warp=vec2(texture(gas_noise,p*.29+vec2(seed,age*.15)).r,
                texture(gas_noise,p*.34+vec2(age*.11,seed)).g)-.5;
 vec2 q=p+warp*(.42+.22*age);
 float r=length(q);
 float grain=noise3(q+adv,seed);
 float shell=1.-r+(grain-.50)*.64;
 return smoothstep(-.075,.34,shell);
}
void fragment(){
 float age=info.r;
 float seed=info.g*13.7;
 float cool=info.b;
 vec2 p=(UV-.5)*2.;
 float d=density(p,age,seed);
 // Distinct lower-frequency volume lobes with a softly feathered contour.
 float dx=density(p+vec2(.085,0.),age,seed)-density(p-vec2(.085,0.),age,seed);
 float dy=density(p+vec2(0.,.085),age,seed)-density(p-vec2(0.,.085),age,seed);
 float val=noise3(p*1.3+vec2(age*.35,-age*.24),seed);
 float light=clamp(.40-dx*.60-dy*.80+val*.23,0.,1.);
 float fold=clamp(abs(dx)*.70+abs(dy)*.70,0.,1.);
 float center=smoothstep(.27,.94,d)*(.66+.34*val);
 float fire=1.-smoothstep(.018,.255,age);
 float heat=clamp(fire*(.40+center*.92),0.,1.);
 vec3 soot=mix(vec3(.044,.034,.037),vec3(.235,.190,.176),light*.82);
 soot+=vec3(.42,.13,.024)*fold*(1.-smoothstep(.12,.58,age))*.67;
 vec3 warm=mix(vec3(.60,.045,.006),vec3(1.,.60,.08),smoothstep(.13,.88,center));
 warm=mix(warm,vec3(1.,.92,.54),smoothstep(.83,.99,center)*fire*.75);
 vec3 cold=mix(vec3(.13,.30,.77),vec3(.65,.90,1.),smoothstep(.1,.90,center));
 cold=mix(cold,vec3(.97,.99,1.),smoothstep(.83,.99,center)*fire*.72);
 vec3 hot=mix(warm,cold,cool);
 vec3 rgb=mix(soot,hot,heat);
 // Darker cloud cavities and lit crests, not a tan opaque disk.
 rgb*=.84+.16*light+.10*fold;
 float a=d*info.a*smoothstep(0.,.025,age)*(1.-smoothstep(.43,1.,age));
 a*=.63+.37*val;
 COLOR=vec4(rgb,a);
}
