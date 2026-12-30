struct VSInput {
    float4 position : TEXCOORD0;
};

struct VSOutput {
    float4 position : SV_Position;
    float2 uv : TEXCOORD0;
};

typedef VSOutput FSInput;
