shader_type canvas_item;

uniform float scanline_strength : hint_range(0.0, 0.2) = 0.04;
uniform float grain_strength : hint_range(0.0, 0.1) = 0.022;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.36;
uniform float interference : hint_range(0.0, 1.0) = 0.0;

float rand2(vec2 co) {
	return fract(sin(dot(co.xy, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float tear = 0.0;
	if (interference > 0.001) {
		float band = sin(uv.y * 90.0 + TIME * 34.0);
		float mask = smoothstep(0.75, 1.0, abs(band));
		tear = mask * interference * (rand2(vec2(floor(TIME * 18.0), floor(uv.y * 40.0))) - 0.5) * 0.09;
	}
	float scan = sin((uv.y + tear * 0.2) * 540.0) * scanline_strength;
	float grain = (rand2(uv + fract(TIME * 0.37)) - 0.5) * (grain_strength + interference * 0.045);
	float dist = distance(uv, vec2(0.5));
	float vig = smoothstep(0.34, 0.88, dist) * vignette_strength;
	float alpha = clamp(vig + abs(grain) * 0.55 + abs(tear) * 1.1, 0.0, 0.92);
	COLOR = vec4(vec3(0.015, 0.018, 0.022) + grain - scan + vec3(abs(tear) * 0.5, 0.0, 0.0), alpha);
}
