#include <metal_stdlib>
using namespace metal;

struct VertexIn {
    float3 position [[attribute(0)]];
    float3 normal   [[attribute(1)]];
    float3 color    [[attribute(2)]];
};

struct Uniforms {
    float4x4 mvp;
    float4x4 model;
    float4   cameraPos;   // xyz: eye, w: fog density
    float4   sunDir;      // xyz: direction to sun, w: intensity
    float4   sunColor;    // rgb: sun tint, w: ambient level
    float4   skyZenith;   // rgb
    float4   skyHorizon;  // rgb, w: time (seconds, water sparkle)
    float4   flashPos;    // xyz: flashlight origin, w: intensity
    float4   flashDir;    // xyz: direction, w: inner cosine
};

struct VertexOut {
    float4 position [[position]];
    float3 normal;
    float3 color;
    float3 worldPos;
};

vertex VertexOut vertex_main(VertexIn in [[stage_in]],
                             constant Uniforms &uniforms [[buffer(1)]]) {
    VertexOut out;
    float4 worldPos = uniforms.model * float4(in.position, 1.0);
    out.position = uniforms.mvp * float4(in.position, 1.0);
    out.normal = normalize((uniforms.model * float4(in.normal, 0.0)).xyz);
    out.color = in.color;
    out.worldPos = worldPos.xyz;
    return out;
}

fragment float4 fragment_main(VertexOut in [[stage_in]],
                              constant Uniforms &uniforms [[buffer(1)]]) {
    float3 n = normalize(in.normal);
    float3 sunDir = normalize(uniforms.sunDir.xyz);
    float diffuse = max(dot(n, sunDir), 0.0);
    float3 ambient = mix(uniforms.skyHorizon.rgb * 0.55,
                         uniforms.skyZenith.rgb * 0.75 + float3(0.12),
                         n.y * 0.5 + 0.5) * uniforms.sunColor.w;
    float3 color = in.color * (ambient + uniforms.sunColor.rgb * diffuse * uniforms.sunDir.w);

    // Flashlight cone (horror mode / survival nights)
    float flashI = uniforms.flashPos.w;
    if (flashI > 0.001) {
        float3 toFrag = in.worldPos - uniforms.flashPos.xyz;
        float fd = length(toFrag);
        float cone = dot(toFrag / max(fd, 0.001), normalize(uniforms.flashDir.xyz));
        float spot = smoothstep(uniforms.flashDir.w - 0.28, uniforms.flashDir.w, cone);
        float atten = exp(-fd * 0.055);
        color += in.color * float3(1.0, 0.92, 0.75) * (spot * atten * flashI * 1.6);
    }

    // Water sparkle near sea level
    float time = uniforms.skyHorizon.w;
    if (in.worldPos.y < 0.15) {
        float sparkle = sin(in.worldPos.x * 2.6 + time * 2.0) * sin(in.worldPos.z * 3.1 - time * 1.6);
        color += float3(0.10, 0.12, 0.13) * max(sparkle, 0.0);
    }

    float fogDensity = uniforms.cameraPos.w > 0.0001 ? uniforms.cameraPos.w : 0.006;
    float dist = length(uniforms.cameraPos.xyz - in.worldPos);
    float fogFactor = 1.0 - exp(-dist * fogDensity);
    float3 viewDir = (in.worldPos - uniforms.cameraPos.xyz) / max(dist, 0.001);
    float h = clamp(viewDir.y * 0.5 + 0.5, 0.0, 1.0);
    float3 skyColor = mix(uniforms.skyHorizon.rgb, uniforms.skyZenith.rgb, pow(h, 1.4));
    color = mix(color, skyColor, clamp(fogFactor, 0.0, 1.0));

    return float4(color, 1.0);
}
