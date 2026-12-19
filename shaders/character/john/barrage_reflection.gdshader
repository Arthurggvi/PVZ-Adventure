shader_type canvas_item;
render_mode unshaded, blend_add;
// 共享已导入平台原图，板外和黑洞空洞没有凭空出现的反射。
uniform sampler2D platform : filter_linear_mipmap, repeat_disable;
uniform vec3 lights[12];
void fragment(){
 vec4 steel=texture(platform,UV);
 vec2 world=UV*vec2(1500.,750.)-vec2(200.,0.);
 float sum=0.;
 for(int i=0;i<12;i++){
  vec2 delta=(world-lights[i].xy)/vec2(70.,25.);
  float field=max(0.,1.-dot(delta,delta)*.16);
  sum+=field*field*field*lights[i].z*.15;
 }
 float lum=dot(steel.rgb,vec3(.21,.72,.07));
 COLOR=vec4(vec3(.63,.10,1.)*(.28+.72*lum),clamp(sum,0.,.8)*steel.a);
}
