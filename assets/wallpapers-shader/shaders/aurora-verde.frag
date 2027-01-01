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
  vec2 p = uv*vec2(u_res.x/u_res.y,1.0);
  float t = u_time*0.05;
  vec3 col = mix(vec3(0.008,0.03,0.05), vec3(0.01,0.07,0.10), uv.y);
  for(int i=0;i<3;i++){
    float fi=float(i);
    float wave = 0.62 + fi*0.11 + u_audio.x*u_intensity*0.05*(1.0-fi*0.25) + 0.16*sin(p.x*2.1 + t*(1.0+fi*0.3) + fi*1.7)
               + 0.10*(fbm(vec2(p.x*1.6 - t, fi*7.0))-0.5);
    float band = exp(-abs(uv.y-wave)* (9.0-fi*1.8));
    float rays = 0.55 + (0.45 + u_audio.z*u_intensity*0.55)*noise(vec2(p.x*46.0, fi*3.0 + t*0.4));
    vec3 c = mix(vec3(0.05,0.85,0.45), vec3(0.10,0.55,0.95), fi/2.0);
    col += c * band * rays * (0.55-fi*0.12) * (1.0 + u_audio.y*u_intensity*0.85 + u_audio2.w*u_intensity*0.25);
  }
  float stars = step(0.998, hash(floor(gl_FragCoord.xy/2.0)));
  col += stars*0.4*smoothstep(0.45,0.9,uv.y);
  col = mix(col, vec3(0.005,0.02,0.025), smoothstep(0.34,0.0,uv.y));
  frag = vec4(finish(col, uv), 1.0) * qt_Opacity;
}
