shader_type canvas_item;
render_mode unshaded,blend_disabled;
uniform sampler2D scene_tex:hint_screen_texture,filter_linear;
uniform float clock=0.;
uniform float amount=0.;
uniform vec4 hud_rect=vec4(0.,0.,.65,.14);
float h(float p){return fract(sin(p*127.1)*43758.5453);}
void fragment(){
 vec2 uv=SCREEN_UV;
 vec2 local=(uv-hud_rect.xy)/max(hud_rect.zw,vec2(.0001));
 float edge=min(min(local.x,1.-local.x),min(local.y,1.-local.y));
 float fade=smoothstep(0.,.095,edge);
 float local_amount=amount*fade;
 float row=floor(uv.y*185.+clock*8.);
 float line=h(row+floor(clock*10.)*11.);
 float gate=step(.58,line);
 float slide=(h(row*2.3+floor(clock*19.))-.5)*local_amount*.08*gate;
 vec2 p=clamp(uv+vec2(slide,local_amount*.002*sin(row*2.)),hud_rect.xy,hud_rect.xy+hud_rect.zw);
 vec3 c=texture(scene_tex,p).rgb;
 c.r=texture(scene_tex,clamp(p+vec2(local_amount*.007,0.),0.,1.)).r;
 c.b=texture(scene_tex,clamp(p-vec2(local_amount*.007,0.),0.,1.)).b;
 float blank=step(.92,h(floor(uv.x*24.)+floor(clock*9.)*29.))*gate*local_amount;
 c=mix(c,vec3(.014,.003,.008),blank*.9);
 c*=1.-local_amount*.35*mod(row,2.);
 c+=vec3(.35,.03,.05)*local_amount*gate*.30;
 COLOR=vec4(mix(texture(scene_tex,uv).rgb,c,fade),1.);
}

