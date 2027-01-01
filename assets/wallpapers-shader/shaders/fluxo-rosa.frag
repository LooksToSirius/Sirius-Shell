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

void main(){
  vec2 uv = vec2(qt_TexCoord0.x, 1.0 - qt_TexCoord0.y);
  vec2 p = (uv-0.5)*vec2(u_res.x/u_res.y,1.0)*2.6;
  float t = u_time*0.04 + u_audio.x*u_intensity*0.02;
  float a = fbm(p*1.1 + t)*6.2831;
  vec2 dir = vec2(cos(a), sin(a));
  float stream = sin((p.x*dir.y - p.y*dir.x)*5.0 + fbm(p*1.4-t)*7.0);
  float rib = pow(0.5+0.5*stream, 3.0);
  vec3 deep=vec3(0.06,0.008,0.045), mid=vec3(0.28,0.03,0.20), hi=vec3(1.0,0.36,0.66), violet=vec3(0.45,0.20,0.95);
  vec3 col = mix(deep, mid, smoothstep(0.2,0.9,fbm(p*0.8-t)));
  col += hi*rib*(0.45 + u_audio.y*u_intensity*0.55 + u_audio2.w*u_intensity*0.20);
  col = mix(col, violet, smoothstep(0.6,1.0,fbm(p+4.0))*0.30);
  col *= 1.0 + u_audio.w*u_intensity*0.18;
  frag = vec4(finish(col, uv), 1.0) * qt_Opacity;
}
