shader_type canvas_item;
render_mode unshaded;

uniform sampler2D materials : source_color, filter_nearest, repeat_disable;
uniform sampler2D layout_map : filter_nearest, repeat_disable;
uniform sampler2D tactical_map : filter_nearest, repeat_disable;
uniform sampler2D warm_lights : filter_linear, repeat_disable;
uniform vec2 map_size = vec2(1.0);
uniform vec2 origin;
uniform float tile_size = 1.0;
uniform float outskirts_material = 0.0;
uniform vec2 flow = vec2(1.0, 0.0);
uniform vec4 palette : source_color = vec4(1.0);
uniform vec2 guide_cell = vec2(-1.0);
uniform vec2 guide_support = vec2(-1.0);
uniform int weather = 0;
uniform bool night = false;
uniform bool motion = true;
uniform bool ultra = true;
uniform bool aiming_attack = false;
uniform bool show_impassable = false;
varying vec2 world;

#include "res://scripts/ui/field_color.gdshaderinc"

float hash_at(vec2 point) {
	vec3 scramble = fract(vec3(point.xyx) * 0.1031);
	scramble += dot(scramble, scramble.yzx + 33.33);
	return fract((scramble.x + scramble.y) * scramble.z);
}

float noise_at(vec2 point) {
	vec2 cell = floor(point);
	vec2 blend = fract(point);
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(mix(hash_at(cell), hash_at(cell + vec2(1, 0)), blend.x),
		mix(hash_at(cell + vec2(0, 1)), hash_at(cell + 1.0), blend.x), blend.y);
}

vec4 surfaces_at(vec2 cell) {
	return floor(texture(layout_map, (cell + 0.5) / map_size) * 255.0 + 0.5);
}

vec3 material_at(float index, vec2 point) {
	vec2 grid = vec2(mod(index, 6.0), floor(index / 6.0));
	vec2 samples = vec2(textureSize(materials, 0)) / vec2(6.0, 3.0);
	vec2 texel = (floor(fract(point) * samples) + 0.5) / samples;
	return texture(materials, (grid + texel) / vec2(6.0, 3.0)).rgb;
}

#include "res://scripts/ui/field_water.gdshaderinc"
#include "res://scripts/ui/field_air.gdshaderinc"

vec3 land_at(vec2 point, vec2 cell, vec4 data, float salt) {
	vec2 drift = vec2(salt, noise_at(point * 0.62 + 63.0)) * 0.21;
	vec2 local = fract(point);
	vec2 coordinates = point * 0.78 + drift;
	if (data.r == 6.0) {
		coordinates = point * 0.78;
	}
	if (data.g > 1.5) {
		coordinates = vec2(dot(point, vec2(flow.y, -flow.x)), dot(point, flow));
	}
	vec3 floor_color = material_at(data.r, coordinates);
	if (data.g > 1.5) {
		// A timber edge stays aligned along a whole span.
		float lateral = abs(dot(local - 0.5, flow));
		float bracing = smoothstep(0.42, 0.45, lateral) - smoothstep(0.47, 0.49, lateral);
		floor_color = floor_color * (1.0 - bracing * 0.34) + vec3(0.09, 0.056, 0.030) * bracing;
	} else if (ultra) {
		vec2 side = sign(local - 0.5);
		vec2 edge = 0.5 - abs(local - 0.5);
		float ragged = 0.12 + salt * 0.14;
		if (edge.x < ragged) {
			vec4 neighbor = surfaces_at(cell + vec2(side.x, 0));
			if (neighbor.g < 0.5 && neighbor.r != data.r) {
				floor_color = mix(floor_color, material_at(neighbor.r, coordinates), 0.5 - 0.5 * smoothstep(0.0, ragged, edge.x));
			}
		}
		if (edge.y < ragged) {
			vec4 neighbor = surfaces_at(cell + vec2(0, side.y));
			if (neighbor.g < 0.5 && neighbor.r != data.r) {
				floor_color = mix(floor_color, material_at(neighbor.r, coordinates), 0.5 - 0.5 * smoothstep(0.0, ragged, edge.y));
			}
		}
	}
	return floor_color;
}

vec3 mark_range(vec3 floor_color, vec2 point, float mark, float seconds) {
	vec2 local = fract(point);
	float rim_distance = min(min(local.x, local.y), min(1.0 - local.x, 1.0 - local.y));
	float rim = 1.0 - smoothstep(0.018, 0.066, rim_distance);
	bool movement = mark < 1.5;
	vec3 fill = movement ? vec3(0.115, 0.47, 0.92) : vec3(0.91, 0.21, 0.13);
	vec3 stroke = movement ? vec3(0.48, 0.82, 1.0) : vec3(1.0, 0.55, 0.38);
	float spacing = movement ? 3.0 : 6.0;
	float direction = movement ? 1.0 : -1.0;
	float bands = sin((point.x + point.y * direction) * (6.28318 * spacing) - seconds * 1.9);
	float pattern = smoothstep(0.68, 0.98, bands);
	float intensity = aiming_attack && !movement ? 0.52 : 1.0;
	vec3 fill_color = mix(floor_color, fill, (0.47 + pattern * 0.12) * intensity);
	return mix(fill_color, stroke, rim * (0.43 + 0.14 * pattern) * intensity);
}

vec3 mark_impassable(vec3 floor_color, vec2 point) {
	vec2 local = fract(point);
	float hatch = 1.0 - smoothstep(0.07, 0.15, abs(fract((local.x + local.y) * 5.0) - 0.5));
	vec3 graphite = mix(vec3(0.12, 0.13, 0.14), vec3(0.53, 0.53, 0.51), hatch * 0.49);
	return mix(floor_color, graphite, 0.57);
}

void vertex() {
	world = (VERTEX - origin) / tile_size;
}

void fragment() {
	vec2 cell = floor(world);
	bool outside_map = any(lessThan(cell, vec2(0.0))) || any(greaterThanEqual(cell, map_size));
	vec4 data = surfaces_at(cell);
	float seconds = motion ? TIME : 0.0;
	float salt = noise_at(world * 1.88);
	bool water = data.g > 0.5 && data.g < 1.5;
	vec3 floor_color = water ? river(world, cell, data.r, seconds) : land_at(world, cell, data, salt);
	float valley = 0.80 + 0.29 * noise_at(world * 0.22);
	vec3 daylight = palette.rgb * vec3(1.01, 1.02, 0.96);
	vec3 midnight = palette.rgb * vec3(0.82, 0.90, 1.02);
	float glow = texture(warm_lights, world / map_size).r;
	floor_color *= mix(daylight, midnight, float(night)) * valley;
	if (!water) {
		floor_color = floor_color * (1.0 + glow * 0.39) + vec3(0.24, 0.11, 0.027) * glow;
	}
	if (ultra) {
		floor_color = air_at(floor_color, world, seconds);
	}
	if (outside_map) {
		vec2 from_edge = max(-world, world - map_size);
		float distance = length(max(from_edge, vec2(0.0)));
		if (!water) {
			vec3 verge = material_at(outskirts_material, world * 0.73) * (night ? 0.69 : 0.85);
			floor_color = mix(floor_color, verge, smoothstep(0.0, 1.1, distance));
		}
		floor_color = mix(floor_color * 0.56, vec3(0.026, 0.045, 0.070), clamp(distance * 0.18, 0.0, 0.85));
	}
	floor_color = field_color(floor_color);
	if (!outside_map) {
		if (guide_cell.x >= 0.0 && distance(cell, guide_cell) > 0.5 && distance(cell, guide_support) > 0.5) {
			floor_color *= 0.83;
		}
		vec2 state = texture(tactical_map, (cell + 0.5) / map_size).rg * 255.0;
		if (state.g > 0.5) {
			// Danger frost reads as a distinct layer even on permanent snow.
			vec3 cracks = material_at(11.0, world * 1.43);
			float shimmer = 0.86 + 0.14 * sin(world.x * 4.3 + world.y * 2.6 - seconds * 1.85);
			floor_color = mix(floor_color, cracks + vec3(0.014, 0.07, 0.105), 0.60);
			vec2 edge = 0.5 - abs(fract(world) - 0.5);
			float frost_edge = 1.0 - smoothstep(0.017, 0.10, min(edge.x, edge.y));
			floor_color += vec3(0.17, 0.40, 0.51) * frost_edge * shimmer * 0.43;
		}
		if (data.b > 0.5) {
			if (show_impassable) {
				floor_color = mark_impassable(floor_color, world);
			}
		} else if (state.r > 0.5) {
			floor_color = mark_range(floor_color, world, state.r, seconds);
		}
	}
	COLOR = vec4(floor_color, 1.0);
}
