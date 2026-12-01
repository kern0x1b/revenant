#include <metal_stdlib>
using namespace metal;

// A mirrored repeat address, which OpenGL ES 2 does not have.
fragment float4 mirroredFragment(float4 position [[position]], texture2d<float> image [[texture(0)]]) {
    constexpr sampler mirrored(address::mirrored_repeat, filter::linear);
    return image.sample(mirrored, position.xy / 64.0);
}
