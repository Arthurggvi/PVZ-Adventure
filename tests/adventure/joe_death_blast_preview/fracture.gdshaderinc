// Shared source-pixel fracture: the same catalog group controls actual departing
// metal and the vacated surface. Main blast chars and consumes every remaining pixel.
uniform sampler2D fracture_map : filter_nearest,repeat_disable;
uniform vec4 cuts=vec4(0.);
uniform float destruction=-1.;
uniform float internal_heat=0.;
vec4 rupture(vec4 art,vec2 src_uv){
 vec4 field=texture(fracture_map,clamp(src_uv,0.,1.));
 int id=int(floor(field.r*255.+.5));
 float cut=0.;
 if(id>0&&id<=4)cut=cuts[id-1];
 float at=.014+.175*field.g;
 float age=destruction-at;
 float charred=smoothstep(-.035,.012,age);
 float missing=smoothstep(.0,.052,age);
 float edge=exp(-pow((age-.006)/.027,2.))*float(destruction>=0.);
 float cyan=smoothstep(.045,.22,min(art.g,art.b)-art.r*.94);
 vec3 rgb=mix(art.rgb,art.rgb*vec3(.25,.19,.16),charred*.88);
 // The chest aperture reveals a scorched mechanical recess, not a transparent torso.
 vec3 recess=vec3(.035,.023,.024)+vec3(1.,.31,.08)*internal_heat*.66;
 rgb=mix(rgb,recess,cut*field.b);
 rgb+=vec3(.95,.27,.035)*edge*.58;
 rgb+=cyan*vec3(.22,.51,.66)*internal_heat*(1.-charred);
 float alpha=art.a*(1.-cut*(1.-field.b))*(1.-missing);
 return vec4(rgb,alpha);
}
