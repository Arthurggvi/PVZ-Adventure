// Plate IDs are authored in native source UV space; exactly the same IDs spawn solid pieces.
uniform sampler2D fracture_map:filter_nearest,repeat_disable;
uniform vec4 cut_groups=vec4(0.);
uniform float death_age=-1.;
uniform float overload_heat=0.;
// 开闸与终爆接触帧的油墨压暗量，角色和镜头从同一总谱取值。
uniform float strike_ink=0.;
// 逆光仅在原本蓝白的衣甲切面形成冰蓝轮廓，眼镜和内核保留自身颜色。
uniform float wall_light=0.;
vec3 plume_backlight(vec3 paint,vec2 gradient){
 float magenta=smoothstep(.015,.15,paint.b-paint.g*.90)*smoothstep(-.13,.055,paint.r-paint.g); // 炉灯在蓝色衣甲上造成的偏红分量。
 vec3 corrected=vec3(min(paint.r,paint.b*.77),max(paint.g,min(paint.b*.92,paint.r*1.14)),paint.b);
 paint=mix(paint,corrected,magenta*.94); // 将过强的暖灯反射拉回银蓝，保留黄铜和自发光细节。
 float rim=clamp(dot(-gradient,vec2(-.81,-.59))*3.2,0.,1.); // 只有朝向破口的轮廓接光。
 float polish=smoothstep(.27,.82,dot(paint,vec3(.21,.72,.07))); // 亮面金属反射，暗衣料吸光。
 vec3 shadow=paint*vec3(.62,.82,.96); // 压住背光衣褶的红光，保留原画层次。
 vec3 glint=vec3(.48,.83,1.)*(.63*rim+.23*polish*polish);
 return mix(paint,shadow+(1.-shadow)*glint,wall_light);
}
float char_hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float char_noise(vec2 p){
 vec2 c=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(char_hash(c),char_hash(c+vec2(1.,0.)),f.x),mix(char_hash(c+vec2(0.,1.)),char_hash(c+vec2(1.)),f.x),f.y);
}
vec4 fracture_surface(vec4 art,vec2 uv){
 float group=floor(texture(fracture_map,uv).r*255.+.5);
 float cut=0.;
 if(group>=1.&&group<=4.)cut=cut_groups[int(group)-1];
 float n=char_noise(uv*vec2(38.,58.))*.68+char_noise(uv*vec2(94.,143.))*.32;
 float distance_from_core=length((uv-vec2(.3575,.3017))*vec2(.67,1.));
 float born=.36+distance_from_core*.91+n*.16;
 float age=death_age-born;
 float charring=smoothstep(-.15,.035,age);
 float consumed=smoothstep(.01,.15,age);
 float edge_age=(age-.015)/.038; // 热边距离中心的有符号相位。
 float edge=exp(-edge_age*edge_age); // 避免负底数的幂在移动端产生未定义结果。
 // 银色导管、黄铜和紫色衣料使用各自的响应。着色强度受原始通道的高光余量限制。
 float conduit=smoothstep(.035,.22,min(art.g,art.b)-art.r*.94); // 冷色导能管。
 float brass=smoothstep(.07,.26,art.r-art.b)*smoothstep(.20,.65,art.g); // 黄铜护边，排除大衣。
 float conductor=max(conduit,brass*.50); // 发热范围沿原画已有的金属和管线。
 float temper=smoothstep(.28,1.24,overload_heat); // 加压后热色才到达机体表面。
 vec3 rgb=art.rgb+max(vec3(0.),vec3(1.)-art.rgb)*conduit*vec3(.12,.42,.56)*overload_heat;
 if(group>.5 && cut<.5){
  vec2 shoulder=vec2(2.5)/vec2(textureSize(fracture_map,0)); // 高分贴图上的定向倒角宽度。
  float adjacent=floor(texture(fracture_map,uv-shoulder).r*255.+.5); // 仅照亮朝左上方的板缘。
  float lip=step(.5,abs(adjacent-group)); // 护甲在崩落前显露独立外形。
  float grain=1.-smoothstep(.016,.064,abs(n-.49)); // 两层固定噪声勾出连续的细裂纹。
  float load_crack=grain*smoothstep(.78,1.36,overload_heat); // 过载高峰才露出裂口内壁。
  rgb+=max(vec3(0.),vec3(1.)-rgb)*(lip*vec3(.95,.66,.36)*temper+load_crack*vec3(.29,.70,.88));
 }
 float temper_age=(age+.085)/.050; // 熔蚀锋面前方的热扩散相位。
 float hot_skin=exp(-temper_age*temper_age); // 铜红退火带的亮度。
 rgb=mix(rgb,rgb*vec3(.13,.16,.24),charring*.95);
 rgb+=vec3(.73,.27,.065)*hot_skin*(.30+.70*conductor);
 rgb+=mix(vec3(.32,.69,1.),vec3(.90,.86,.68),conductor)*edge*.89;
 return vec4(rgb,art.a*(1.-cut)*(1.-consumed));
}
