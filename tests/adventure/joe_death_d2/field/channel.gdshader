// Cross-section integrated ion sheath and white-hot core. Stable spatial tubes.
// Vertex RGB carries current density and the channel's fixed material seed.
shader_type canvas_item;
render_mode unshaded,blend_add;
uniform float clock=0.;
uniform bool rear=false;
uniform sampler2D platform_tex:filter_linear,repeat_disable;
varying vec4 electrical;
varying vec2 world;
void vertex(){electrical=COLOR;world=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;}
void fragment(){
 float x=UV.y*2.-1.;
 float u=UV.x;
 float seed=electrical.g*17.4;
 float s=sin(u*58.-clock*16.+seed)*.55+sin(u*137.-clock*29.+seed*2.)*.20;
 float width=.20+.055*s;
 float core=exp(-pow(x/max(width,.09),2.));
 float halo=exp(-pow(x/.55,2.));
 float boundary=pow(max(0.,1.-abs(x)),1.8);
 float density=clamp(electrical.r,0.,1.);
 float twist=sin(u*39.-clock*10.+x*6.+seed);
 float ion=halo*(.62+.38*twist*twist);
 vec3 rgb=mix(vec3(.22,.10,.82),vec3(.42,.72,1.),ion);
 rgb=mix(rgb,vec3(.96,.995,1.),core);
 float a=density*(.70*core+.48*ion+.27*boundary);
 a*=1.-smoothstep(.86,1.,abs(x));
 if(rear){
  vec2 uv=(world+vec2(200.,0.))/vec2(1500.,750.);
  float inside=float(all(greaterThanEqual(uv,vec2(0.)))&&all(lessThanEqual(uv,vec2(1.))));
  a*=inside*(1.-texture(platform_tex,clamp(uv,0.,1.)).a*.97);
 }
 COLOR=vec4(rgb,clamp(a,0.,1.));
}
