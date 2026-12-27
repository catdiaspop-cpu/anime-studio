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
    float4   cameraPos;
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
    float3 lightDir = normalize(float3(0.5, 0.8, 0.35));
    float diffuse = max(dot(normalize(in.normal), lightDir), 0.0);
    float3 color = in.color * (0.35 + 0.65 * diffuse);
    float fogDensity = uniforms.cameraPos.w > 0.0001 ? uniforms.cameraPos.w : 0.006;
    if (uniforms.cameraPos.w > 0.02) { color *= 0.45; }

    float dist = length(uniforms.cameraPos.xyz - in.worldPos);
    float fogFactor = 1.0 - exp(-dist * fogDensity);
    float3 skyColor = uniforms.cameraPos.w > 0.02 ? float3(0.02, 0.03, 0.06) : float3(0.55, 0.75, 0.95);
    color = mix(color, skyColor, clamp(fogFactor, 0.0, 1.0));

    return float4(color, 1.0);
}
