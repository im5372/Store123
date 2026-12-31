extends "res://scripts/ui_base.gd"
## Presentation only. The shop owns acknowledgement, the calendar owns effects.
signal dismissed
const DIR := "res://assets/events/badges/"
static var art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/event_badges.json"))
var confirm: Button
var badge: TextureRect
var panel := PanelContainer.new()

static func picture(id: String, side: int) -> TextureRect:
	var node := TextureRect.new()
	node.custom_minimum_size = Vector2(side,side)
	node.size_flags_horizontal = SIZE_SHRINK_CENTER
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.mouse_filter = MOUSE_FILTER_IGNORE
	for key in [id,"unknown"]:
		var path: String = DIR+art.get(key,{}).get("file","")
		if path!=DIR and ResourceLoader.exists(path,"Texture2D"):
			node.texture = load(path)
			if node.texture:
				break
	if not node.texture:
		var fallback := Label.new()
		fallback.text = "?"
		fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fallback.add_theme_font_size_override("font_size",side/2)
		fallback.add_theme_color_override("font_color",WOOD)
		node.add_child(fallback)
		fallback.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return node

static func effects(s,e: Dictionary) -> String:
	if e.id=="invasion":
		return "마지막 영업을 마친 뒤 항전 준비와 결말로 이어집니다."
	var season = s.world.major.season
	var spec: Dictionary = season.rules.effects.get(e.id,{})
	if s.config.invasion_day!=15 or spec.is_empty():
		return ""
	var lines := PackedStringArray()
	var prices := PackedStringArray()
	var wants := PackedStringArray()
	for item in s.catalog:
		var product: Dictionary = s.catalog[item]
		if season.factor(s,item,e.day)>1.0:
			var group: String = product.category if product.category in spec.get("categories",[]) else product.name
			if group not in prices:
				prices.append(group)
	for id in e.get("people",[]):
		if not s.profiles.has(id):
			continue
		for wanted in season.requested_items(spec,id,s.profiles[id].path):
			if s.catalog.has(wanted) and s.catalog[wanted].name not in wants:
				wants.append(s.catalog[wanted].name)
	if prices:
		var span := "제%d일 한정"%e.day if e.last==e.day else "제%d~%d일"%[e.day,e.last]
		lines.append("%s   ·   %s 시세 상승"%[span," · ".join(prices)])
	if wants and e.has("people"):
		lines.append("손님이 찾을 수 있는 물품   ·   "+", ".join(wants))
	return "\n".join(lines)

func _line(col: Control,text: String,font: int,color: Color) -> void:
	var label := _label(text,font,color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(label)

func build(s,e: Dictionary,replay := false) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.12,0.08,0.04,0.60)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.add_child(panel)
	panel.custom_minimum_size.x = 680
	panel.add_theme_stylebox_override("panel",_style(PAPER,WOOD,14,26))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",14)
	panel.add_child(col)
	_line(col,"제%d일  ·  아침"%e.day,21,GREEN)
	badge = picture(e.id,164)
	col.add_child(badge)
	_line(col,e.title,32,WOOD)
	_line(col,art.get(e.id,{}).get("story",e.description),21,INK)
	var info := effects(s,e)
	if info!="":
		col.add_child(HSeparator.new())
		_line(col,info,18,GREEN)
	confirm = _button("돌아가기" if replay else "영업 준비",true)
	confirm.custom_minimum_size = Vector2(250,54)
	confirm.size_flags_horizontal = SIZE_SHRINK_CENTER
	col.add_child(confirm)
	confirm.pressed.connect(func():
		hide()
		dismissed.emit()
		queue_free(),CONNECT_ONE_SHOT)
	confirm.grab_focus()
	modulate.a = 0
	create_tween().tween_property(self,"modulate:a",1.0,0.18)
