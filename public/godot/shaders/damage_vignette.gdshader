shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float interference : hint_range(0.0, 1.0) = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	float dist = distance(SCREEN_UV, vec2(0.5));
	float ring = smoothstep(0.28, 0.82, dist) * intensity;
	float jitter = 0.0;
	if (interference > 0.001) {
		float row = floor(SCREEN_UV.y * 140.0 + floor(TIME * 22.0));
		float band = step(0.94, hash12(vec2(row, floor(TIME * 14.0))));
		jitter = band * interference * 0.18;
	}
	vec3 col = mix(vec3(0.56, 0.05, 0.05), vec3(0.42, 0.08, 0.08), interference);
	COLOR = vec4(col, clamp(ring * 0.68 + jitter, 0.0, 0.85));
}
