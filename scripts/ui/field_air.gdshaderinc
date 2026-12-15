vec3 flecks(vec2 point, float seconds, vec3 tint, vec2 wind, float spacing, float length_scale) {
	vec2 air = (point - wind * seconds) * spacing;
	vec2 patch = floor(air);
	float rand = hash_at(patch);
	vec2 center = vec2(0.28 + rand * 0.44, 0.28 + hash_at(patch + 23.7) * 0.44);
	vec2 streak = fract(air) - center;
	streak.x += streak.y * 0.43;
	float radius = (0.033 + rand * 0.043);
	float spot = 1.0 - smoothstep(radius * 0.36, radius, length(streak / vec2(1.0, length_scale)));
	return tint * spot * smoothstep(0.25, 0.86, rand);
}

vec3 air_at(vec3 ground, vec2 point, float seconds) {
	if (weather == 0) {
		return ground + flecks(point, seconds, vec3(0.44, 0.18, 0.03), vec2(0.42, 0.23), 0.89, 0.75);
	}
	if (weather == 1 || weather == 6) {
		float drift = noise_at(point * vec2(0.34, 0.66) - vec2(seconds * 0.27, 0.0));
		float ribbon = smoothstep(0.30, 0.92, drift) * (weather == 1 ? 0.34 : 0.16);
		vec3 dust = weather == 1 ? vec3(0.67, 0.45, 0.24) : vec3(0.43, 0.34, 0.30);
		vec3 ember = weather == 1 ? vec3(0.30, 0.20, 0.08) : vec3(0.84, 0.27, 0.05);
		return mix(ground, dust, ribbon) + flecks(point, seconds, ember, vec2(1.05, 0.15), weather == 1 ? 1.03 : 0.66, 0.62);
	}
	if (weather == 3) {
		return ground + flecks(point, seconds, vec3(0.18, 0.27, 0.29), vec2(0.48, 1.35), 0.62, 1.95);
	}
	if (weather == 4 || weather == 5) {
		vec3 tint = weather == 4 ? vec3(0.72, 0.43, 0.13) : vec3(0.23, 0.59, 0.74);
		return ground + flecks(point, seconds, tint, vec2(0.14, -0.29), weather == 4 ? 0.49 : 0.70, 1.04);
	}
	if (weather == 8 || weather == 2) {
		vec3 tint = weather == 2 ? vec3(0.63, 0.81, 0.79) : vec3(0.57, 0.47, 0.69);
		float vapor = noise_at(point * vec2(0.23, 0.55) - vec2(seconds * 0.16, seconds * 0.033));
		return mix(ground, tint, smoothstep(0.40, 0.94, vapor) * 0.28);
	}
	vec3 snow = flecks(point, seconds, vec3(0.68, 0.84, 0.98), vec2(0.99, 0.37), weather == 7 ? 0.87 : 0.64, 0.72);
	snow += flecks(point, seconds, vec3(0.31, 0.47, 0.63), vec2(0.44, 0.22), weather == 7 ? 1.03 : 0.96, 0.78);
	if (weather == 9) {
		float curtain = point.y * 0.96 + sin(point.x * 0.43 - seconds * 0.39) * 1.18;
		float beams = smoothstep(0.39, 0.98, sin(curtain + seconds * 0.24));
		ground += vec3(0.06, 0.17, 0.15) * beams * noise_at(point * 0.51);
	}
	return ground + snow;
}
