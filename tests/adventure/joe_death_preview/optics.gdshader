shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_tex:hint_screen_texture,filter_linear;
uniform vec2 subject=vec2(.5);
uniform float clock=0.;
uniform float flash=0.;
uniform float gather=0.;
uniform float shock=0.;
uniform float local_only=0.;
void fragment(){
 vec2 uv=SCREEN_UV;
 vec2 d=uv-subject;
 float dist=length(d*vec2(1.7,1.));
 vec2 axis=normalize(d+vec2(.0001));
 float local=exp(-dist*dist*8.);
 float mask=mix(1.,local,local_only);
 float ring=exp(-pow((dist-(.1+shock*.36))/.12,2.))*shock;
 vec2 warp=clamp(uv-axis*(gather*.014*local+ring*.021),vec2(.002),vec2(.998));
 vec3 c=texture(scene_tex,warp).rgb;
 vec2 spread=axis*.0045*shock;
 c.r=texture(scene_tex,clamp(warp+spread,vec2(.002),vec2(.998))).r;
 c.b=texture(scene_tex,clamp(warp-spread,vec2(.002),vec2(.998))).b;
 c*=1.-gather*.40*(1.-local*.7);
 c+=vec3(.14,.40,.85)*ring*.32;
 c=mix(c,vec3(.79,.91,1.),clamp(flash*.61*mask,0.,.68));
 COLOR=vec4(c,1.);
}
