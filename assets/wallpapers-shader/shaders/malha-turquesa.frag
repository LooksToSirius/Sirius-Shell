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
  float aspect = u_res.x/u_res.y;
  vec2 p = (uv-0.5)*vec2(aspect,1.0);
  float t = u_time*0.35;

  // fundo: azul-petroleo bem escuro, leve respiro diagonal
  vec3 deep = vec3(0.004,0.030,0.038);
  vec3 col = deep * (0.75 + 0.45*smoothstep(-0.8,0.8,p.x+p.y));

  // malha de pontos: grade regular, raio e brilho seguem ondas que viajam
  float escala = 46.0;                    // pontos por altura da tela
  vec2 g = vec2(uv.x*aspect, uv.y)*escala;
  vec2 cel = floor(g);
  vec2 centro = cel + 0.5;
  vec2 pc = (centro/escala - vec2(aspect*0.5, 0.5));   // centro da celula em p
  float d = length(g - centro);           // distancia ao centro, em celulas

  float onda = sin(pc.x*4.2 - t*1.6)
             + sin(pc.y*5.1 + t*1.1)
             + sin((pc.x+pc.y)*3.0 - t*0.7);
  onda = onda/3.0*0.5 + 0.5 + u_audio.x*u_intensity*0.22*sin(length(pc)*5.0 - u_time*2.4);             // 0..1
  float foco = smoothstep(1.05, 0.15, length(pc*vec2(0.85,1.15)));
  float energia = clamp(onda*0.75 + foco*0.55 - 0.12 + u_audio.w*u_intensity*0.20 + u_audio2.w*u_intensity*0.12, 0.0, 1.0);

  float raio = mix(0.045, 0.34, pow(energia, 1.6));
  float aa = fwidth(d) + 0.012;
  float ponto = smoothstep(raio+aa, raio-aa, d);
  float halo = smoothstep(raio*2.6, raio, d) * 0.35;

  vec3 turq  = vec3(0.05,0.55,0.58);
  vec3 ciano = vec3(0.35,0.95,0.92);
  vec3 corPonto = mix(turq, ciano, pow(energia,2.0));
  col += corPonto * (ponto*(0.25+0.85*energia+u_audio.z*u_intensity*0.35) + halo*energia);

  // poeira fina entre os pontos, quase nada, so para o fundo nao ser liso
  float poeira = step(0.9985, hash(floor(gl_FragCoord.xy/2.0)));
  col += vec3(0.4,0.8,0.8)*poeira*0.10;

  frag = vec4(finish(col, uv), 1.0) * qt_Opacity;
}
