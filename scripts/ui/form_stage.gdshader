shader_type canvas_item;
render_mode unshaded;

uniform vec4 aura : source_color = vec4(0.59, 0.79, 1.0, 1.0);
uniform vec4 accent : source_color = vec4(0.69, 0.63, 1.0, 1.0);
uniform float aspect = 1.7778;
uniform float charge = 0.0;
uniform float release = 0.0;
uniform float progress = 0.0;
uniform bool reduced = false;

void fragment() {
	vec2 point = (UV - vec2(0.5, 0.52)) * vec2(aspect, 1.0);
	float radius = length(point);
	float haze = exp(-radius * radius * 9.2);
	vec3 backdrop = vec3(0.030, 0.042, 0.072) + aura.rgb * haze * (0.10 + charge * 0.25);
	if (!reduced) {
		float angle = atan(point.y, point.x + 0.00001);
		float folds = 0.55 + 0.45 * sin(angle * 10.0 + 2.0 * sin(angle * 3.0 - progress * 5.2) + radius * 13.0);
		float veil = pow(folds, 4.0) * haze * (0.19 * charge + 0.33 * release);
		float rim = 1.0 - smoothstep(0.008, 0.046, abs(radius - (0.38 + progress * 0.09)));
		float funnel = pow(max(0.0, sin(angle * 7.0 + radius * (19.0 + charge * 6.0) - 11.0 * progress)), 6.0);
		float corona = exp(-pow((radius - (0.30 - charge * 0.10)) * 6.0, 2.0));
		backdrop += accent.rgb * (veil + rim * charge * 0.08 + funnel * corona * charge * 0.18);
		float wavefront = 0.08 + 0.67 * smoothstep(0.54, 0.93, progress);
		float shock = 1.0 - smoothstep(0.012, 0.092, abs(radius - wavefront));
		backdrop += aura.rgb * shock * release * 0.15;
		backdrop += vec3(1.0, 0.95, 0.87) * exp(-radius * radius * 48.0) * release * 0.45;
	}
	COLOR = vec4(backdrop, mix(0.91, 0.98, smoothstep(0.2, 0.89, radius)));
}
