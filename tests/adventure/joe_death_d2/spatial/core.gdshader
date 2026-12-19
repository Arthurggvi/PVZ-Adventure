// True 3D emissive surfaces. The hot axial material is distinct from its
// colder ionized skin. Geometry carries its own silhouette and occlusion.
shader_type spatial;
render_mode unshaded,cull_disabled,shadows_disabled,fog_disabled;
uniform bool rear=false;
uniform float clock=0.;
varying vec4 info;
varying float depth;
varying vec3 local_pos;
void vertex(){info=COLOR;depth=VERTEX.z;local_pos=VERTEX;}
float h(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1.,0.)),f.x),mix(h(i+vec2(0.,1.)),h(i+vec2(1.)),f.x),f.y);}
void fragment(){
 if(rear ? depth>0. : depth<0.)discard;
 float heat=info.r,energy=info.g,kind=info.b;
 if(energy<.008)discard;
 vec2 st=UV;
 float face=abs(dot(normalize(NORMAL),normalize(VIEW)));
 float macro=n(vec2(st.x*13.+local_pos.z*.005,st.y*4.-clock*1.6));
 float micro=n(vec2(st.x*43.+local_pos.z*.008,st.y*12.-clock*3.2));
 float cuts=smoothstep(.36,.73,macro*.78+micro*.22);
 // Outer plasma can be ripped open along the flow, showing the deeper core.
 if(kind>.42&&kind<.64&&cuts<.27)discard;
 float ridge=pow(max(0.,.5+.5*cos(st.x*TAU*7.+(macro-.5)*3.1)),7.);
 float edge=pow(1.-face,1.7);
 vec3 violet=vec3(.18,.035,.68);
 vec3 blue=vec3(.34,.26,.99);
 vec3 white=vec3(.95,.98,1.);
 vec3 rgb=mix(violet,blue,clamp(heat*.55+cuts*.42,0.,1.));
 rgb=mix(rgb,white,smoothstep(.38,.91,heat*.73+cuts*.32+ridge*.15));
 rgb+=vec3(.18,.09,.52)*edge*.35;
 if(kind>.80){ // Ejected cold conductive material.
  rgb=mix(vec3(.022,.008,.046),vec3(.11,.042,.20),cuts*.62+edge*.25);
  rgb+=vec3(.32,.16,.65)*edge*heat*.32;
 }
 if(kind<.25){ // White-hot primary shaft/jet core.
  rgb=mix(vec3(.57,.66,1.),white,.58+.42*cuts);
  rgb=mix(rgb,vec3(.79,.69,1.),edge*.26);
 }
 ALBEDO=rgb*mix(.38,1.,sqrt(energy));
}
