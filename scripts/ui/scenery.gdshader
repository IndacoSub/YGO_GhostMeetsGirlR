shader_type canvas_item;
render_mode unshaded;

#include "res://scripts/ui/field_color.gdshaderinc"

void fragment() {
	COLOR.rgb = field_color(COLOR.rgb);
}
