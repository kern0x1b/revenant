#include "Shaders.h"
using namespace metal;

constant float2 corners[6] = {float2(-1, -1), float2(1, -1), float2(-1, 1), float2(1, -1), float2(1, 1), float2(-1, 1)};

vertex QuadOut quadVertex(uint vid [[vertex_id]]) {
    QuadOut out;
    out.position = float4(corners[vid % 6], 0.0, 1.0);
    out.uv = corners[vid % 6] * 0.5 + 0.5;
    return out;
}

fragment float4 quadFragment(QuadOut in [[stage_in]]) {
    return float4(in.uv.x, in.uv.y, 0.5, 1.0);
}
