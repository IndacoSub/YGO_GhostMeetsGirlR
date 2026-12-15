extends SceneTree
# godot --headless --path remake --script tools/pack_sprites.gd -- input.png output.png [last-two-rows.png | --scenery]

const FRAME := Vector2i(108, 132)
const SCENERY_FRAME := Vector2i(96, 96)
const SPRITE_MARGIN := Vector2i(6, 6)
const SOLID_ALPHA := 0.50


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args.size() > 3:
		printerr("Specificare il foglio sorgente, il PNG di uscita e, se necessario, le ultime due righe o --scenery.")
		quit(1)
		return
	var scenery := args.size() == 3 and args[2] == "--scenery"
	var atlas := _pack(args[0], 2 if scenery else 3, 2 if scenery else 4, SCENERY_FRAME if scenery else FRAME)
	if atlas == null:
		quit(1)
		return
	if args.size() == 3 and not scenery:
		var replacement := _pack(args[2], 3, 2, FRAME)
		if replacement == null:
			quit(1)
			return
		atlas.blit_rect(replacement, Rect2i(Vector2i.ZERO, replacement.get_size()), Vector2i(0, FRAME.y * 2))
	quit(0 if atlas.save_png(args[1]) == OK else 1)


func _pack(path: String, columns: int, rows: int, frame: Vector2i) -> Image:
	var source := Image.load_from_file(path)
	if source == null:
		return null
	source.convert(Image.FORMAT_RGBA8)
	var atlas := Image.create_empty(frame.x * columns, frame.y * rows, false, Image.FORMAT_RGBA8)
	var scenery := frame == SCENERY_FRAME
	var margin := Vector2i(2, 2) if scenery else SPRITE_MARGIN
	var limit := Vector2(frame - margin * 2)
	var full := Rect2i(Vector2i.ZERO, source.get_size())
	var row_edges := _separators(source, full, rows, true)
	if row_edges.is_empty():
		printerr("Manca una separazione trasparente fra le righe: ", path)
		return null
	for row in range(rows):
		var band := Rect2i(0, row_edges[row], full.size.x, row_edges[row + 1] - row_edges[row])
		var column_edges := _separators(source, band, columns, false)
		if column_edges.is_empty():
			printerr("Manca una separazione trasparente nella riga ", row + 1, ": ", path)
			return null
		var bounds: Array[Rect2i] = []
		var extent := Vector2i.ZERO
		for col in range(columns):
			var region := Rect2i(column_edges[col], band.position.y, column_edges[col + 1] - column_edges[col], band.size.y)
			var solid := _opaque_bounds(source, region)
			if not solid.has_area() or not region.grow(-1).encloses(solid):
				printerr("Sagoma vuota o sul bordo in ", col + 1, ", ", row + 1, ": ", path)
				return null
			bounds.append(solid)
			extent = extent.max(solid.size)
		for col in range(columns):
			var reference := bounds[col].size if scenery else extent
			var factor := minf(limit.x / reference.x, limit.y / reference.y)
			var sprite := source.get_region(bounds[col])
			var dimensions := Vector2i((Vector2(sprite.get_size()) * factor).round()).max(Vector2i.ONE)
			sprite.resize(dimensions.x, dimensions.y, Image.INTERPOLATE_LANCZOS)
			_apply_palette(sprite)
			var offset := Vector2i((frame.x - dimensions.x) >> 1, frame.y - dimensions.y - margin.y)
			atlas.blit_rect(sprite, Rect2i(Vector2i.ZERO, dimensions), Vector2i(col, row) * frame + offset)
	return atlas


func _separators(image: Image, region: Rect2i, count: int, by_row: bool) -> PackedInt32Array:
	var length := region.size.y if by_row else region.size.x
	var span := region.size.x if by_row else region.size.y
	var profile := PackedInt32Array()
	profile.resize(length)
	for index in range(length):
		for cross in range(span):
			var point := region.position + (Vector2i(cross, index) if by_row else Vector2i(index, cross))
			if image.get_pixelv(point).a >= SOLID_ALPHA:
				profile[index] += 1
	var cuts := PackedInt32Array([0])
	var reach := roundi(float(length) * 0.32 / count)
	for divider in range(1, count):
		var nominal := roundi(float(length * divider) / count)
		var best := -1
		for index in range(nominal - reach, nominal + reach + 1):
			if profile[index - 1] == 0 and profile[index] == 0:
				if best < 0 or absi(index - nominal) < absi(best - nominal):
					best = index
		if best < 0:
			return PackedInt32Array()
		cuts.append(best)
	cuts.append(length)
	return cuts


func _opaque_bounds(image: Image, region: Rect2i) -> Rect2i:
	var low := region.end
	var high := region.position - Vector2i.ONE
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var point := Vector2i(x, y)
			if image.get_pixelv(point).a >= SOLID_ALPHA:
				low = low.min(point)
				high = high.max(point)
	return Rect2i(low, (high - low + Vector2i.ONE).max(Vector2i.ZERO))


func _apply_palette(sprite: Image) -> void:
	for y in range(sprite.get_height()):
		for x in range(sprite.get_width()):
			var pixel := sprite.get_pixel(x, y)
			if pixel.a < SOLID_ALPHA:
				sprite.set_pixel(x, y, Color.TRANSPARENT)
			else:
				var color := Color(roundf(pixel.r * 31) / 31.0, roundf(pixel.g * 31) / 31.0, roundf(pixel.b * 31) / 31.0)
				sprite.set_pixel(x, y, color)
