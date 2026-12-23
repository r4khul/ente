#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform float uScene;
uniform float uSeed;
uniform vec3 uSun;
uniform vec3 uSunlight;
uniform vec3 uOverhead;
uniform vec3 uSkyline;

out vec4 fragColor;

const float kPrime = 4091.0;
const float kLakeLevel = 0.16;
const float kNowhere = 900.0;
const int kScout = 0;
const int kMarch = 1;
const int kRipple = 2;
const int kRelief = 3;
const int kShade = 4;
const int kDone = 5;

bool gMist;
bool gSea;
bool gCity;
bool gNight;
bool gSummit;
bool gDesert;

vec4 scramble(vec4 v) {
  return mod(v * mod(v * v + 1747.0, kPrime), kPrime);
}

vec4 dice(vec4 x, vec4 y) {
  return scramble(mod(scramble(mod(x, kPrime)) + y, kPrime)) / kPrime;
}

vec4 bumps(vec4 x, vec4 y) {
  vec4 left = floor(x);
  vec4 low = floor(y);
  vec4 u = smoothstep(0.0, 1.0, x - left);
  vec4 v = smoothstep(0.0, 1.0, y - low);
  left = mod(left, kPrime);
  low = mod(low, kPrime);
  vec4 sum = vec4(0.0);
  for (int i = 0; i < 2; i++) {
    float side = float(i);
    vec4 column = scramble(left + side);
    for (int j = 0; j < 2; j++) {
      float row = float(j);
      vec4 spot = column + low + row;
      spot -= kPrime * step(kPrime, spot);
      sum += scramble(spot) * abs(1.0 - side - u) * abs(1.0 - row - v);
    }
  }
  return sum / kPrime;
}

vec4 rough(vec4 x, vec4 y, int layers) {
  vec4 sum = vec4(0.0);
  float total = 0.0;
  float share = 1.0;
  for (int i = 0; i < 7; i++) {
    if (i >= layers) break;
    sum += share * bumps(x, y);
    total += share;
    share *= 0.53;
    vec4 across = 1.23 * x - 1.51 * y + 19.0;
    y = 1.51 * x + 1.23 * y - 7.0;
    x = across;
  }
  return sum / total;
}

vec4 peaks(vec4 x, vec4 z, int layers) {
  vec4 rise = 0.35 + 0.65 * smoothstep(0.3, 3.4, sqrt(x * x + (z + 1.0) * (z + 1.0)));
  if (!gSummit) {
    vec4 inlet = 0.8 * sin(x * 0.9 + uSeed) + 0.35 * sin(x * 2.3 - uSeed * 2.0);
    rise = smoothstep(0.3, 6.2, z + 0.40 * abs(x) + 0.45 * inlet);
  }
  vec4 a = 0.50 * x + uSeed * 1.37;
  vec4 b = 0.50 * z - uSeed * 0.91;
  vec4 height = vec4(0.0);
  vec4 rugged = vec4(1.0);
  float size = 0.80;
  for (int i = 0; i < 10; i++) {
    if (i >= layers) break;
    vec4 crease = abs(2.0 * bumps(a, b) - 1.0);
    vec4 crest = 1.0 - sqrt(crease * crease + (i < 2 ? 0.006 : 0.0006));
    height += size * rugged * crest * mix(crest, vec4(1.0), 0.25);
    rugged = clamp(0.10 + 0.95 * height, 0.0, 1.0);
    size *= i < 3 ? 0.47 : 0.53;
    vec4 across = 1.10 * a - 1.62 * b + 3.7;
    b = 1.62 * a + 1.10 * b + 8.9;
    a = across;
  }
  return height * rise;
}

vec4 dunes(vec4 x, vec4 z) {
  vec4 wander = rough(x * 0.55 + uSeed, z * 0.50 - uSeed, 2);
  vec4 height = vec4(0.0);
  float size = 0.34;
  vec4 along = 0.62 * z + 0.24 * x + 1.7 * wander + uSeed * 1.9;
  for (int i = 0; i < 2; i++) {
    vec4 phase = fract(along);
    float brink = i == 0 ? 0.74 : 0.50;
    vec4 windward = smoothstep(0.0, 1.0, phase / brink);
    vec4 lee = clamp((1.0 - phase) / (1.0 - brink), 0.0, 1.0);
    vec4 firm = lee * (0.4 + 0.6 * lee);
    vec4 soft = smoothstep(0.0, 1.0, lee);
    lee = i == 0 ? firm : soft;
    vec4 tall = 0.35 + 0.9 * wander;
    height += size * tall * min(windward, lee);
    size *= 0.22;
    along = 1.5 * z - 0.5 * x + 5.0 * wander + 3.0;
  }
  return height;
}

vec4 land(vec4 x, vec4 z, int layers) {
  vec4 height;
  if (gDesert) {
    height = dunes(x, z);
  } else {
    height = peaks(x, z, layers);
  }
  return height;
}

vec3 heaven(vec3 ray) {
  float thin = 0.17 / (max(ray.y, 0.0) + 0.17);
  vec3 apart = ray - uSun;
  float off = dot(apart, apart);
  vec3 color = mix(uOverhead, uSkyline, thin * thin * (1.6 - 0.6 * thin));
  float halo = 0.16 / (1.0 + 7.0 * off) + 0.20 / (1.0 + 90.0 * off);
  halo += 1.5 / (1.0 + 1500.0 * off) + 5.0 * exp(-off * 9000.0);
  return color + uSunlight * halo * (gNight ? 0.0 : 1.0);
}

vec3 through(vec3 color, vec3 ray, float t, float thickness) {
  vec3 pass = exp(-t * thickness * vec3(0.72, 0.95, 1.28));
  vec3 apart = ray - uSun;
  vec3 air = mix(uOverhead, uSkyline, 0.55) + uSunlight * 0.10 / (1.0 + 5.0 * dot(apart, apart));
  return mix(air, color, pass);
}

float shine(float facing) {
  float inside = sqrt(0.769 + facing * facing);
  float upright = (facing - inside) / (facing + inside);
  float level = (1.769 * facing - inside) / (1.769 * facing + inside);
  return 0.5 * (upright * upright + level * level);
}

vec3 terrain(vec3 n, float height, vec4 grit, float seen, vec3 ray, float t) {
  float direct = max(dot(n, uSun), 0.0) * smoothstep(0.0, 1.0, seen);
  vec3 dome = mix(uSkyline, uOverhead, 0.5 + 0.5 * n.y) * (0.22 + 0.62 * n.y);
  dome += uSunlight * 0.055 * max(-dot(n.xz, uSun.xz), 0.0);
  float grain = mix(0.5, grit.z, exp(-t * 0.8));
  vec3 color = mix(vec3(0.42, 0.26, 0.15), vec3(0.54, 0.36, 0.22), 0.5 * grain + 0.5 * grit.y);
  color *= uSunlight * direct * 1.2 + 1.15 * dome + 0.22 * uSkyline + 0.05 * uSunlight;
  float haze = 0.034;
  if (!gDesert) {
    vec3 stone = mix(vec3(0.075, 0.068, 0.064), vec3(0.265, 0.24, 0.21), 0.55 * grit.x + 0.45 * grit.w);
    vec3 meadow = mix(vec3(0.020, 0.032, 0.015), vec3(0.108, 0.106, 0.050), 0.6 * grit.x + 0.4 * grit.y);
    float gentle = smoothstep(0.50, 0.82, n.y + 0.10 * (grit.y - 0.5));
    color = mix(stone, meadow, gentle * (1.0 - smoothstep(0.62, 1.00, height + 0.3 * (grit.y - 0.5))));
    float frost = smoothstep(0.80, 1.05, height + 0.35 * (grit.y - 0.5) + 0.15 * (grit.x - 0.5));
    color = mix(color, vec3(0.80, 0.83, 0.88), frost * smoothstep(0.42, 0.62, n.y + 0.2 * (grit.x - 0.5)));
    color *= uSunlight * direct + dome * (gNight ? 5.0 : 1.0);
    haze = gNight ? 0.075 : 0.040;
  }
  return through(color, ray, t, haze);
}

vec3 galaxy(vec2 p, vec2 way, vec4 drift, vec4 dust, float strength) {
  vec3 color = mix(vec3(0.028, 0.041, 0.066), vec3(0.007, 0.011, 0.028), smoothstep(-0.10, 0.55, p.y));
  color += vec3(0.140, 0.074, 0.036) * exp(-9.0 * max(p.y + 0.05, 0.0)) * (1.0 - smoothstep(-0.45, 0.45, p.x));
  float spread = way.y * way.y;
  float disc = 1.0 / (1.0 + 34.0 * spread);
  float spine = 1.0 / (1.0 + 210.0 * spread);
  float heart = 1.0 / (1.0 + 9.0 * (way.x + 0.05) * (way.x + 0.05));
  disc *= disc;
  spine *= spine;
  vec3 warm = mix(vec3(0.080, 0.090, 0.126), vec3(0.225, 0.176, 0.138), heart * (0.4 + 0.6 * spine));
  color += warm * (0.42 * disc + 0.95 * spine * (0.3 + 0.7 * heart)) * (0.40 + 1.1 * dust.x) * (0.15 + 1.7 * dust.y);
  float lane = 0.8 * smoothstep(0.44, 0.68, dust.z) * spine;
  lane += 0.75 * smoothstep(0.48, 0.68, 0.5 * dust.w + 0.5 * dust.z) * disc;
  float centre = way.y + 0.05 * drift.y;
  lane += smoothstep(0.34, 0.60, 0.4 * dust.w + 0.6 * dust.z) / (1.0 + 2200.0 * centre * centre);
  lane = clamp(lane, 0.0, 1.0);
  color *= 1.0 - 0.74 * lane;
  vec3 points = vec3(0.0);
  float point = max(0.00080, 0.52 / uSize.y);
  for (int i = 0; i < 4; i++) {
    float cells = 24.0 * exp2(float(i));
    vec2 at = p * cells + float(i) * 37.0 + floor(uSeed * 40.0);
    vec2 cell = floor(at);
    vec4 star = dice(cell.x + vec4(0.0, 211.0, 503.0, 907.0), cell.y + vec4(0.0, 101.0, 307.0, 701.0));
    vec2 away = (at - cell - 0.12 - 0.76 * star.xy) / cells;
    float rank = star.z / (0.30 + 0.55 * disc);
    float power = rank < 1.0 ? 0.034 * exp2(-0.45 * float(i)) * pow(rank + 0.003, -0.8) : 0.0;
    float size = point * (1.0 + 0.5 * smoothstep(0.2, 0.7, power));
    float core = exp(-dot(away, away) / (size * size));
    vec3 tint = mix(vec3(1.0, 0.78, 0.60), vec3(0.72, 0.84, 1.0), star.w);
    points += tint * min(power, 1.1) * core * (i == 0 ? 1.0 : 0.7 + 0.9 * disc);
  }
  return color + points * (1.0 - 0.7 * lane) * smoothstep(-0.12, 0.18, p.y) * strength;
}

vec3 clouds(vec3 color, vec3 ray, vec4 wisp, float cover) {
  vec2 thick = max(wisp.xy + 0.10 * (wisp.z - 0.5) - (1.0 - cover), 0.0) * 7.5;
  float veil = (1.0 - exp(-thick.x)) * smoothstep(0.003, 0.11, ray.y);
  vec3 apart = ray - uSun;
  float glow = 0.20 + 0.34 / (1.0 + 4.0 * dot(apart, apart));
  vec3 lit = uSkyline * 0.80 + uSunlight * glow * (0.35 + 0.65 * exp(-thick.y * 1.1));
  vec3 shade = mix(uSkyline, uOverhead, 0.5);
  return mix(color, mix(shade, lit, 0.35 + 0.65 * exp(-thick.x * 0.55)), veil * 0.88);
}

vec3 foothills(vec3 color, vec2 p, vec4 form, float near) {
  vec3 air = mix(uSkyline, uOverhead, 0.24) * 0.92 + uSunlight * 0.04;
  float top = mix(0.14, -0.40, near) + (form.x - 0.5) * mix(0.20, 0.60, near);
  top += mix(0.003, 0.014, near) * (form.y - 0.5);
  float below = top - p.y;
  vec3 wood = mix(vec3(0.028, 0.038, 0.036), vec3(0.060, 0.072, 0.052), form.z) * (0.7 + 0.9 * uSkyline);
  float clear = mix(0.17, 1.0, pow(near, 0.66));
  clear *= 1.0 - mix(0.50, 0.14, near) * (1.0 - exp(-max(below, 0.0) * mix(5.0, 1.5, near))) * (0.4 + 1.2 * form.w);
  return mix(color, mix(air, wood, clear), smoothstep(-0.0015, 0.0015, below));
}

vec3 backdrop(vec3 ray, vec2 p, float cover, float starlight) {
  vec3 color = heaven(ray);
  bool cloudy = cover > 0.0 && ray.y >= 0.003;
  vec2 at = ray.xz / (max(ray.y, 0.003) + 0.10) + uSeed * 2.7;
  vec2 toward = at;
  vec2 dome = 1.10 * ray.xy / max(ray.z, 0.2) - vec2(0.0, 0.05);
  vec2 q = dome - vec2(0.0, 0.17);
  vec2 way = vec2(dot(q, vec2(0.41, 0.912)), dot(q, vec2(0.912, -0.41)));
  vec4 warp = vec4(0.0);
  for (int stage = 0; stage < 9; stage++) {
    if (stage < 2 && !gNight && !cloudy) continue;
    if (stage >= 2 && !gMist) break;
    float near = max(float(stage - 2), 0.0) / 6.0;
    float shift = float(stage - 2) * 13.0 + uSeed * 3.0;
    vec4 x = p.x * vec4(mix(2.4, 1.1, near), mix(150.0, 60.0, near), 27.0, 2.3) + shift;
    vec4 y = vec4(3.0 * shift, shift, p.y * 41.0, p.y * 5.0 + shift);
    int layers = 6;
    if (stage == 0) {
      x = at.x * vec4(0.6, 0.6, 1.0, 1.0) + vec4(0.0, 17.0, 0.0, 0.0);
      y = vec4(at.y * 0.6);
      layers = 2;
      if (gNight) {
        x = way.x * vec4(3.0, 3.0, 15.0, 15.0) + vec4(0.0, 23.0, 5.0, 41.0) + uSeed;
        y = way.y * vec4(4.0, 4.0, 21.0, 21.0);
        layers = 5;
      }
    }
    if (stage == 1) {
      x = vec4(at.x * 0.7, toward.x * 0.7, at.x * 3.1, at.x);
      y = vec4(at.y * 1.7, toward.y * 1.7, at.y * 9.0, at.y);
      if (gNight) {
        x = way.x * vec4(7.0, 70.0, 6.5, 19.0) + vec4(0.0, 3.0, 31.0, 57.0) + uSeed + 0.5 * warp.y;
        y = way.y * vec4(11.0, 70.0, 17.0, 36.0) + 0.7 * warp.w;
        layers = 7;
      }
    }
    vec4 noise = rough(x, y, layers);
    if (stage == 0) {
      warp = noise - 0.5;
      at += 0.9 * warp.xy;
      toward = at + uSun.xz * 0.22;
      way.y += 0.07 * warp.x + 0.026 * warp.z;
    }
    if (stage == 1) {
      color = gNight ? galaxy(dome, way, warp, noise, starlight) : clouds(color, ray, noise, cover);
    }
    if (stage >= 2) color = foothills(color, p, noise, near);
  }
  return color;
}

vec3 lamps(vec2 p) {
  vec3 color = mix(vec3(0.025, 0.017, 0.020), vec3(0.007, 0.011, 0.024), clamp(p.y + 0.5, 0.0, 1.0));
  color += vec3(0.050, 0.022, 0.010) / (1.0 + 60.0 * (p.y + 0.05) * (p.y + 0.05));
  for (int i = 0; i < 64; i++) {
    vec4 place = dice(float(i) + vec4(0.0, 100.0, 200.0, 300.0), vec4(floor(uSeed * 97.0)));
    vec4 look = dice(float(i) + vec4(400.0, 500.0, 600.0, 700.0), vec4(floor(uSeed * 97.0)));
    float size = mix(0.030, 0.088, place.z * place.z);
    vec2 at = vec2((place.x - 0.5) * 1.25, -0.05 + (place.y + look.x - 1.0) * 0.36);
    float edge = length(p - at) / size;
    float disc = (1.0 - smoothstep(0.94, 1.0, edge)) * (0.60 + 0.40 * smoothstep(0.50, 0.97, edge));
    vec3 tint = mix(vec3(1.0, 0.44, 0.13), vec3(1.0, 0.76, 0.44), place.w);
    if (look.y > 0.76) tint = mix(vec3(0.95, 0.15, 0.10), vec3(0.42, 0.66, 1.0), step(0.4, look.z));
    color += tint * disc * (0.10 + 0.30 * look.w * look.w) * mix(1.3, 0.7, place.z);
  }
  return color;
}

void main() {
  vec2 pixel = FlutterFragCoord().xy;
  vec2 p = vec2(pixel.x - 0.5 * uSize.x, 0.5 * uSize.y - pixel.y) / uSize.y;
  p *= clamp(uSize.y / uSize.x, 1.0, 1.25);
  gMist = uScene < 0.5;
  gSea = uScene > 0.5 && uScene < 1.5;
  gCity = uScene > 1.5 && uScene < 2.5;
  gNight = uScene > 2.5 && uScene < 3.5;
  gSummit = uScene > 3.5 && uScene < 4.5;
  gDesert = uScene > 5.5 && uScene < 6.5;
  bool grounded = uScene > 2.5 && uScene < 6.5;
  vec3 eye = vec3(0.0, 0.27, -1.0);
  vec3 ray = vec3(p.x, p.y + 0.10, 1.55);
  float cover = 0.50;
  if (gMist) {
    ray = vec3(p.x, p.y + 0.12, 1.6);
    cover = 0.44;
  }
  if (gSea) {
    eye = vec3(0.0, 0.55, 0.0);
    ray = vec3(p.x, p.y - 0.02, 1.5);
    cover = 0.56;
  }
  if (gNight) ray = vec3(p.x, p.y + 0.05, 1.10);
  if (gSummit) ray.y = p.y + 0.13;
  if (gDesert) {
    eye.y = 0.66;
    ray = vec3(p.x, p.y - 0.14, 1.7);
    cover = 0.0;
  }
  ray = normalize(ray);
  bool lake = gNight || (uScene > 4.5 && !gDesert);
  bool sunk = ray.y <= -0.0012;
  bool down = ray.y < 0.0;
  bool wet = (gSea && sunk) || (lake && down);
  float level = gSea ? 0.0 : kLakeLevel;
  float shore = kNowhere;
  if (wet) shore = (level - eye.y) / ray.y;
  vec2 pace = gDesert ? vec2(1.10, 0.00012) : vec2(0.80, 0.0003);
  float roof = gDesert ? 0.52 : 1.25;
  vec2 fine = gSea ? vec2(0.004, 0.0024) : vec2(0.0015, 0.002);
  vec2 calm = gSea ? vec2(0.100, 0.05) : vec2(gNight ? 0.00035 : 0.0007, 0.4);
  vec3 seen = ray;
  vec3 lap = vec3(0.0, 1.0, 0.0);
  vec3 n = lap;
  vec3 ground = eye;
  vec3 foot = eye;
  vec4 wave = vec4(0.0);
  vec4 grit = vec4(0.0);
  bool mirrored = false;
  float t = kNowhere;
  float reached = 0.08;
  float clear = 0.04;
  float steps = 0.0;
  float swell = 0.0;
  float height = 0.0;
  float sunny = 1.0;
  float span = 0.016;
  float e = 0.0;
  int mode = gSummit ? kScout : kMarch;
  for (int i = 0; i < 192; i++) {
    int now = mode;
    if (now == kDone) break;
    bool marching = now == kMarch;
    bool lofty = ray.y > 0.0 && eye.y + ray.y * reached > roof;
    bool ended = marching && (lofty || !grounded);
    vec4 d = reached + max(min(clear * pace.x, 0.16 + 0.05 * reached), (0.0045 + pace.y * steps) * reached) * vec4(0.25, 0.5, 0.75, 1.0);
    vec4 x = eye.x + ray.x * d;
    vec4 z = eye.z + ray.z * d;
    int detail = mirrored ? 4 : 6;
    if (now == kScout) {
      x = vec4(0.0, -0.4, 0.4, 0.0);
      z = vec4(-1.0, -0.4, -0.4, 0.2);
    }
    if (now == kRelief) {
      x = ground.x + e * vec4(-1.0, 1.0, 0.0, 0.0);
      z = ground.z + e * vec4(0.0, 0.0, -1.0, 1.0);
      detail = 10;
    }
    if (now == kShade) {
      d = span * vec4(1.0, 1.35, 1.8225, 2.46);
      x = foot.x + uSun.x * d;
      z = foot.z + uSun.z * d;
      detail = 5;
    }
    vec4 h = vec4(0.0);
    bool sampling = now != kRipple && !ended;
    if (sampling) h = land(x, z, detail);
    if (now == kScout) {
      eye.y = max(max(max(h.x, h.y), max(h.z, h.w)) + 0.25, 0.95);
      mode = kMarch;
    }
    if (marching && !ended) {
      vec4 gap = eye.y + ray.y * d - h;
      vec2 under = vec2(d.w, gap.w);
      if (gap.z < 0.0) under = vec2(d.z, gap.z);
      if (gap.y < 0.0) under = vec2(d.y, gap.y);
      if (gap.x < 0.0) under = vec2(d.x, gap.x);
      vec2 over = vec2(reached, clear);
      if (under.x > d.x) over = vec2(d.x, gap.x);
      if (under.x > d.y) over = vec2(d.y, gap.y);
      if (under.x > d.z) over = vec2(d.z, gap.z);
      reached = d.w;
      clear = gap.w;
      steps += 1.0;
      float limit = mirrored ? 14.0 : min(16.0, shore);
      bool struck = under.y < 0.0;
      bool spent = steps > 87.5 && reached <= limit;
      if (struck) t = mix(over.x, under.x, over.y / (over.y - under.y));
      if (spent && !struck) t = reached;
      ended = struck || spent || reached > limit;
    }
    if (ended) {
      bool last = mirrored || shore > t || shore >= kNowhere;
      bool solid = t < kNowhere;
      mode = last ? (solid ? kRelief : kDone) : kRipple;
      if (!last) {
        mirrored = true;
        eye += ray * shore;
        t = kNowhere;
      }
      ground = eye + ray * t;
      e = (gDesert ? 0.0022 : 0.0011) * t + 0.0004;
      if (gDesert) ground -= ray * 0.006 * t;
    }
    float ripple = fine.x + fine.y * shore;
    vec2 spot = eye.xz;
    if (gSea) spot = spot * 1.9 + uSeed;
    vec4 wx = spot.x + ripple * vec4(-1.0, 1.0, 0.0, 0.0);
    vec4 wz = spot.y + ripple * vec4(0.0, 0.0, -1.0, 1.0);
    bool second = swell > 0.5;
    vec4 blend = second ? vec4(3.1, -1.0, 6.0, 9.0) : vec4(0.60, 0.25, 1.45, 0.0);
    if (!gSea) blend = vec4(9.0, 0.0, 34.0, 0.0);
    vec4 a = wx * blend.x + wz * blend.y;
    vec4 b = wz * blend.z + blend.w;
    int layers = gSea && !second ? 7 : 5;
    float duneZ = ground.z * 2.1;
    float rockZ = height * 46.0;
    if (now == kRelief) {
      height = 0.25 * (h.x + h.y + h.z + h.w);
      rockZ = height * 46.0;
      a = ground.x * vec4(31.0, 5.0, 380.0, 2.1);
      b = vec4(ground.z * vec3(31.0, 5.0, 380.0), gDesert ? duneZ : rockZ);
    }
    vec4 noise = vec4(0.0);
    bool asking = now == kRipple || now == kRelief;
    if (asking) noise = rough(a, b, layers);
    if (now == kRipple) {
      wave += (second ? 0.42 : 1.0) * noise;
      swell += 1.0;
      if (!gSea || second) {
        vec2 slope = vec2(wave.x - wave.y, wave.z - wave.w) * (calm.x / (ripple * (1.0 + calm.y * shore)));
        lap = normalize(vec3(slope.x, 1.0, slope.y));
        ray = reflect(seen, lap);
        ray.y = abs(ray.y) + (gSea ? 0.01 : 0.0005);
        if (gSea) ray = normalize(ray);
        reached = 0.08;
        clear = 0.04;
        steps = 0.0;
        mode = kMarch;
      }
    }
    if (now == kRelief) {
      grit = noise;
      vec2 tilt = vec2(h.x - h.y, h.z - h.w) / (2.0 * e);
      if (gDesert) {
        float line = ground.z * 150.0 + ground.x * 52.0 + 16.0 * grit.w + 5.0 * grit.y;
        float strength = 0.24 * (1.0 - smoothstep(0.4, 3.0, t)) * smoothstep(0.35, 0.6, grit.w);
        tilt += strength * cos(line) * vec2(0.33, 0.94);
      }
      n = normalize(vec3(tilt.x, 1.0, tilt.y));
      foot = vec3(ground.x, height, ground.z) + n * 0.004;
      mode = dot(n, uSun) > 0.0 ? kShade : kDone;
    }
    if (now == kShade) {
      vec4 gap = foot.y + uSun.y * d - h;
      vec4 disc = 0.5 + gap / (d * 0.07);
      sunny = min(sunny, min(min(disc.x, disc.y), min(disc.z, disc.w)));
      span *= 3.3215;
      if (sunny <= 0.0 || span > 6.0) mode = kDone;
    }
  }
  vec3 color = vec3(0.0);
  if (t < kNowhere) color = terrain(n, height, grit, sunny, ray, t);
  if (t >= kNowhere && !gCity) {
    color = backdrop(ray, p, gSea && mirrored ? 0.0 : cover, mirrored ? 0.3 : 1.0);
  }
  if (mirrored) {
    float gloss = shine(max(dot(-seen, lap), 0.0));
    vec3 deep = vec3(0.018, 0.045, 0.050) * (gNight ? 0.1 : 1.0);
    float far = shore;
    if (gSea) {
      deep = mix(uOverhead, vec3(0.010, 0.060, 0.075), 0.6) * 0.62;
      deep += vec3(0.0, 0.030, 0.026) * smoothstep(0.60, 0.95, wave.x);
      color = mix(color, uSkyline * 0.80 + uSunlight * 0.12, 0.45);
      far = shore * 0.11;
    } else {
      gloss = min(gloss * 1.15, 0.93);
    }
    color = mix(deep, color, gloss);
    if (gSea) {
      vec3 apart = ray - uSun;
      color += uSunlight * 1.7 * exp(-95.0 * dot(apart, apart));
    }
    color = through(color, seen, far, 0.05);
  }
  if (gCity) color = lamps(p);
  if (gNight) color *= 1.28;
  vec2 corner = pixel / uSize - 0.5;
  color *= 1.0 - 0.55 * dot(corner, corner);
  color = pow(max(color, 0.0), vec3(1.326));
  color /= color + 0.080;
  bool probing = uScene > 6.5;
  vec4 spots = probing ? uSeed + vec4(0.0, 1.0, 2.0, 3.0) : floor(pixel.x) + vec4(0.0, 1201.0, 2203.0, 3301.0);
  vec4 speck = dice(spots, floor(pixel.y) + vec4(floor(uSeed * 50.0)));
  color += (speck.x + speck.y - speck.z - speck.w) * mix(0.016, 0.007, color.g);
  if (probing) color = speck.xyz;
  fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
