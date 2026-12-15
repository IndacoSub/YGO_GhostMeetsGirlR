shader_type canvas_item;
render_mode unshaded;

uniform vec4 aura : source_color = vec4(1.0);
uniform float energy = 0.0;
uniform float visibility = 1.0;
uniform float progress = 0.0;
varying vec2 position_in_portrait;

void vertex() {
	position_in_portrait = VERTEX;
}

void fragment() {
	vec2 pixel = floor(position_in_portrait / 3.0);
	float grains = fract(sin(dot(pixel, vec2(11.13, 61.7))) * 5783.19);
	float contour = sin(position_in_portrait.y * 0.091 + position_in_portrait.x * 0.021 - progress * 21.3);
	float rim = energy * (0.82 + 0.11 * contour + grains * 0.07);
	float silhouette = smoothstep(0.66, 0.98, energy);
	COLOR.rgb = mix(COLOR.rgb, mix(aura.rgb, vec3(1.0, 0.973, 0.92), energy), max(rim, silhouette));
	COLOR.rgb += aura.rgb * pow(max(0.0, contour), 11.0) * energy * 0.18;
	COLOR.a *= visibility;
}
