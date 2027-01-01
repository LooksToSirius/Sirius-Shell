#version 440
// Wallpaper animado da Sirius (Qt Quick ShaderEffect, compilado p/ .qsb).
// u_audio  = grave, medio, agudo, nivel geral (0..1, agregados das
//            96 bandas do analisador; silencio = tudo zero)
// u_audio2 = subgrave, medio-grave, presenca, batida/onset (0..1)
// u_intensity = 0..1, forca da reacao escolhida nas configuracoes.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 frag;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 u_res;
    float u_time;
    vec3 u_logo_color;
    float u_logo_amount;
    float u_logo_size;
    vec4 u_audio;
    vec4 u_audio2;
    float u_intensity;
};
layout(binding = 1) uniform sampler2D u_logo;
float hash(vec2 p){ return fract(sin(dot(p, vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p){ vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
  return mix(mix(hash(i),hash(i+vec2(1,0)),f.x), mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x), f.y); }
float fbm(vec2 p){ float v=0.0, a=0.5; mat2 r=mat2(0.8,0.6,-0.6,0.8);
  for(int i=0;i<5;i++){ v+=a*noise(p); p=r*p*2.02; a*=0.5; } return v; }
vec3 finish(vec3 col, vec2 uv){
  vec2 c = uv - 0.5; c.x *= u_res.x/u_res.y;
  float vig = smoothstep(1.25, 0.35, length(c));
  col *= mix(0.72, 1.0, vig);
  col += (hash(gl_FragCoord.xy)-0.5)/255.0;
  if(u_logo_amount > 0.001){
    vec2 lp = (uv - 0.5) * vec2(u_res.x/u_res.y, 1.0) / u_logo_size + 0.5;
    if(all(greaterThanEqual(lp, vec2(0.0))) && all(lessThanEqual(lp, vec2(1.0)))){
      float m = texture(u_logo, vec2(lp.x, 1.0-lp.y)).r;
      float glow = texture(u_logo, vec2(lp.x, 1.0-lp.y)).g;
      // Glow com queda ate zero nas bordas da mascara: sem isto
      // o canal G desenha o quadrado da caixa sobre o fundo.
      vec2 edge = smoothstep(vec2(0.0), vec2(0.08), lp)
          * smoothstep(vec2(1.0), vec2(0.92), lp);
      col += u_logo_color * glow * edge.x * edge.y
          * 0.35 * u_logo_amount;
      col = mix(col, u_logo_color, m * u_logo_amount);
    }
  }
  return col;
}

vec2 voro(vec2 p){
  vec2 ip=floor(p), fp=fract(p); float d1=8.0, d2=8.0; float id=0.0;
  for(int j=-1;j<=1;j++) for(int i=-1;i<=1;i++){
    vec2 g=vec2(float(i),float(j));
    vec2 o=vec2(hash(ip+g), hash(ip+g+19.19));
    o = 0.5 + 0.38*sin(u_time*0.25 + 6.2831*o);
    float d=length(g+o-fp);
    if(d<d1){ d2=d1; d1=d; id=hash(ip+g+7.7); } else if(d<d2){ d2=d; }
  }
  return vec2(d2-d1, id);
}
void main(){
  vec2 uv = vec2(qt_TexCoord0.x, 1.0 - qt_TexCoord0.y);
  vec2 p = (uv-0.5)*vec2(u_res.x/u_res.y,1.0)*(7.0 - u_audio.x*u_intensity*0.55) + vec2(u_time*0.012, 0.0);
  vec2 v = voro(p);
  vec3 deep=vec3(0.008,0.03,0.09), mid=vec3(0.03,0.16,0.38), hi=vec3(0.35,0.75,1.0);
  vec3 col = mix(deep, mid, v.y*0.8 + 0.25*fbm(p*0.7));
  float edge = smoothstep(0.0,0.09,v.x);
  col = mix(hi*0.55, col, edge);
  col += hi * pow(1.0-edge,2.0) * (0.18 + u_audio.y*u_intensity*0.55 + u_audio2.z*u_intensity*0.30);
  col *= 1.0 + u_audio.w*u_intensity*0.16;
  frag = vec4(finish(col, uv), 1.0) * qt_Opacity;
}
