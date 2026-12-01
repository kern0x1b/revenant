#include <metal_stdlib>
using namespace metal;

struct NamedOut {
    float4 position [[position]];
};

vertex NamedOut namedVertex(uint vid [[vertex_id]]) {
    NamedOut out;
    out.position = float4(vid == 1 ? 3.0 : -1.0, vid == 2 ? 3.0 : -1.0, 0.0, 1.0);
    return out;
}
