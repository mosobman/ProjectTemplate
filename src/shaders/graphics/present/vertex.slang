#include "../../vfx/vs.slang"

[shader("vertex")]
VSOutput main(VSInput input) : SV_Position {
    VSOutput output;
    output.position = input.position;
    output.uv = input.position.xy * 0.5 + 0.5;
    return output;
}
