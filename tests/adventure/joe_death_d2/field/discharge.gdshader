// Optically thin projected cylindrical plasma column. Hot filament radiance
// and cool scattering are integrated separately; there is no uniform bright rim.
shader_type canvas_item;
render_mode unshaded,blend_add;
uniform float clock=0.;
uniform bool rear=false;
uniform sampler2D platform_tex:filter_linear,repeat_disable;
varying vec4 electrical;
varying vec2 world;
void vertex(){electrical=COLOR;world=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;}
void fragment(){
 float x=abs(UV.y*2.-1.);
 float u=UV.x;
 float seed=electrical.g*19.;
 float strength=electrical.b;
 float current=electrical.r*1.82;
 // Line-of-sight integral for a Gaussian radial electron density.
 // At high current the hot core broadens slightly, but still much narrower than corona.
 float filament=.049+.051*sqrt(clamp(current,0.,1.))+.012*strength;
 float fine=sin(u*67.-clock*18.+seed);
 float core=exp(-.5*pow(x/max(.029,filament*(.94+.06*fine)),2.));
 float inner=exp(-.5*pow(x/.18,2.));
 float scatter=exp(-.5*pow(x/.40,2.));
 float taper=1.-smoothstep(.72,1.,x);
 float conductivity=.77+.23*sin(u*34.-clock*13.+seed)*sin(u*34.-clock*13.+seed);
 vec3 J=vec3(.93,.98,1.)*core*current*3.60;
 J+=vec3(.22,.44,1.)*inner*current*.58*conductivity;
 J+=vec3(.19,.045,.64)*scatter*current*.105;
 // Very low radiance outer layer; never a thick colored line.
 J*=taper;
 float gate=1.;
 if(rear){
  vec2 uv=(world+vec2(200.,0.))/vec2(1500.,750.);
  float inside=float(all(greaterThanEqual(uv,vec2(0.)))&&all(lessThanEqual(uv,vec2(1.))));
  gate=inside*(1.-texture(platform_tex,clamp(uv,0.,1.)).a*.98);
 }
 COLOR=vec4(J*gate,1.);
}
