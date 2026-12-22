extends Control

const INK := Color("#352820")
const MUTED := Color("#755e4a")
const PAPER := Color("#f5e7cc")
const WOOD := Color("#533b2d")
const GREEN := Color("#34665e")

func _style(bg: Color, border: Color, radius: int = 8, padding: int = 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(radius)
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = padding
	box.content_margin_bottom = padding
	return box

func _label(value: String, size: int = 20, color: Color = INK) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

func _button(value: String, primary: bool = false) -> Button:
	return _style_button(Button.new(),value,primary)

func _style_button(button: Button,value: String,primary: bool) -> Button:
	button.text = value
	button.custom_minimum_size = Vector2(90, 46)
	button.add_theme_font_size_override("font_size", 20)
	var base := GREEN if primary else WOOD
	for mode in ["normal", "hover", "pressed", "disabled", "focus"]:
		var color := base
		if mode == "hover":
			color = base.lightened(0.11)
		elif mode == "pressed":
			color = base.darkened(0.13)
		elif mode == "disabled":
			color = Color("#b5a78e")
		button.add_theme_stylebox_override(mode, _style(color, color.darkened(0.18), 7, 6))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(c, Color("#fff5dd"))
	button.add_theme_color_override("font_disabled_color", Color("#6b5f51"))
	return button

const RARITY_COLORS := {
	"일반": Color("#726e65"), "고급": Color("#3b7854"), "희귀": Color("#3f6d9a"),
	"영웅": Color("#7955a1"), "전설": Color("#a47929")
}

func _amount(value: float) -> String:
	return ("%.2f" % value).trim_suffix("0").trim_suffix("0").trim_suffix(".")+"은자"
