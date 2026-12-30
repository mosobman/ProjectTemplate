[[vk::binding(0,2)]] Sampler2D<float4> InputColor : register(t0, space2);

import "../../vfx/io";
import "../../vfx/aces";
import "../../vfx/linear";

[shader("fragment")]
float4 main(FSInput input) : SV_Target0 {
	float4 color = InputColor.Sample(input.uv).rgba;
	color.rgb = tonemapACESFitted(color.rgb);
	color.rgb = linear_to_srgb(color.rgb);
	return color;
}
