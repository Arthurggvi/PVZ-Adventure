"""Derive preview-only layer variants from existing furnace art shader."""
from pathlib import Path
D=Path(__file__).resolve().parent
P=D.parents[3]
source=P/'scripts/character/zombie_boss/joe/phase_two/composite.gdshader'
s=source.read_text(encoding='utf-8-sig')
s=s.replace('render_mode unshaded, blend_disabled;','render_mode unshaded, blend_mix;\nuniform int relief_layer=0;',1)
a=s.index('void vertex(){')
b=s.index('vec3 inverse_film',a)
s=s[:a]+s[b:]
old='vec3 layer=mix(under+far,metal,fg.a);'
assert old in s
s=s.replace(old,'vec3 layer=relief_layer==0?under+far:metal;')
old='out_color=mix(out_color,fixture.rgb,fixture.a);'
assert old in s
s=s.replace(old,'if(relief_layer==1){out_color=mix(out_color,fixture.rgb,fixture.a);fg.a=max(fg.a,fixture.a);}')
old='COLOR=vec4(film(out_color),1.0);'
assert old in s
s=s.replace(old,'COLOR=vec4(film(out_color)*(relief_layer==2?.52:1.),relief_layer==0?1.:fg.a);')
# Inherited source has long standalone annotations. Keep the new derivative under 200 lines.
s="\n".join(x for x in s.splitlines() if x.strip() and not x.strip().startswith("//"))+"\n"
(D/'relief_art.gdshader').write_text(s,encoding='utf-8')
print('D2 native shader layer derivative',len(s.splitlines()))
