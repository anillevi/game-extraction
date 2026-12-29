import Foundation

public enum MetalShaderSource {
    public static let source: String = #"""
#include <metal_stdlib>
using namespace metal;

// ============================================================
// SHARED STRUCTS (must match Swift layout byte-for-byte)
// ============================================================

struct VertexIn {
    float3 position [[attribute(0)]];
    float3 normal   [[attribute(1)]];
    float2 uv       [[attribute(2)]];
};

struct PointLightGPU {
    float4 positionAndRadius; // xyz = world pos, w = radius
    float4 colorAndIntensity; // rgb = linear color, w = intensity
};

struct SpotLightGPU {
    float4 positionAndRange;  // xyz = world pos, w = range
    float4 directionAndCos;   // xyz = normalized dir, w = outer cos angle
    float4 colorAndIntensity; // rgb = color, w = intensity
    float4 extra;             // x = inner cos angle, y = castsShadow (1/0), zw = unused
};

struct FrameUniforms {
    float4x4 viewProj;
    float4x4 moonViewProj;
    float4x4 flashlightViewProj;
    float4 cameraPosAndTime;      // xyz = cam pos, w = time
    float4 fogColorAndDensity;    // rgb = fog color, w = density
    float4 moonDirAndIntensity;   // xyz = dir toward moon, w = intensity
    float4 styleParams;           // x = overdriveBlend (0..1), y = damageFlash (0..1), z = bleedPulse (0..1), w = bloomStrength
    int pointLightCount;
    int spotLightCount;
    int pad0;
    int pad1;
    PointLightGPU pointLights[32];
    SpotLightGPU spotLights[6];
};

struct InstanceDrawUniforms {
    float4x4 model;
    float4 baseColor;        // rgb = tint, a = opacity
    float4 emissive;         // rgb = HDR emissive, a = uvScale
    float4 materialParams;   // x = roughness, y = metallic, z = clearcoat, w = materialType (0=std, 1=wetAsphalt, 2=bloodDecal, 3=unlit/emissive)
};

struct ShadowUniforms {
    float4x4 lightViewProj;
    float4x4 model;
};

struct GPUParticle {
    float4 posAndSize;       // xyz = world pos, w = scale
    float4 velAndLife;       // xyz = velocity, w = age
    float4 colorAndMaxLife;  // rgb = color, w = maxLife (<=0 means dead)
    float4 meta;             // x = type (0=blood, 1=spark, 2=casing, 3=smoke, 4=gib), y = floorY, z = bounce, w = seed
};

struct ParticleSimParams {
    float dt;
    float time;
    float playerX;
    float playerZ;
    uint count;
    float rainEnabled;
    float pad0;
    float pad1;
};

struct RainStreak {
    float4 posAndSpeed;      // xyz = offset/world pos, w = fall speed
    float4 meta;             // x = length, y = alpha, zw = unused
};

// ============================================================
// SHADOW PASS
// ============================================================

vertex float4 shadow_vertex(
    VertexIn in [[stage_in]],
    constant ShadowUniforms& u [[buffer(1)]]
) {
    return u.lightViewProj * u.model * float4(in.position, 1.0);
}

// ============================================================
// FORWARD+ PBR + WET ASPHALT REFLECTIONS + FLASHLIGHT SHADOWS
// ============================================================

struct PBRVertexOut {
    float4 clipPos [[position]];
    float3 worldPos;
    float3 worldNormal;
    float2 uv;
    float4 moonShadowPos;
    float4 flashShadowPos;
};

vertex PBRVertexOut pbr_vertex(
    VertexIn in [[stage_in]],
    constant FrameUniforms& frame [[buffer(1)]],
    constant InstanceDrawUniforms& inst [[buffer(2)]]
) {
    PBRVertexOut out;
    float4 wp = inst.model * float4(in.position, 1.0);
    out.worldPos = wp.xyz;
    float3x3 normalMat = float3x3(inst.model[0].xyz, inst.model[1].xyz, inst.model[2].xyz);
    out.worldNormal = normalize(normalMat * in.normal);
    out.uv = in.uv * inst.emissive.w;
    out.clipPos = frame.viewProj * wp;
    out.moonShadowPos = frame.moonViewProj * wp;
    out.flashShadowPos = frame.flashlightViewProj * wp;
    return out;
}

static float sampleShadowPCF(
    depth2d<float> shadowMap,
    sampler shadowSamp,
    float4 shadowClip,
    float bias
) {
    float3 proj = shadowClip.xyz / max(shadowClip.w, 1e-5);
    float2 uv = proj.xy * 0.5 + 0.5;
    uv.y = 1.0 - uv.y;
    if (uv.x < 0.002 || uv.x > 0.998 || uv.y < 0.002 || uv.y > 0.998 || proj.z < 0.0 || proj.z > 1.0) {
        return 1.0;
    }
    float2 texel = 1.0 / float2(shadowMap.get_width(), shadowMap.get_height());
    float lit = 0.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            float d = shadowMap.sample(shadowSamp, uv + float2(x, y) * texel * 1.4);
            lit += (proj.z - bias <= d) ? 1.0 : 0.0;
        }
    }
    return lit / 9.0;
}

static float distributionGGX(float NdotH, float roughness) {
    float a = max(roughness * roughness, 0.008);
    float a2 = a * a;
    float denom = (NdotH * NdotH * (a2 - 1.0) + 1.0);
    return a2 / max(3.14159265 * denom * denom, 1e-5);
}

static float3 fresnelSchlick(float cosTheta, float3 F0) {
    return F0 + (1.0 - F0) * pow(clamp(1.0 - cosTheta, 0.0, 1.0), 5.0);
}

static float3 evalPBRLight(
    float3 N,
    float3 V,
    float3 L,
    float3 albedo,
    float roughness,
    float metallic,
    float clearcoat,
    float3 radiance
) {
    float NdotL = max(dot(N, L), 0.0);
    if (NdotL <= 0.0) return float3(0.0);

    float3 H = normalize(V + L);
    float NdotV = max(dot(N, V), 0.001);
    float NdotH = max(dot(N, H), 0.0);
    float HdotV = max(dot(H, V), 0.0);

    float3 F0 = mix(float3(0.04), albedo, metallic);
    float D = distributionGGX(NdotH, roughness);
    float3 F = fresnelSchlick(HdotV, F0);
    float k = (roughness + 1.0);
    k = (k * k) / 8.0;
    float G = (NdotV / (NdotV * (1.0 - k) + k)) * (NdotL / (NdotL * (1.0 - k) + k));

    float3 spec = (D * G * F) / max(4.0 * NdotV * NdotL, 0.001);
    float3 kD = (float3(1.0) - F) * (1.0 - metallic);
    float3 color = (kD * albedo / 3.14159265 + spec) * radiance * NdotL;

    // Wet clearcoat mirror highlight (rain puddles & wet blood!)
    if (clearcoat > 0.01) {
        float Dc = distributionGGX(NdotH, mix(0.14, 0.035, clearcoat));
        float Fc = 0.04 + 0.96 * pow(clamp(1.0 - HdotV, 0.0, 1.0), 5.0);
        color += float3(Dc * Fc * clearcoat * 0.55) * radiance * NdotL;
    }
    return color;
}

fragment float4 pbr_fragment(
    PBRVertexOut in [[stage_in]],
    constant FrameUniforms& frame [[buffer(1)]],
    constant InstanceDrawUniforms& inst [[buffer(2)]],
    texture2d<float> albedoTex [[texture(0)]],
    texture2d<float> normalTex [[texture(1)]],
    texture2d<float> roughTex [[texture(2)]],
    depth2d<float> moonShadow [[texture(3)]],
    depth2d<float> flashShadow [[texture(4)]],
    sampler texSamp [[sampler(0)]],
    sampler shadowSamp [[sampler(1)]]
) {
    float4 sampled = albedoTex.sample(texSamp, in.uv);
    float alpha = sampled.a * inst.baseColor.a;
    if (alpha < 0.02) discard_fragment();

    int matType = int(inst.materialParams.w + 0.5);
    float3 albedo = sampled.rgb * inst.baseColor.rgb;

    // Unlit / Emissive neon & tracers
    if (matType == 3) {
        float3 col = albedo + inst.emissive.rgb;
        return float4(col, alpha);
    }

    // Soft Volumetric Flashlight Mist Cone (silky feathered edges & smooth distance fade!)
    if (matType == 4) {
        float3 Nv = normalize(in.worldNormal);
        float3 Vv = normalize(frame.cameraPosAndTime.xyz - in.worldPos);
        float fresnelSoft = pow(clamp(abs(dot(Nv, Vv)), 0.0, 1.0), 1.65);
        float distFade = pow(clamp(1.0 - in.uv.y, 0.0, 1.0), 2.15) * smoothstep(0.0, 0.12, in.uv.y);
        float mistAlpha = alpha * fresnelSoft * distFade;
        return float4(albedo * 1.15 + inst.emissive.rgb * 0.4, mistAlpha);
    }

    // Road Center Stripe (repeat vertically only along boulevard, never horizontally!)
    if (matType == 5) {
        float2 roadUV = float2(in.uv.x / max(inst.emissive.w, 1.0), in.uv.y);
        float4 st = albedoTex.sample(texSamp, roadUV);
        float stAlpha = st.a * inst.baseColor.a;
        if (stAlpha < 0.02) discard_fragment();
        albedo = st.rgb * inst.baseColor.rgb;
        alpha = stAlpha;
    }

    // Stylized Kill Bill Katana Crimson Slash Trail (tapered arc + glowing razor core!)
    if (matType == 6) {
        float taper = sin(clamp(in.uv.x, 0.0, 1.0) * 3.14159265);
        float edgeSharp = smoothstep(0.0, 0.35, in.uv.y) * smoothstep(1.0, 0.72, in.uv.y);
        float core = smoothstep(0.55, 0.92, in.uv.y) * taper;
        float trailAlpha = alpha * taper * edgeSharp;
        float3 crimson = float3(2.4, 0.04, 0.10);
        float3 whiteCore = float3(2.8, 1.9, 1.95);
        return float4(mix(crimson, whiteCore, core * 0.65), trailAlpha);
    }

    float3 N = normalize(in.worldNormal);
    float roughSample = roughTex.sample(texSamp, in.uv).r;
    float roughness = clamp(inst.materialParams.x * (0.45 + roughSample * 0.85), 0.04, 0.98);
    float metallic = inst.materialParams.y;
    float clearcoat = inst.materialParams.z;
    float time = frame.cameraPosAndTime.w;

    // Subtle tangent-free normal perturbation from normal map
    float3 nTex = normalTex.sample(texSamp, in.uv).xyz * 2.0 - 1.0;
    if (abs(N.y) > 0.7) {
        N = normalize(float3(N.x + nTex.x * 0.35, N.y, N.z + nTex.y * 0.35));
    } else {
        N = normalize(N + float3(nTex.x * 0.22, nTex.y * 0.22, nTex.x * 0.22));
    }

    // Wet Asphalt Procedural Standing Puddles + Animated Rain Ripples!
    if (matType == 1) {
        float2 p = in.worldPos.xz * 0.14;
        float puddleNoise = sin(p.x * 1.7 + cos(p.y * 1.9)) * 0.36
                          + cos(p.y * 2.4 - sin(p.x * 1.6)) * 0.36
                          + sin((p.x + p.y) * 1.3) * 0.28;
        float puddleMask = smoothstep(0.18, 0.52, puddleNoise);
        // Keep boulevard extra rain-slicked
        float roadBoost = 1.0 - smoothstep(10.0, 16.0, abs(in.worldPos.x));
        float wet = clamp(puddleMask * 0.85 + roadBoost * 0.32, 0.0, 1.0);

        roughness = mix(roughness, 0.045, wet);
        clearcoat = mix(clearcoat, 1.0, wet);
        albedo *= mix(1.0, 0.66, wet);

        // Animated raindrop ripple rings inside puddles
        if (wet > 0.25) {
            float2 cell = floor(in.worldPos.xz * 0.85);
            float2 local = fract(in.worldPos.xz * 0.85) - 0.5;
            float seed = fract(sin(dot(cell, float2(127.1, 311.7))) * 43758.5453);
            float tRipple = fract(time * 0.95 + seed);
            float distR = length(local);
            float ring = sin((distR - tRipple * 0.45) * 42.0) * exp(-distR * 8.0) * (1.0 - tRipple);
            float2 grad = normalize(local + 1e-4) * ring * 0.09 * wet;
            N = normalize(float3(grad.x, 1.0, grad.y));
        }
    }

    float3 V = normalize(frame.cameraPosAndTime.xyz - in.worldPos);

    // Ambient moonlit hemisphere bounce
    float3 skyAmb = float3(0.11, 0.17, 0.28);
    float3 groundAmb = float3(0.035, 0.04, 0.055);
    float3 lighting = albedo * mix(groundAmb, skyAmb, N.y * 0.5 + 0.5) * 0.95;

    // 1. Directional Moonlight with PCF shadows
    float3 moonL = normalize(frame.moonDirAndIntensity.xyz);
    float moonVis = sampleShadowPCF(moonShadow, shadowSamp, in.moonShadowPos, 0.0022);
    lighting += evalPBRLight(N, V, moonL, albedo, roughness, metallic, clearcoat,
                             float3(0.45, 0.62, 0.92) * frame.moonDirAndIntensity.w * (0.22 + 0.78 * moonVis));

    // 2. Dynamic Point Lights (Streetlamps, Neon, SWAT Strobes, Extraction Flares, Muzzle Flashes)
    for (int i = 0; i < frame.pointLightCount; i++) {
        PointLightGPU pl = frame.pointLights[i];
        float3 toL = pl.positionAndRadius.xyz - in.worldPos;
        float dist = length(toL);
        float radius = pl.positionAndRadius.w;
        if (dist < radius) {
            float3 L = toL / max(dist, 0.001);
            float att = clamp(1.0 - (dist / radius), 0.0, 1.0);
            att = (att * att) / (1.0 + dist * dist * 0.045);
            lighting += evalPBRLight(N, V, L, albedo, roughness, metallic, clearcoat,
                                     pl.colorAndIntensity.rgb * pl.colorAndIntensity.w * att);
        }
    }

    // 3. Dynamic Spot Flashlights (Player Shadow-Casting Rifle Light + Enemy Sweeping Flashlights!)
    for (int i = 0; i < frame.spotLightCount; i++) {
        SpotLightGPU sl = frame.spotLights[i];
        float3 toL = sl.positionAndRange.xyz - in.worldPos;
        float dist = length(toL);
        float range = sl.positionAndRange.w;
        if (dist < range) {
            float3 L = toL / max(dist, 0.001);
            float theta = dot(-L, normalize(sl.directionAndCos.xyz));
            float outerCos = sl.directionAndCos.w;
            float innerCos = sl.extra.x;
            if (theta > outerCos) {
                float spotFade = smoothstep(outerCos, innerCos, theta);
                float distFade = clamp(1.0 - dist / range, 0.0, 1.0);
                float att = (distFade * distFade) / (1.0 + dist * dist * 0.025);
                float shadowVis = 1.0;
                if (sl.extra.y > 0.5) {
                    shadowVis = sampleShadowPCF(flashShadow, shadowSamp, in.flashShadowPos, 0.0015);
                }
                lighting += evalPBRLight(N, V, L, albedo, roughness, metallic, clearcoat,
                                         sl.colorAndIntensity.rgb * sl.colorAndIntensity.w * spotFade * att * shadowVis);
            }
        }
    }

    // Add HDR Emissive
    lighting += inst.emissive.rgb;

    // Exponential night rain-mist fog
    float camDist = length(frame.cameraPosAndTime.xyz - in.worldPos);
    float fogFactor = 1.0 - exp(-pow(camDist * frame.fogColorAndDensity.w, 2.0));
    lighting = mix(lighting, frame.fogColorAndDensity.rgb, clamp(fogFactor * 0.72, 0.0, 0.78));

    return float4(lighting, alpha);
}

// ============================================================
// GPU COMPUTE SHADERS — RAIN & CRAZY 88 GORE PARTICLES
// ============================================================

kernel void compute_rain(
    device RainStreak* streaks [[buffer(0)]],
    constant ParticleSimParams& p [[buffer(1)]],
    uint id [[thread_position_in_grid]]
) {
    if (id >= p.count) return;
    RainStreak r = streaks[id];
    r.posAndSpeed.y -= r.posAndSpeed.w * p.dt;
    r.posAndSpeed.x += 2.6 * p.dt;

    if (r.posAndSpeed.y < 0.05) {
        float h1 = fract(sin(float(id) * 12.9898 + p.time * 7.13) * 43758.5453);
        float h2 = fract(sin(float(id) * 78.233 + p.time * 3.71) * 24634.6345);
        r.posAndSpeed.x = p.playerX + (h1 - 0.5) * 56.0;
        r.posAndSpeed.y = 18.0 + h2 * 10.0;
        r.posAndSpeed.z = p.playerZ + (fract(h1 + h2) - 0.5) * 52.0;
    }
    streaks[id] = r;
}

kernel void compute_particles(
    device GPUParticle* parts [[buffer(0)]],
    constant ParticleSimParams& p [[buffer(1)]],
    uint id [[thread_position_in_grid]]
) {
    if (id >= p.count) return;
    GPUParticle pt = parts[id];
    if (pt.colorAndMaxLife.w <= 0.0) return;

    pt.velAndLife.w += p.dt;
    if (pt.velAndLife.w >= pt.colorAndMaxLife.w) {
        pt.colorAndMaxLife.w = 0.0;
        parts[id] = pt;
        return;
    }

    float pType = pt.meta.x;
    if (pType > 2.5 && pType < 3.5) {
        // Rising emerald extraction smoke
        pt.posAndSize.xyz += pt.velAndLife.xyz * p.dt;
        pt.posAndSize.w += p.dt * 0.45;
    } else {
        // Gravity-driven arterial blood droplets, gibs, brass casings, sparks
        float grav = (pType > 0.5 && pType < 1.5) ? 13.0 : 18.5;
        pt.velAndLife.y -= grav * p.dt;
        pt.posAndSize.xyz += pt.velAndLife.xyz * p.dt;
        float floorY = pt.meta.y;
        if (pt.posAndSize.y <= floorY) {
            pt.posAndSize.y = floorY;
            pt.velAndLife.x *= 0.42;
            pt.velAndLife.z *= 0.42;
            pt.velAndLife.y = -pt.velAndLife.y * pt.meta.z;
            if (abs(pt.velAndLife.y) < 0.35) pt.velAndLife.y = 0.0;
        }
    }
    parts[id] = pt;
}

struct ParticleVertOut {
    float4 clipPos [[position]];
    float4 color;
    float2 uv;
};

vertex ParticleVertOut particle_vertex(
    uint vid [[vertex_id]],
    uint iid [[instance_id]],
    constant FrameUniforms& frame [[buffer(0)]],
    device const GPUParticle* parts [[buffer(1)]]
) {
    ParticleVertOut out;
    GPUParticle pt = parts[iid];
    if (pt.colorAndMaxLife.w <= 0.0) {
        out.clipPos = float4(2.0, 2.0, 2.0, 1.0);
        out.color = float4(0.0);
        out.uv = float2(0.0);
        return out;
    }

    float2 quad[6] = {
        float2(-1, -1), float2(1, -1), float2(1, 1),
        float2(-1, -1), float2(1, 1),  float2(-1, 1)
    };
    float2 q = quad[vid];
    out.uv = q * 0.5 + 0.5;

    float3 camRight = float3(frame.viewProj[0][0], frame.viewProj[1][0], frame.viewProj[2][0]);
    float3 camUp = float3(frame.viewProj[0][1], frame.viewProj[1][1], frame.viewProj[2][1]);
    camRight = normalize(camRight);
    camUp = normalize(camUp);

    float size = pt.posAndSize.w;
    float3 wp = pt.posAndSize.xyz + (camRight * q.x + camUp * q.y) * size;
    out.clipPos = frame.viewProj * float4(wp, 1.0);

    float lifeT = clamp(pt.velAndLife.w / max(pt.colorAndMaxLife.w, 0.001), 0.0, 1.0);
    float fade = 1.0 - smoothstep(0.65, 1.0, lifeT);
    out.color = float4(pt.colorAndMaxLife.rgb, fade);
    return out;
}

fragment float4 particle_fragment(ParticleVertOut in [[stage_in]]) {
    float d = length(in.uv - 0.5) * 2.0;
    if (d > 1.0) discard_fragment();
    float soft = 1.0 - smoothstep(0.45, 1.0, d);
    return float4(in.color.rgb, in.color.a * soft);
}

vertex ParticleVertOut rain_vertex(
    uint vid [[vertex_id]],
    uint iid [[instance_id]],
    constant FrameUniforms& frame [[buffer(0)]],
    device const RainStreak* streaks [[buffer(1)]]
) {
    ParticleVertOut out;
    RainStreak r = streaks[iid];
    float2 quad[6] = {
        float2(-1, 0), float2(1, 0), float2(1, 1),
        float2(-1, 0), float2(1, 1), float2(-1, 1)
    };
    float2 q = quad[vid];
    out.uv = float2(q.x * 0.5 + 0.5, q.y);

    float3 base = r.posAndSpeed.xyz;
    float3 streakDir = float3(-0.09, 1.0, 0.0) * r.meta.x;
    float3 side = float3(0.018, 0.0, 0.018);
    float3 wp = base + streakDir * q.y + side * q.x;
    out.clipPos = frame.viewProj * float4(wp, 1.0);
    out.color = float4(0.68, 0.80, 0.96, r.meta.y);
    return out;
}

fragment float4 rain_fragment(ParticleVertOut in [[stage_in]]) {
    float fadeY = sin(in.uv.y * 3.14159265);
    return float4(in.color.rgb, in.color.a * fadeY);
}

// ============================================================
// POST-PROCESSING: HDR BLOOM + NOIR-CRIMSON OVERDRIVE + ACES
// ============================================================

struct PostVertOut {
    float4 pos [[position]];
    float2 uv;
};

vertex PostVertOut fullscreen_vertex(uint vid [[vertex_id]]) {
    float2 pts[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
    PostVertOut out;
    out.pos = float4(pts[vid], 0.0, 1.0);
    out.uv = pts[vid] * 0.5 + 0.5;
    out.uv.y = 1.0 - out.uv.y;
    return out;
}

fragment float4 bloom_extract_fragment(
    PostVertOut in [[stage_in]],
    texture2d<float> hdrTex [[texture(0)]],
    sampler s [[sampler(0)]]
) {
    float3 c = hdrTex.sample(s, in.uv).rgb;
    float lum = dot(c, float3(0.2126, 0.7152, 0.0722));
    float knee = smoothstep(0.75, 1.55, lum);
    return float4(c * knee, 1.0);
}

fragment float4 bloom_blur_fragment(
    PostVertOut in [[stage_in]],
    texture2d<float> srcTex [[texture(0)]],
    constant float2& dir [[buffer(0)]],
    sampler s [[sampler(0)]]
) {
    float2 texel = dir / float2(srcTex.get_width(), srcTex.get_height());
    float weights[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };
    float3 sum = srcTex.sample(s, in.uv).rgb * weights[0];
    for (int i = 1; i < 5; i++) {
        sum += srcTex.sample(s, in.uv + texel * float(i) * 1.6).rgb * weights[i];
        sum += srcTex.sample(s, in.uv - texel * float(i) * 1.6).rgb * weights[i];
    }
    return float4(sum, 1.0);
}

static float3 acesFilm(float3 x) {
    float a = 2.51;
    float b = 0.03;
    float c = 2.43;
    float d = 0.59;
    float e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

fragment float4 post_composite_fragment(
    PostVertOut in [[stage_in]],
    constant FrameUniforms& frame [[buffer(0)]],
    texture2d<float> hdrTex [[texture(0)]],
    texture2d<float> bloomTex [[texture(1)]],
    sampler s [[sampler(0)]]
) {
    float overdrive = frame.styleParams.x;
    float dmgFlash = frame.styleParams.y;
    float bleedPulse = frame.styleParams.z;
    float bloomAmt = frame.styleParams.w;

    float2 centered = in.uv - 0.5;
    float distEdge = length(centered);

    // Chromatic aberration on damage hits or Crazy 88 Overdrive!
    float chroma = (dmgFlash * 0.011 + overdrive * 0.0035) * distEdge;
    float3 hdr;
    hdr.r = hdrTex.sample(s, in.uv + centered * chroma).r;
    hdr.g = hdrTex.sample(s, in.uv).g;
    hdr.b = hdrTex.sample(s, in.uv - centered * chroma).b;

    float3 bloom = bloomTex.sample(s, in.uv).rgb;
    float3 color = hdr + bloom * bloomAmt;

    // ACES filmic tone mapping
    color = acesFilm(color * 1.15);

    // STYLISTIC INNOVATION: KILL BILL / SIN CITY "NOIR-CRIMSON OVERDRIVE" SHADER TRANSITION!
    if (overdrive > 0.005) {
        float lum = dot(color, float3(0.2126, 0.7152, 0.0722));
        // High-contrast graphic novel ink S-curve
        float inkLum = smoothstep(0.06, 0.88, lum);
        float3 noirBase = float3(inkLum * 0.96, inkLum * 0.98, inkLum * 1.04);

        // Selectively isolate & amplify blazing Crimson blood/neon, Emerald flares & Electric Cyan!
        // Keep warm amber streetlamps crisp silver-noir while pure reds blaze vivid Kill Bill crimson.
        float redDominance = clamp((color.r - color.g * 1.45 - color.b * 0.35) * 4.2, 0.0, 1.0);
        float greenDominance = clamp((color.g - max(color.r, color.b) * 1.15) * 2.8, 0.0, 1.0);
        float cyanDominance = clamp((min(color.g, color.b) - color.r * 1.25) * 2.8, 0.0, 1.0);

        float3 stylized = noirBase;
        stylized = mix(stylized, float3(1.12, 0.04, 0.09) * max(color.r * 1.9, 0.52), redDominance);
        stylized = mix(stylized, float3(0.06, 1.0, 0.52) * max(color.g * 1.45, 0.45), greenDominance * 0.85);
        stylized = mix(stylized, float3(0.14, 0.88, 1.0) * max(color.b * 1.35, 0.45), cyanDominance * 0.72);

        // Graphic-novel ink edge detection (Sobel luminance outline)
        float2 px = 1.0 / float2(hdrTex.get_width(), hdrTex.get_height());
        float lL = dot(acesFilm(hdrTex.sample(s, in.uv - float2(px.x, 0)).rgb), float3(0.3, 0.59, 0.11));
        float lR = dot(acesFilm(hdrTex.sample(s, in.uv + float2(px.x, 0)).rgb), float3(0.3, 0.59, 0.11));
        float lU = dot(acesFilm(hdrTex.sample(s, in.uv - float2(0, px.y)).rgb), float3(0.3, 0.59, 0.11));
        float lD = dot(acesFilm(hdrTex.sample(s, in.uv + float2(0, px.y)).rgb), float3(0.3, 0.59, 0.11));
        float edge = clamp((abs(lL - lR) + abs(lU - lD)) * 2.6, 0.0, 0.55);
        stylized *= (1.0 - edge * 0.65);

        color = mix(color, stylized, overdrive);
    }

    // Subtle cinematic vignette + damage/bleed crimson rim
    float vig = smoothstep(0.88, 0.34, distEdge);
    color *= mix(0.68, 1.0, vig);

    float hurtEdge = smoothstep(0.28, 0.78, distEdge) * max(dmgFlash * 0.85, bleedPulse * 0.42);
    color = mix(color, float3(0.78, 0.03, 0.08), clamp(hurtEdge, 0.0, 0.75));

    // Gamma encode for sRGB display
    color = pow(clamp(color, 0.0, 1.0), float3(1.0 / 2.2));
    return float4(color, 1.0);
}
"""#
}
