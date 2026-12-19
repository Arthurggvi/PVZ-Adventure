// Obscuring ionized material bands have a genuine transverse density.
shader_type canvas_item;
render_mode unshaded,blend_mix;
uniform float clock=0.;
varying vec4 tint;
void vertex(){tint=COLOR;}
void fragment(){
 float s=UV.x;float x=UV.y*2.-1.;
 float w=.63+.18*sin(s*23.+clock*4.1)+.07*sin(s*57.-clock*6.);
 float v=abs(x)/max(.15,w);
 float den=1.-smoothstep(.51,1.18,v);
 float rim=exp(-pow((v-.93)/.19,2.));
 vec3 col=mix(vec3(.014,.006,.039),vec3(.091,.043,.21),.27+.24*sin(s*17.+clock*3.));
 col+=vec3(.16,.12,.37)*rim*.27;
 COLOR=vec4(col,clamp(tint.a*(den*.95+rim*.17),0.,1.));
}
