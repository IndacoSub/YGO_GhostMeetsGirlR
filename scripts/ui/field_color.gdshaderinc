uniform float field_saturation : hint_range(0.0, 1.5) = 1.0;

vec3 field_color(vec3 rgb) {
	float gray = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
	return mix(vec3(gray), rgb, field_saturation);
}
