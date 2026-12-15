// Stream space is continuous through the map. All distances are in grid cells.
vec3 river(vec2 point, vec2 cell, float material_id, float seconds) {
	vec2 across = vec2(flow.y, -flow.x);
	vec2 stream = vec2(dot(point, flow), dot(point, across));
	vec2 bank_offset = abs(across);
	float cross_section = dot(fract(point), bank_offset);
	float bank = 0.6;
	if (surfaces_at(cell - bank_offset).g < 0.5) {
		bank = min(bank, cross_section);
	}
	if (surfaces_at(cell + bank_offset).g < 0.5) {
		bank = min(bank, 1.0 - cross_section);
	}
	float shallow = 1.0 - smoothstep(0.01, 0.46, bank);
	vec2 current = stream - vec2(seconds * 0.46, 0.0);
	float surge = sin(current.x * 5.2 + sin(current.y * 3.8) * 0.72);
	float chop = sin(current.x * 13.3 - current.y * 7.6 + seconds * 0.56);
	vec2 distortion = vec2(chop * 0.075, surge * 0.093);
	vec3 natural = material_at(material_id, (current + distortion) * vec2(0.65, 0.84));
	vec3 deep = night ? vec3(0.024, 0.100, 0.195) : vec3(0.036, 0.274, 0.321);
	vec3 shoal = night ? vec3(0.118, 0.297, 0.379) : vec3(0.126, 0.448, 0.377);
	vec3 water = mix(deep, shoal, shallow * 0.87) * (0.90 + surge * 0.14);
	water = mix(water, natural * (0.86 + shallow * 0.34), 0.53);

	float wave_front = sin(current.x * 9.0 + 1.62 * sin(current.y * 4.7 - 0.63 * seconds));
	float crest = smoothstep(0.86, 0.997, wave_front);
	float crest_break = smoothstep(0.08, 0.68, noise_at(current * vec2(3.1, 7.8)));
	vec3 foam = night ? vec3(0.62, 0.83, 0.96) : vec3(0.77, 0.97, 0.89);
	water = mix(water, foam, crest * crest_break * (0.13 + shallow * 0.18));
	float scallop = 0.028 * sin(stream.x * 13.4 - seconds * 3.9) + 0.014 * chop;
	float swash = 1.0 - smoothstep(0.011, 0.028, abs(bank - 0.042 + scallop));
	water = mix(water, foam, swash * (0.44 + 0.26 * crest_break));
	if (ultra) {
		float glint = pow(max(0.0, surge * 0.73 + chop * 0.27), 9.0);
		water += foam * glint * (night ? 0.16 : 0.26);
		vec2 light_uv = (point + flow * chop * 0.10 + across * surge * 0.09) / map_size;
		float lantern = texture(warm_lights, light_uv).r;
		float reflection = lantern * (0.19 + crest * 0.48 + glint * 0.31);
		water += vec3(1.0, 0.65, 0.23) * reflection;
		if (weather == 3) {
			vec2 drop_grid = point * 2.45;
			vec2 drop_cell = floor(drop_grid);
			float offset = hash_at(drop_cell);
			float age = fract(seconds * (0.63 + offset * 0.25) + offset * 6.7);
			vec2 drop = fract(drop_grid) - vec2(0.31 + offset * 0.30, 0.47);
			float ripple = 1.0 - smoothstep(0.016, 0.038, abs(length(drop) - age * 0.37));
			water += foam * ripple * (1.0 - age) * 0.19;
		}
	}
	return water;
}
