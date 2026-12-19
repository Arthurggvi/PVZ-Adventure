shader_type canvas_item;
render_mode unshaded,blend_mix;
uniform float age=0.;
uniform float clock=0.;
uniform float strength=.85;
void fragment(){
 vec4 tex=texture(TEXTURE,UV);
 float jitter=sin(UV.y*105.+clock*23.)*.5+.5;
 float edge=tex.a*(1.-texture(TEXTURE,UV+vec2(TEXTURE_PIXEL_SIZE.x*9.,0.)).a);
 float dissolve=smoothstep(age-.18,age+.10,fract(sin(floor(UV.y*47.)*127.1+floor(UV.x*17.)*311.7)*43758.5453));
 vec3 purple=mix(vec3(.22,.025,.52),vec3(1.,.69,1.),clamp(edge*.8+jitter*.18,0.,1.));
 COLOR=vec4(purple,tex.a*strength*(1.-age)*dissolve);
}

