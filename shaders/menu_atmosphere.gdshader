shader_type canvas_item;
// Lightweight procedural survival-horror backdrop for BLEEDOUT main menu.
// Pure math (zero texture reads, 3-octave FBM) so GL Compatibility stays 60+ FPS.

uniform vec2 mouse_uv = vec2(0.5, 0.5);
uniform float heartbeat : hint_range(0.0, 1.0) = 0.0;
uniform float glitch : hint_range(0.0, 1.0) = 0.0;
uniform float enable_fx : hint_range(0.0, 1.0) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	v += a * noise(p); p *= 2.03; a *= 0.5;
	v += a * noise(p); p *= 2.01; a *= 0.5;
	v += a * noise(p);
	return v;
}

void fragment() {
	vec2 uv = UV;
	float t = TIME;

	// Subtle horizontal glitch slice triggered rarely by main_menu.gd
	float slice_y = floor(uv.y * 36.0);
	float slice_rand = hash21(vec2(slice_y, floor(t * 18.0)));
	float tear = (slice_rand - 0.5) * 0.025 * glitch * step(0.76, slice_rand);
	vec2 guv = vec2(uv.x + tear, uv.y);

	// Very subtle parallax offset from cursor position
	vec2 par = (mouse_uv - 0.5) * 0.045;

	// Base obsidian gradient (darker on left rail, deep blood glow right-of-center)
	vec3 base = vec3(0.018, 0.012, 0.014);
	vec2 focal = vec2(0.68, 0.44) - par * 0.8;
	float fdist = length((guv - focal) * vec2(1.0, 1.15));
	float ember = exp(-fdist * fdist * 3.1) * (0.14 + 0.08 * heartbeat);

	// Slow drifting crimson smoke / fog veil
	vec2 fuv1 = guv * vec2(2.6, 1.9) + vec2(t * 0.024, -t * 0.014) + par;
	vec2 fuv2 = guv * vec2(4.2, 3.0) + vec2(-t * 0.018, t * 0.021) - par * 0.5;
	float fog = fbm(fuv1) * 0.65 + fbm(fuv2) * 0.35;
	fog = smoothstep(0.28, 0.86, fog);

	// Bottom-rising dark crimson mist
	float rise = smoothstep(1.05, 0.38, guv.y) * 0.32;
	float bottom_mist = smoothstep(0.15, 1.0, guv.y) * fog * 0.36;

	// Faint vertical bleed streaks along the far right & top edges
	float streak_x = floor(guv.x * 92.0);
	float s_seed = hash21(vec2(streak_x, 7.3));
	float streak_mask = step(0.91, s_seed);
	float s_len = 0.10 + s_seed * 0.28;
	float s_fall = fract(t * (0.04 + s_seed * 0.04) + s_seed * 9.0);
	float bleed = streak_mask * smoothstep(s_len, 0.0, abs(guv.y - s_fall)) * smoothstep(0.42, 0.96, guv.x) * 0.065;

	vec3 col = base;
	col += vec3(0.44, 0.042, 0.052) * ember;
	col += vec3(0.24, 0.028, 0.036) * fog * (0.42 + rise * 0.45 + 0.16 * heartbeat);
	col += vec3(0.36, 0.035, 0.042) * bottom_mist * (0.85 + 0.25 * heartbeat);
	col += vec3(0.68, 0.07, 0.08) * bleed;

	// Deep radial horror vignette
	float vdist = distance(uv, vec2(0.52, 0.48));
	float vig = smoothstep(0.32, 0.96, vdist);
	col *= (1.0 - vig * 0.72);

	// Subtle scanline + animated film grain (toggled by enable_fx)
	if (enable_fx > 0.5) {
		float grain = (hash21(uv * 640.0 + fract(t * 2.13)) - 0.5) * 0.026;
		float scan = sin(uv.y * 540.0) * 0.008;
		float gband = step(0.90, slice_rand) * glitch * 0.12;
		col += vec3(grain + scan);
		col += vec3(0.85, 0.09, 0.11) * gband;
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
