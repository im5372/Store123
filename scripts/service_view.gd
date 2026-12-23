extends "res://scripts/ui_base.gd"

signal closed
signal journal
signal route
var s
var wallet := _label("",21,GREEN)
var speech := _label("",19)

func _panel(body: Control,weight: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = weight
	panel.add_theme_stylebox_override("panel",_style(PAPER,Color("#b49871"),10,16))
	body.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",12)
	panel.add_child(col)
	return col

func _picker(b: OptionButton) -> void:
	_style_button(b,"",false)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.get_popup().add_theme_font_size_override("font_size",19)
	b.get_popup().add_theme_constant_override("v_separation",12)

func _stage(paths: Dictionary,caption: String) -> Control:
	var art := preload("res://scripts/visuals.gd").new()
	art.config.backgrounds.service = {"path":paths.background}
	art.config.background = "service"
	art.config.characters.agent = {"path":paths.actor,"body":[0,0,1024,1536],"height":0.86,"floor":0.98}
	var fallback := _label(caption,20,MUTED)
	fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return art.stage("agent",fallback)

func _frame(caption: String,person_name: String,art: Control) -> HBoxContainer:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#e5d1ac")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	add_child(layout)
	layout.set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,20)
	layout.add_theme_constant_override("separation",14)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var back := _button("돌아가기")
	back.pressed.connect(close)
	header.add_child(back)
	var title := _label("   "+caption,30,WOOD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(wallet)
	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",14)
	layout.add_child(body)
	var left := _panel(body,34)
	left.add_child(_label(person_name,20,GREEN))
	left.add_child(art)
	speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speech.custom_minimum_size.y = 60
	left.add_child(speech)
	return body

func close() -> void:
	hide()
	closed.emit()
	queue_free()
