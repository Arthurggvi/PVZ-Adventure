// Finite projected pressure-shell thickness. UV.x advances along the front;
 // UV.y is physical cross-section, not an arbitrary hand-painted stroke.
shader_type canvas_item;
render_mode unshaded,blend_add;
uniform float clock=0.;
uniform bool rear=false;
uniform sampler2D platform_tex:filter_linear,repeat_disable;
varying vec4 data;
varying vec2 world;
void vertex(){data=COLOR;world=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;}
void fragment(){
 float v=UV.y*2.-1.;
 float s=UV.x;
 float f=sin(s*43.-clock*8.+data.g*12.)*.48+sin(s*96.-clock*13.)*.20;
 float ridge=exp(-pow((v-.24-f*.16)/(.16+.07*abs(f)),2.));
 float sheath=exp(-pow(v/.60,2.));
 float edge=pow(max(0.,1.-abs(v)),1.6);
 float gain=data.r*(.68+.32*abs(f));
 vec3 rgb=mix(vec3(.25,.11,.86),vec3(.53,.76,1.),sheath);
 rgb=mix(rgb,vec3(.94,.99,1.),ridge*.94);
 float a=gain*(ridge*.85+sheath*.46+edge*.20)*(1.-smoothstep(.91,1.,abs(v)));
 if(rear){
   vec2 p=(world+vec2(200.,0.))/vec2(1500.,750.);
   float inside=float(all(greaterThanEqual(p,vec2(0.)))&&all(lessThanEqual(p,vec2(1.))));
   a*=inside*(1.-texture(platform_tex,clamp(p,0.,1.)).a);
 }
 COLOR=vec4(rgb,clamp(a,0.,1.));
}
