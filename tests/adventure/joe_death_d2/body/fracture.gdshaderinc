// Plate IDs are authored in native source UV space; exactly the same IDs spawn solid pieces.
uniform sampler2D fracture_map:filter_nearest,repeat_disable;
uniform vec4 cut_groups=vec4(0.);
uniform float death_age=-1.;
uniform float overload_heat=0.;
float char_hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float char_noise(vec2 p){
 vec2 c=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(char_hash(c),char_hash(c+vec2(1.,0.)),f.x),mix(char_hash(c+vec2(0.,1.)),char_hash(c+vec2(1.)),f.x),f.y);
}
vec4 fracture_surface(vec4 art,vec2 uv){
 float group=floor(texture(fracture_map,uv).r*255.+.5);
 float cut=0.;
 if(group>=1.&&group<=4.)cut=cut_groups[int(group)-1];
 float n=char_noise(uv*vec2(38.,58.))*.68+char_noise(uv*vec2(94.,143.))*.32;
 float distance_from_core=length((uv-vec2(.3575,.3017))*vec2(.67,1.));
 float born=.36+distance_from_core*.91+n*.16;
 float age=death_age-born;
 float charring=smoothstep(-.15,.035,age);
 float consumed=smoothstep(.01,.15,age);
 float edge=exp(-pow((age-.015)/.038,2.));
 vec3 rgb=mix(art.rgb,art.rgb*vec3(.13,.16,.24),charring*.95);
 float cyan=smoothstep(.035,.22,min(rgb.g,rgb.b)-rgb.r*.94);
 rgb+=vec3(.17,.54,.87)*overload_heat*cyan;
 rgb+=vec3(.39,.68,1.)*edge*.92;
 return vec4(rgb,art.a*(1.-cut)*(1.-consumed));
}
