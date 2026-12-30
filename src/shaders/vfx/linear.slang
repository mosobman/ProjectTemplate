float3 srgb_to_linear(float3 srgbColour) {
    srgbColour = max(srgbColour, 0.0);
    float3 linearPart = srgbColour / 12.92;
    float3 srgbPart = pow((srgbColour + 0.055) / 1.055, float3(2.4));
    return lerp(linearPart, srgbPart, step(0.04045, srgbColour));
}

float3 linear_to_srgb(float3 linearColour) {
    linearColour = max(linearColour, 0.0);
    float3 linearPart = 12.92 * linearColour;
    float3 srgbPart = 1.055 * pow(linearColour, float3(1.0 / 2.4)) - 0.055;
    return lerp(linearPart, srgbPart, step(0.0031308, linearColour));
}
