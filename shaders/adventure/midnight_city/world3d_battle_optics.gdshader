shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D battle_image : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float rain_lens=0.0;
uniform float rain_clock=0.0;
float lens_hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float luma(vec3 c){return dot(c,vec3(.2126,.7152,.0722));}
vec3 lin(vec3 c){return pow(max(c,vec3(0)),vec3(2.2));}
void fragment(){
    vec2 uv=SCREEN_UV;
    if(rain_lens>.002){
        vec2 cells=uv*vec2(11.0,7.0);
        vec2 id=floor(cells);
        float seed=lens_hash(id);
        float edge=smoothstep(.32,.64,length((uv-.5)*vec2(1.18,.9)));
        float age=fract(rain_clock*.115+seed);
        vec2 delta=fract(cells)-vec2(.25+.5*lens_hash(id+9.1),.16+.58*age);
        float radius=.09+.065*seed;
        float drop=exp(-dot(delta,delta)/(radius*radius));
        float life=smoothstep(.03,.20,age)*(1.0-smoothstep(.72,.99,age));
        uv+=delta*drop*edge*life*rain_lens*.036;
        uv=clamp(uv,vec2(.001),vec2(.999));
    }
    vec3 image=lin(textureLod(battle_image,uv,0.0).rgb);
    vec3 soft=lin(textureLod(battle_image,uv,1.35).rgb);
    vec3 near=lin(textureLod(battle_image,uv,2.7).rgb);
    vec3 wide=lin(textureLod(battle_image,uv,5.0).rgb);
    // Selective halation of the *composed* frame. Strong small emitters
    // bleed into surrounding air; ordinary white objects remain resolved.
    float n=max(near.r,max(near.g,near.b));
    float w=max(wide.r,max(wide.g,wide.b));
    // Only localized bright neighborhoods can spill appreciably. Flat
    // white bodies and ordinary painted surfaces remain resolved.
    float halo=smoothstep(.30,.68,n);
    float bloom=smoothstep(.19,.58,w);
    float excess=max(0.0,luma(near)-luma(wide));
    // HDR city bloom is already resolved upstream. This shared display
    // finish only treats localized highlights: a painted white bucket
    // must not create the same bloom as a concentrated luminous core.
    float locality=smoothstep(.045,.23,excess);
    vec3 spill=near*halo*locality*.065+wide*bloom*locality*.022;
    float local_contrast=abs(luma(image)-luma(soft));
    float highlight=smoothstep(.55,.92,max(image.r,max(image.g,image.b)));
    vec3 c=mix(image,soft,.018+.042*highlight*locality*smoothstep(.04,.26,local_contrast));
    c+=spill*(1.0-min(c,vec3(1.0)));
    // One final camera response for city, plants, bullets, weather and
    // foreground. Restrained chroma in midtones, deep blacks, soft shoulder.
    float y=luma(c);
    float toe=mix(.67,1.0,smoothstep(.004,.092,y));
    c*=toe;
    float sat=mix(.76,.95,smoothstep(.025,.45,y));
    c=mix(vec3(luma(c)),c,sat);
    float v=smoothstep(.34,.82,length((uv-.5)*vec2(1.0,.78)));
    c*=1.0-.20*v;
    c=c/(1.0+max(max(c.r,max(c.g,c.b))-1.0,0.0)*.85);
    COLOR=vec4(pow(clamp(c,0.0,1.0),vec3(1.0/2.2)),1.0);
}
