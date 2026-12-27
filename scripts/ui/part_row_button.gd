class_name PartRowButton
extends Button
## Row of the Parts drawer. Its tooltip is a small data sheet: what the part is, what it works with, and what it must not be
## combined with. `tooltip_text` holds the same as plain text.

const TOOLTIP_WIDTH_PX: float = 380.0

var _data: ComponentData


func _init(data: ComponentData) -> void:
	_data = data
	var lines: PackedStringArray = []
	for line: Array in _get_lines():
		lines.append(line[0])
	tooltip_text = "\n".join(lines)


## [text, color] of every paragraph.
func _get_lines() -> Array[Array]:
	var lines: Array[Array] = [
		[tr(_data.description), ThemeBuilder.TEXT_PRIMARY],
		[tr("%s (%d pins)") % [_data.get_dimensions_text(), _data.pins.size()], ThemeBuilder.TEXT_MUTED],
	]
	if not _data.get_specs_summary().is_empty():
		lines.append([_data.get_specs_summary(), ThemeBuilder.ACCENT_TEXT])
	if _data.specs.has("compatible_boards"):
		lines.append([
			tr("Compatible boards: %s") % tr(String(_data.specs["compatible_boards"])), ThemeBuilder.TEXT_PRIMARY,
		])
	if _data.specs.has("notes"):
		lines.append([tr(String(_data.specs["notes"])), ThemeBuilder.TEXT_PRIMARY])
	if not _data.get_restrictions().is_empty():
		lines.append([tr("Restrictions: %s") % _data.get_restrictions(), ThemeBuilder.AMBER_TEXT])
	return lines


func _make_custom_tooltip(_for_text: String) -> Object:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	var title := Label.new()
	title.text = tr(_data.name)
	ThemeBuilder.apply_title_font(title)
	column.add_child(title)
	for line: Array in _get_lines():
		var label := Label.new()
		label.text = line[0]
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = TOOLTIP_WIDTH_PX
		label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
		label.add_theme_color_override("font_color", line[1])
		column.add_child(label)
	return column
