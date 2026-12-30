// Shuttr — video look shader. Runs on every frame of a recording after it's
// shot (never live), inside Media3 Transformer. Parameters come from the
// Dart VideoLook (lib/features/video/video_look.dart) via VideoLookEffect.kt.
//
// Coordinates: uv 0-1, origin bottom-left, so "the bottom of the picture"
// (where VHS head-switching noise lives) is uv.y near 0.

precision highp float;

uniform sampler2D uTexSampler;
uniform sampler2D uLut;         // 33^3 LUT packed as a 1089x33 strip
uniform float uHasLut;
uniform vec2 uSize;             // output size in px
uniform float uTime;            // seconds since start
uniform float uSeed;

uniform float uExposure;
uniform float uContrast;
uniform float uSaturation;
uniform float uBlackLift;
uniform float uVignette;
uniform float uLumaBlur;
uniform float uChromaBlur;
uniform float uChromaShift;
uniform float uSharpen;
uniform float uNoise;
uniform float uChromaNoise;
uniform float uGrain;
uniform float uLineJitter;
uniform float uTracking;
uniform float uHeadSwitch;
uniform float uInterlace;
uniform float uDropout;
uniform float uSmear;
uniform float uBlocks;
uniform float uGateWeave;
uniform float uFlicker;
uniform float uDust;
uniform float uGateMask;
uniform float uWobble;
uniform float uNightVision;

varying vec2 vTexSamplingCoord;

float hash12(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

float valueNoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = hash12(i);
  float b = hash12(i + vec2(1.0, 0.0));
  float c = hash12(i + vec2(0.0, 1.0));
  float d = hash12(i + vec2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// YIQ: the NTSC colour space tape stored. Luma and chroma are recorded with
// very different bandwidth, which is where the VHS smear comes from.
vec3 rgb2yiq(vec3 c) {
  return vec3(dot(c, vec3(0.299, 0.587, 0.114)),
              dot(c, vec3(0.596, -0.274, -0.322)),
              dot(c, vec3(0.211, -0.523, 0.312)));
}

vec3 yiq2rgb(vec3 c) {
  return vec3(c.x + 0.956 * c.y + 0.621 * c.z,
              c.x - 0.272 * c.y - 0.647 * c.z,
              c.x - 1.106 * c.y + 1.703 * c.z);
}

vec3 sampleLut(vec3 color) {
  float size = 33.0;
  float scale = size - 1.0;
  vec3 c = clamp(color, 0.0, 1.0) * scale;
  float bLow = floor(c.b);
  float bHigh = min(bLow + 1.0, scale);
  float bFrac = c.b - bLow;
  vec2 texel = vec2(1.0 / (size * size), 1.0 / size);
  // GLUtils uploads the PNG's first row at t = 0, which is exactly green = 0
  // in the strip layout, so no flip is needed here.
  vec2 uvLow = vec2((bLow * size + c.r + 0.5) * texel.x, (c.g + 0.5) * texel.y);
  vec2 uvHigh = vec2((bHigh * size + c.r + 0.5) * texel.x, (c.g + 0.5) * texel.y);
  return mix(texture2D(uLut, uvLow).rgb, texture2D(uLut, uvHigh).rgb, bFrac);
}

vec3 src(vec2 uv) {
  return texture2D(uTexSampler, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
}

float lumaAt(vec2 uv) {
  return dot(src(uv), vec3(0.299, 0.587, 0.114));
}

void main() {
  vec2 uv = vTexSamplingCoord;
  // The look is set for a 640 px picture; `px` is one of those pixels.
  vec2 px = vec2(1.0 / 640.0, 1.0 / 640.0 * uSize.x / uSize.y);
  if (uSize.y > uSize.x) px = vec2(1.0 / 480.0, 1.0 / 640.0);
  vec2 fc = floor(uv * uSize);
  float frame = floor(uTime * 30.0 + 0.5);
  float line = floor((1.0 - uv.y) / px.y);  // scan line, top = 0

  // --- Geometry: film gate weave, rolling shutter, line jitter ------------
  if (uGateWeave > 0.0) {
    float f18 = floor(uTime * 18.0);
    uv += (vec2(hash12(vec2(f18, uSeed)), hash12(vec2(f18, uSeed + 5.0))) - 0.5)
        * uGateWeave * vec2(0.004, 0.006);
  }
  if (uWobble > 0.0) {
    // Cheap CMOS reads top to bottom, so hand shake bends verticals.
    uv.x += sin(uv.y * 5.0 + uTime * 9.0) * sin(uTime * 2.3) * uWobble * 0.004;
  }
  if (uLineJitter > 0.0) {
    // The tape never runs quite evenly: neighbouring lines wander together,
    // and each one a hair on its own.
    float slow = valueNoise(vec2(line / 22.0, frame * 0.9 + uSeed)) - 0.5;
    float fast = hash12(vec2(line, frame + uSeed)) - 0.5;
    uv.x += (slow * 2.4 + fast * 0.7) * uLineJitter * px.x;
  }

  // Tracking: a band of torn, noisy lines drifting up the frame now and
  // then, like a worn tape.
  float trackingBand = 0.0;
  if (uTracking > 0.0) {
    float episode = floor(uTime / 3.0);
    float active = step(1.0 - uTracking * 0.6, hash12(vec2(episode, uSeed + 3.0)));
    float pos = fract(uTime * 0.35 + hash12(vec2(episode, uSeed)));
    trackingBand = active * smoothstep(0.03, 0.0, abs(uv.y - pos));
    uv.x += trackingBand * (hash12(vec2(line, frame)) - 0.3) * 0.02;
  }

  // Head switching: the last few lines of a tape picture lean away.
  float headBand = 0.0;
  if (uHeadSwitch > 0.0) {
    headBand = clamp(1.0 - uv.y / (7.0 * px.y), 0.0, 1.0);
    uv.x -= headBand * headBand * uHeadSwitch * (0.10 + 0.03 * hash12(vec2(line, frame)));
  }

  // --- What the tape or the cheap chip could hold: some detail in the
  //     brightness, hardly any in the colour ----------------------------------
  float y = 0.0;
  float yw = 0.0;
  vec2 iq = vec2(0.0);
  float sum = 0.0;
  for (int i = -4; i <= 4; i++) {
    float fi = float(i);
    float w = exp(-fi * fi / 5.0);
    y += w * lumaAt(uv + vec2(fi * 0.63 * uLumaBlur * px.x, 0.0));
    // Colour is also shared between lines, so it sinks a little.
    iq += w * rgb2yiq(src(uv + vec2((fi * 0.63 * uChromaBlur - uChromaShift) * px.x,
                                    (0.5 + 0.12 * uChromaBlur) * px.y * (mod(abs(fi), 2.0) * 2.0 - 1.0)))).yz;
    yw += w * lumaAt(uv + vec2((fi - 0.4) * (0.9 + 0.75 * uLumaBlur) * px.x, 0.0));
    sum += w;
  }
  y /= sum; yw /= sum; iq /= sum;

  // Two fields, half a frame apart: only every other line is new, the rest is
  // filled in from its neighbours, so fine edges shimmer.
  if (uInterlace > 0.0) {
    float filled = mod(line + frame, 2.0);
    float between = 0.5 * (lumaAt(uv + vec2(0.0, px.y)) + lumaAt(uv - vec2(0.0, px.y)));
    y += filled * uInterlace * (between - lumaAt(uv));
  }

  // The camera sharpened what was left, which leaves a pale and a dark line
  // beside every edge, stronger after it than before.
  y += clamp((y - yw) * uSharpen * 1.8, -0.16, 0.16);

  // Early clips were a run of small photos, squeezed hard: in every 8 px
  // block, detail too faint to be worth the space is gone.
  if (uBlocks > 0.0) {
    vec2 cell = floor(vec2(uv.x / px.x, uv.y / px.y) / 8.0);
    vec2 at = (cell * 8.0 + 4.0) * px;
    float mean = 0.0;
    vec2 meanIq = vec2(0.0);
    for (int i = 0; i < 4; i++) {
      float k = float(i);
      vec2 o = vec2(mod(k, 2.0) - 0.5, floor(k / 2.0) - 0.5) * 4.0 * px;
      vec3 c = rgb2yiq(src(at + o));
      mean += c.x * 0.25;
      meanIq += c.yz * 0.25;
    }
    float d = y - mean;
    float lost = 0.030 * uBlocks;
    y = mean + sign(d) * max(abs(d) - lost, 0.0);
    iq = mix(iq, meanIq, 0.65 * uBlocks);
  }
  vec3 color = yiq2rgb(vec3(y, iq));

  // A light too bright for the chip leaked down its whole column as it was
  // read out: a pale violet streak from top to bottom.
  if (uSmear > 0.0) {
    float leak = 0.0;
    for (int i = 0; i < 20; i++) {
      float at = (float(i) + 0.5) / 20.0;
      float v = lumaAt(vec2(uv.x, at)) * 0.5
              + lumaAt(vec2(uv.x - 2.0 * px.x, at)) * 0.25
              + lumaAt(vec2(uv.x + 2.0 * px.x, at)) * 0.25;
      leak += smoothstep(0.965, 1.0, v);
    }
    // One small light shows; a whole bright sky must not wash the frame.
    leak = leak / 20.0;
    leak = leak * exp(-leak * 6.0) * 2.4;
    color += vec3(0.80, 0.62, 1.0) * leak * uSmear;
  }

  // --- Tone + colour --------------------------------------------------------
  color *= exp2(uExposure);
  color = (color - 0.5) * uContrast + 0.5;
  color = uBlackLift + max(color, vec3(0.0)) * (1.0 - uBlackLift);
  if (uHasLut > 0.5) color = sampleLut(color);
  float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
  color = mix(vec3(lum), color, uSaturation);

  // Night vision: IR picture in phosphor green, highlights bloom.
  if (uNightVision > 0.0) {
    float ir = clamp(lum * 1.4, 0.0, 1.0);
    vec3 green = vec3(0.25, 1.0, 0.35) * ir + vec3(0.02, 0.06, 0.03);
    color = mix(color, green, uNightVision);
  }

  // --- Noise ---------------------------------------------------------------
  vec2 at640 = vec2(uv.x / px.x, line);
  float torn = 1.0 + trackingBand * 9.0 + step(0.05, headBand) * 5.0;
  // Most in the dark, least in the light, as on any chip.
  float dark = 1.25 - 0.85 * clamp(lum, 0.0, 1.0);
  if (uNoise > 0.0) {
    // Drawn out along the line as far as the picture itself is soft.
    float n = valueNoise(vec2(at640.x / (0.9 + uLumaBlur), line * 1.7 + frame * 37.0 + uSeed)) - 0.5;
    n += 0.5 * (hash12(vec2(floor(at640.x), line) + frame * 17.0 + uSeed) - 0.5);
    color += n * uNoise * dark;
    // Torn tape is white streaks along the line, not colour.
    float streak = valueNoise(vec2(at640.x / 14.0, line * 3.1 + frame * 11.0 + uSeed));
    color = mix(color, vec3(0.86), (torn - 1.0) * 0.11 * smoothstep(0.52, 0.80, streak));
  }
  if (uChromaNoise > 0.0) {
    // Colour noise comes in soft blotches, as wide as the colour is soft.
    vec2 c = vec2(at640.x / (3.0 + uChromaBlur * 2.2), line / 2.5 + frame * 23.0);
    vec2 n = vec2(valueNoise(c + uSeed), valueNoise(c + uSeed + 71.0)) - 0.5;
    color += yiq2rgb(vec3(0.0, n * uChromaNoise * dark * (0.6 + 0.4 * min(torn, 3.0))));
  }
  if (uDropout > 0.0) {
    // A speck of missing tape: a short white dash with a fading tail.
    float roll = hash12(vec2(line * 1.31, frame + uSeed));
    float start = hash12(vec2(line, frame * 1.7 + uSeed));
    float along = (uv.x - start) / 0.06;
    float dash = step(roll, 0.0016 * uDropout) * step(0.0, along) * exp(-along * 2.5);
    color = mix(color, vec3(0.92), dash * step(along, 4.0));
  }
  if (uGrain > 0.0) {
    float g = valueNoise(fc / 1.6 + frame * 31.7) - 0.5;
    color += g * uGrain * (0.4 + 2.4 * lum * (1.0 - lum));
  }

  // --- Film: projector flicker, dust and scratches -------------------------
  if (uFlicker > 0.0) {
    color *= 1.0 + (hash12(vec2(floor(uTime * 18.0), uSeed)) - 0.5) * uFlicker * 0.14;
  }
  if (uDust > 0.0) {
    float f18 = floor(uTime * 18.0);
    // A few specks per frame, different every frame.
    vec2 cell = floor(uv * vec2(14.0, 10.0));
    vec2 f = fract(uv * vec2(14.0, 10.0));
    if (hash12(cell + f18 * 3.1) < 0.025 * uDust) {
      vec2 p = vec2(hash12(cell + f18), hash12(cell + f18 + 9.0));
      float r = 0.03 + 0.06 * hash12(cell + 2.0);
      float speck = smoothstep(r, r * 0.3, length((f - p) * vec2(1.4, 1.0)));
      color = mix(color, vec3(0.05), speck * 0.8);
    }
    // A vertical scratch that hangs around for a second or two.
    float scratchEp = floor(uTime * 0.7);
    if (hash12(vec2(scratchEp, uSeed + 1.0)) < 0.5 * uDust) {
      float sx = hash12(vec2(scratchEp, uSeed + 2.0)) + (hash12(vec2(f18, 4.0)) - 0.5) * 0.004;
      float s = smoothstep(1.5 * px.x, 0.0, abs(uv.x - sx));
      color += s * 0.35;
    }
  }

  // --- Lens / gate ----------------------------------------------------------
  vec2 p = (uv - 0.5) * vec2(uSize.x / uSize.y, 1.0);
  if (uVignette > 0.0) {
    float v = smoothstep(0.95, 0.3, length(p) * (0.7 + uVignette * 0.6));
    color *= mix(1.0, v, uVignette);
  }
  if (uGateMask > 0.0) {
    vec2 halfSize = vec2(0.5 * uSize.x / uSize.y, 0.5) * 0.98;
    vec2 q = abs(p) - halfSize + 0.08;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.08;
    color *= 1.0 - uGateMask * smoothstep(-0.02, 0.01, d);
  }

  gl_FragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
