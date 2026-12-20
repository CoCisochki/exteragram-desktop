#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uRadius;
uniform float uThickness;
uniform float uRefractIntensity;
uniform vec4 uTintPremul;
uniform float uIsDark;

out vec4 fragColor;

float sdfRoundRect(vec2 p, vec2 halfSize, float r) {
  vec2 q = abs(p) - halfSize + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec4 srcOver(vec4 src, vec4 dst) {
  vec3 outRgb = src.rgb + dst.rgb * (1.0 - src.a);
  float outA = src.a + (1.0 - src.a) * dst.a;
  return vec4(outRgb, outA);
}

void main() {
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 halfSize = max(uSize * 0.5, vec2(1.0));
  float r = min(uRadius, min(halfSize.x, halfSize.y));
  vec2 center = halfSize;
  vec2 p = fragCoord - center;

  float sdRaw = sdfRoundRect(p, halfSize, r);
  if (sdRaw > 0.5) {
    fragColor = vec4(0.0);
    return;
  }

  float sd = min(sdRaw, 0.0);
  float sdX = sdfRoundRect(p + vec2(1.0, 0.0), halfSize, r);
  float sdY = sdfRoundRect(p + vec2(0.0, 1.0), halfSize, r);

  float thickness = max(1.0, min(uThickness, min(uSize.x, uSize.y) * 0.2));
  float nCos = max(thickness + sd, 0.0) / thickness;
  float nSin = sqrt(max(0.0, 1.0 - nCos * nCos));
  vec3 normal = normalize(vec3((sdX - sdRaw) * nCos, (sdY - sdRaw) * nCos, max(nSin, 0.001)));

  // Edge dispersion / caustic band inspired by liquid_glass_shader.agsl.
  float edgeBand = pow(max(clamp(1.0 - (-sd / thickness), 0.0, 1.0), 1e-4), 1.85);
  float topLight = clamp(-normal.y * 0.75 + 0.35, 0.0, 1.0);
  float bottomRim = clamp(normal.y * 0.65 + 0.15, 0.0, 1.0);

  vec3 refractGlow = mix(
    vec3(0.95, 0.98, 1.0),
    vec3(0.75, 0.88, 1.0),
    uIsDark
  );
  float rimAlpha = edgeBand * uRefractIntensity * (topLight * (uIsDark > 0.5 ? 0.16 : 0.36) + bottomRim * (uIsDark > 0.5 ? 0.08 : 0.18));

  // Inner optical depth shading subtle vertical glass curvature.
  float verticalLuma = clamp((-p.y / halfSize.y) * 0.5 + 0.5, 0.0, 1.0);
  vec4 glassBody = uTintPremul;
  glassBody.rgb += refractGlow * rimAlpha * 0.35;
  glassBody.a = clamp(glassBody.a + rimAlpha * 0.35 + verticalLuma * 0.02, 0.0, 1.0);
  glassBody.rgb = min(glassBody.rgb, vec3(glassBody.a));

  // Clean anti-aliased edge mask.
  float aa = 1.0 - smoothstep(-0.75, 0.5, sdRaw);
  vec4 rimPremul = vec4(min(refractGlow * rimAlpha, vec3(rimAlpha)), rimAlpha);
  fragColor = srcOver(rimPremul, glassBody) * aa;
}
