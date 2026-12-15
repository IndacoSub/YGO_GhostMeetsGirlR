shader_type canvas_item;

uniform vec2 frame_size = vec2(108.0, 132.0);
varying vec2 frame_pixel;

void vertex() {
	frame_pixel = VERTEX;
}

void fragment() {
	vec2 point = floor(frame_pixel) / frame_size;
	float light = clamp(1.0 - dot(point, vec2(0.35, 0.65)), 0.0, 1.0);
	vec3 shade = mix(vec3(0.80, 0.84, 0.98), vec3(1.13, 1.09, 1.01), light);
	COLOR.rgb *= shade;
}
