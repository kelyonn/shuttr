// Shuttr: the look shader. One pass turns a clean phone photo into the
// picture a particular camera would have taken.
//
// Everything that happens to light (flash, exposure, glow, vignette, the
// sensor filling up) is done in linear light, because that is where it
// happens in a real camera. Everything the camera's own processor does
// (colour, noise as seen in the file, sharpening) is done on the encoded
// picture. Mixing the two up is what makes a filter look like a filter.
//
// Blurs are made in Dart (look_renderer.dart) and passed in as textures.
//
// Uniform order MUST match lib/features/looks/render/shader_uniforms.dart.

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;               // output size in px
uniform float uFlashFired;        // 0 or 1
uniform float uFlashStrength;     // stops added to what the flash reaches
uniform float uFlashRadius;       // reach, as a fraction of the shorter edge
uniform float uFlashWarmth;       // -1 cool xenon .. +1 warm
uniform float uFlashAmbientDrop;  // stops the room behind falls by
uniform vec2 uFlashCenter;        // uv: the face, or the frame centre
uniform float uExposure;          // stops
uniform float uHdrUndo;           // 0-1, takes back the phone's tone mapping
uniform float uContrast;          // 1 = none
uniform float uBlackLift;         // raises the shadow floor
uniform float uHighlightClip;     // 1 = hard sensor clip, lower = film shoulder
uniform float uLutStrength;       // 0-1
uniform float uLutSize;           // 33
uniform float uSaturation;        // 1 = none
uniform float uBloomStrength;     // light spilling off bright areas
uniform float uHalationStrength;  // red-orange glow of film's backing
uniform float uFringe;            // purple fringe round blown highlights
uniform float uGlow;              // veiling glare over the whole frame
uniform float uVignette;          // 0-1, corner fall-off
uniform float uChromaticAberration;  // px of red/blue shift at the corner
uniform float uSoftness;          // 0-1, lens softness in the middle
uniform float uEdgeSoftness;      // 0-1, extra softness at the corners
uniform float uGrainAmount;       // luma noise, standard deviation (0-1)
uniform float uGrainSize;         // grain scale, 1 = one sensor pixel
uniform float uChromaNoise;       // colour noise, standard deviation (0-1)
uniform float uFilmGrain;         // 0 sensor noise, 1 film grain response
uniform float uSharpenAmount;     // the camera's own edge sharpening
uniform float uSeed;
uniform float uDust;              // 0-1
uniform float uLeakStrength;
uniform float uLeakFlipX;
uniform float uLeakFlipY;
uniform float uRedEye;            // 0 or 1
uniform vec4 uEyes;               // left eye xy, right eye xy, in uv
uniform float uEyeRadius;         // fraction of image height
uniform float uDenoise;           // 0-1, clears the phone's own colour noise

uniform sampler2D uImage;
uniform sampler2D uBlurSmall;  // about one pixel wide: lens softness, sharpen
uniform sampler2D uBloom;      // bright areas only, blurred
uniform sampler2D uLut;
uniform sampler2D uLeak;
uniform sampler2D uMid;        // ~10 px blur
uniform sampler2D uWide;       // very wide blur: how bright each region is
uniform sampler2D uNoise;      // tiling noise: r luma, g and b colour

out vec4 fragColor;

const vec3 kLuma = vec3(0.2126, 0.7152, 0.0722);

float luma(vec3 c) { return dot(c, kLuma); }
vec3 toLinear(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }
vec3 toDisplay(vec3 c) { return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)); }

float hash12(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

// The LUT is `size` tiles of size x size side by side: red on a tile's x,
// green on y, blue picks the tile. Half-texel offsets keep lattice points on
// texel centres.
vec3 sampleLut(vec3 color) {
  float size = uLutSize;
  float scale = size - 1.0;
  vec3 c = clamp(color, 0.0, 1.0) * scale;
  float bLow = floor(c.b);
  float bHigh = min(bLow + 1.0, scale);
  vec2 texel = vec2(1.0 / (size * size), 1.0 / size);
  float y = (c.g + 0.5) * texel.y;
  vec3 low = texture(uLut, vec2((bLow * size + c.r + 0.5) * texel.x, y)).rgb;
  vec3 high = texture(uLut, vec2((bHigh * size + c.r + 0.5) * texel.x, y)).rgb;
  return mix(low, high, c.b - bLow);
}

void main() {
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 uv = fragCoord / uSize;
  vec2 fromCenter = uv - 0.5;
  // 0 in the middle, 1 in the corner, whatever the shape of the frame.
  float corner = length(fromCenter * uSize) / (0.5 * length(uSize));

  vec3 raw = texture(uImage, uv).rgb;
  vec3 blurSmall = texture(uBlurSmall, uv).rgb;
  vec3 mid = texture(uMid, uv).rgb;
  vec3 wide = texture(uWide, uv).rgb;
  vec3 color = raw;

  // --- The phone's own colour blotches, cleared before anything else -------
  // Keep each pixel's brightness, take its colour from the neighbourhood, but
  // only where the neighbourhood is about as bright, so edges don't bleed.
  if (uDenoise > 0.0) {
    float yr = luma(raw);
    float ym = luma(mid);
    float same = exp(-pow((yr - ym) / 0.05, 2.0));
    float w = uDenoise * same * mix(0.35, 0.9, smoothstep(0.45, 0.1, yr));
    color = mix(color, vec3(yr) + (mid - vec3(ym)), w);
  }

  // --- Lens: colour fringing and softness, both worst in the corners -------
  if (uChromaticAberration > 0.0) {
    vec2 shift = fromCenter * uChromaticAberration / (0.5 * length(uSize)) *
                 (length(uSize) / 2840.0);
    color.r += texture(uImage, uv + shift).r - raw.r;
    color.b += texture(uImage, uv - shift).b - raw.b;
  }
  float soft = clamp(uSoftness + uEdgeSoftness * smoothstep(0.35, 1.0, corner), 0.0, 1.0);
  color = mix(color, blurSmall, soft);
  float detail = luma(raw - blurSmall);

  vec3 light = toLinear(color);

  // --- Undo the phone's HDR ------------------------------------------------
  // Phones lift shadows and hold back skies region by region. Push each
  // region back the way it came, gently and over a wide area, so nothing
  // gets a halo.
  if (uHdrUndo > 0.0) {
    float region = 0.65 * log2(luma(toLinear(wide)) + 0.004) +
                   0.35 * log2(luma(toLinear(blurSmall)) + 0.004);
    light *= exp2(clamp(region + 2.3, -4.0, 1.6) * uHdrUndo * 0.5);
  }

  // --- Flash ---------------------------------------------------------------
  // The phone's flash already lit the scene; a camera's does it harder. What
  // is near and bright gets brighter, the room behind falls away. It only
  // ever multiplies light that is there, so black hair stays black.
  if (uFlashFired > 0.5) {
    float d = length((uv - uFlashCenter) * uSize) / min(uSize.x, uSize.y);
    float reach = exp(-pow(d / max(uFlashRadius, 0.01), 2.0) * 0.7);
    float near = smoothstep(0.015, 0.2, luma(toLinear(mid)));
    float lit = reach * mix(0.3, 1.0, near);
    // The camera's flash meter: what is already well lit gets less.
    float boost = uFlashStrength * mix(1.0, 0.3, smoothstep(0.12, 0.5, luma(toLinear(mid))));
    light *= exp2(mix(-uFlashAmbientDrop, boost, lit));
    light *= vec3(1.0) + uFlashWarmth * lit * vec3(0.12, 0.01, -0.16);
  }

  light *= exp2(uExposure);

  // --- Light that spills ---------------------------------------------------
  vec3 spill = toLinear(texture(uBloom, uv).rgb);
  light += spill * uBloomStrength;
  if (uHalationStrength > 0.0) {
    float bright = smoothstep(0.55, 0.95, luma(blurSmall));
    light += spill * vec3(1.0, 0.26, 0.05) * uHalationStrength * (1.0 - bright);
  }
  if (uFringe > 0.0) {
    // Small sensors behind cheap glass: a dark edge against a blown sky picks
    // up a thin violet line.
    // How much brighter the few pixels around are than this one.
    float around = luma(mid);
    float step = smoothstep(0.22, 0.6, around - luma(blurSmall));
    light += vec3(0.16, 0.05, 0.34) * step * smoothstep(0.25, 0.5, around) *
             uFringe * (0.35 + 0.65 * corner);
  }
  light += toLinear(wide) * uGlow;

  light *= 1.0 - uVignette * pow(corner, 2.6);

  // --- The sensor (or film) fills up ---------------------------------------
  color = (toDisplay(light) - 0.5) * uContrast + 0.5;
  color = uBlackLift + max(color, vec3(0.0)) * (1.0 - uBlackLift);
  if (uHighlightClip < 1.0) {
    vec3 knee = vec3(uHighlightClip);
    vec3 over = max(color - knee, vec3(0.0));
    color = min(color, knee) + (1.0 - knee) * (1.0 - exp(-over / (1.0 - knee)));
  }
  color = clamp(color, 0.0, 1.0);

  // --- Red-eye -------------------------------------------------------------
  if (uRedEye > 0.0) {
    vec2 aspect = vec2(uSize.x / uSize.y, 1.0);
    float d = min(length((uv - uEyes.xy) * aspect), length((uv - uEyes.zw) * aspect));
    float pupil = smoothstep(uEyeRadius, uEyeRadius * 0.55, d);
    float dark = smoothstep(0.55, 0.2, luma(color));
    color = mix(color, vec3(0.62, 0.08, 0.07), pupil * dark * uRedEye);
  }

  // --- Colour: the camera's processor, or the film and its scan ------------
  color = mix(color, sampleLut(color), uLutStrength);
  color = mix(vec3(luma(color)), color, uSaturation);

  if (uLeakStrength > 0.0) {
    vec2 luv = vec2(mix(uv.x, 1.0 - uv.x, uLeakFlipX), mix(uv.y, 1.0 - uv.y, uLeakFlipY));
    color = 1.0 - (1.0 - color) * (1.0 - texture(uLeak, luv).rgb * uLeakStrength);
  }

  // --- Noise ---------------------------------------------------------------
  // Sensor noise is close to even across the tones and is mostly colour;
  // film grain is mostly brightness, thickest in the mid-tones and nearly
  // gone in clear highlights.
  float y = luma(color);
  float bell = 4.0 * y * (1.0 - y);
  float response = mix(0.7 + 0.3 * bell, 0.22 + 0.78 * bell, uFilmGrain);
  float grainPx = max(uGrainSize * max(uSize.x, uSize.y) / 2272.0, 0.5);
  vec2 offset = vec2(hash12(vec2(uSeed, 1.7)), hash12(vec2(uSeed, 9.2))) * 512.0;
  vec3 n = (texture(uNoise, fract((fragCoord / grainPx + offset) / 512.0)).rgb - 0.5) / 0.15;
  float cb = n.g * uChromaNoise * response;
  float cr = n.b * uChromaNoise * response;
  color += vec3(n.r * uGrainAmount * response);
  color += vec3(1.402 * cr, -0.344 * cb - 0.714 * cr, 1.772 * cb);

  // --- The camera's sharpening ---------------------------------------------
  // Brightness only, and only on real edges: skin and sky are left alone, so
  // it draws thin halos instead of grit.
  float edge = smoothstep(0.012, 0.05, abs(detail));
  color += clamp(detail * uSharpenAmount * edge, -0.14, 0.14);

  // --- Dust on the scan ----------------------------------------------------
  if (uDust > 0.0) {
    float cellPx = 90.0 * max(uSize.x, uSize.y) / 2400.0;
    vec2 g = fragCoord / cellPx;
    vec2 id = floor(g);
    if (hash12(id + uSeed * 1.7 + 91.0) < 0.05 * uDust) {
      vec2 pos = vec2(hash12(id + 7.1 + uSeed), hash12(id + 13.3 + uSeed)) * 0.8 + 0.1;
      float r = 0.010 + 0.02 * hash12(id + 3.9);
      float speck = smoothstep(r, r * 0.3, length(fract(g) - pos));
      color = mix(color, vec3(0.93, 0.92, 0.88), speck * 0.6);
    }
  }

  // One level of dither, so skies and walls don't band in 8 bits.
  color += (hash12(fragCoord + 3.7) + hash12(fragCoord + 17.3) - 1.0) / 255.0;

  fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
