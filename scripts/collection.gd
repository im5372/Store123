extends "res://scripts/archive_screen.gd"

signal start_requested(choice: String)
const Help = preload("res://scripts/help_button.gd")
const HELP := {
	"backgrounds":"해금한 만물상의 모습을 선택할 수 있습니다.",
	"titles":"강호에서 얻은 명예로운 이름을 선택할 수 있습니다.",
	"perks":"지난 여정의 유산을 이어받아 새로운 여정을 시작할 수 있습니다."
}
var journey
var from_shop := false
var legacy
var choice := "none"
var confirm: Button
var help_popup := AcceptDialog.new()

func build(slot, preparing := false, shop := false) -> void:
	from_shop = shop
	journey = slot
	legacy = slot.legacy
	profile = slot._profile()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(help_popup)
	if profile.is_empty():
		closed.emit.call_deferred()
		queue_free()
		return
	var paper := ColorRect.new()
	paper.color = Color("#e6d2ad")
	add_child(paper)
	paper.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	help_popup.title = "도움말"
	help_popup.ok_button_text = "닫기"
	open(prepare if preparing else collection)

func _help(message: String) -> void:
	help_popup.dialog_text = message
	help_popup.popup_centered(Vector2i(520,160))

func _info(parent: Control, message: String) -> void:
	var info := _link(parent,"ⓘ",_help.bind(message))
	info.custom_minimum_size.x = 46
	info.size_flags_vertical = SIZE_SHRINK_CENTER
	info.tooltip_text = message
	info.add_theme_font_size_override("font_size",24)

func _button_area(panel: Control, message: String, callback: Callable) -> Help:
	var button := Help.new()
	button.flat = true
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.configure(message,_help)
	button.activated.connect(callback)
	panel.add_child(button)
	return button

func _option(parent: Control,label: String,message: String,callback: Callable,primary := false) -> Help:
	var button := Help.new()
	_style_button(button,label,primary)
	button.configure(message,_help)
	button.activated.connect(callback)
	parent.add_child(button)
	return button

func _count(group: String) -> String:
	var ids: Array = legacy.rules[group].keys()
	return "%d / %d" % [ids.filter(func(id): return id in profile[group]).size(),ids.size()]

func _icon(canvas: Control,group: String) -> void:
	var c := canvas.size/2
	var gold := Color("#bb8540")
	if group == "backgrounds":
		canvas.draw_rect(Rect2(c+Vector2(-60,-14),Vector2(120,80)),WOOD)
		canvas.draw_colored_polygon(PackedVector2Array([c+Vector2(-90,-14),c+Vector2(0,-74),c+Vector2(90,-14)]),GREEN)
		canvas.draw_rect(Rect2(c+Vector2(-17,10),Vector2(34,56)),PAPER)
		for x in [-49,27]:
			canvas.draw_rect(Rect2(c+Vector2(x,5),Vector2(22,22)),gold)
	elif group == "titles":
		for sign_x in [-1,1]:
			canvas.draw_line(c,c+Vector2(sign_x*36,70),GREEN,30)
		canvas.draw_circle(c-Vector2(0,20),58,gold)
		canvas.draw_arc(c-Vector2(0,20),46,0,TAU,72,PAPER,4,true)
		canvas.draw_circle(c-Vector2(0,20),26,WOOD)
	else:
		for x in [-76,2]:
			canvas.draw_rect(Rect2(c+Vector2(x,-56),Vector2(74,112)),GREEN)
			for y in [-24,0,24]:
				canvas.draw_line(c+Vector2(x+16,y),c+Vector2(x+58,y),PAPER,4)

func collection() -> void:
	_begin("만물보감")
	var header := page.get_child(0)
	header.get_child(0).text = "영업으로 돌아가기" if from_shop else "로비로 돌아가기"
	header.get_child(-1).custom_minimum_size.x = header.get_child(0).get_combined_minimum_size().x
	var row := _box(page,true)
	for group in HELP:
		var card := _card(row)
		var content := _box(card)
		var top := _box(content,true,0)
		_line(top,legacy.LABELS[group],28,GREEN)
		_info(top,HELP[group])
		var area := _card(content)
		var icon := Control.new()
		area.add_child(icon)
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		icon.draw.connect(_icon.bind(icon,group))
		_button_area(area,HELP[group],open.bind(details.bind(group)))
		_line(content,_count(group),28)
		_option(content,"살펴보기",HELP[group],open.bind(details.bind(group)),true)

func _panel_for(parent: Control,selected: bool) -> PanelContainer:
	var panel := _card(parent)
	if selected:
		var style := _style(Color("#eef0d8"),GREEN,10,10)
		style.set_border_width_all(4)
		panel.add_theme_stylebox_override("panel",style)
	return panel

func details(group: String) -> void:
	_begin(legacy.LABELS[group]+"     ·     "+_count(group))
	if group == "perks":
		_perks(page,false)
		_line(page,"가업은 새 여정을 준비할 때 하나만 선택할 수 있습니다.",19,MUTED)
		return
	var grid := GridContainer.new()
	grid.columns = 2 if group == "backgrounds" else 3
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	for axis in ["h","v"]:
		grid.add_theme_constant_override(axis+"_separation",12)
	page.add_child(grid)
	for id in legacy.rules[group]:
		var spec: Dictionary = legacy.rules[group][id]
		var scenery := group == "backgrounds"
		var owned: bool = id in profile[group]
		var active: bool = id == (profile.background if scenery else profile.title)
		var ready: bool = not scenery or legacy.visuals.available(id)
		var col := _box(_panel_for(grid,active))
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		if scenery and ready:
			var art: TextureRect = legacy.visuals._layer(legacy.visuals._texture(legacy.visuals.config.backgrounds[id].path))
			art.size_flags_vertical = SIZE_EXPAND_FILL
			col.add_child(art)
		elif scenery:
			_line(col,"풍경 준비 중",22,MUTED)
		var row := _box(col,true,0)
		_line(row,spec.name,24,GREEN)
		_info(row,spec.condition)
		_line(col,spec.condition,18,MUTED)
		var label := "사용 중" if active else ("해금 · 선택" if ready else "해금 완료")
		var button := _option(col,label if owned else "잠김",spec.condition,_select.bind(group,id),active)
		button.disabled = not owned or active or not ready

func _select(group: String,id: String) -> void:
	if journey.select(group,id):
		profile = journey._profile()
		details(group)
	elif journey.error != "":
		_help(journey.error)

func _perks(parent: Control,selectable: bool) -> void:
	var list := _box(parent)
	for id in legacy.rules.perks:
		var spec: Dictionary = legacy.rules.perks[id]
		var owned: bool = id in profile.perks
		var active: bool = selectable and choice == id
		var row := _box(_panel_for(list,active),true)
		_line(row,spec.name,22,GREEN)
		var description := _box(row,false,2)
		description.alignment = BoxContainer.ALIGNMENT_CENTER
		_line(description,spec.description,20)
		_line(description,spec.condition,17,MUTED)
		var help: String = spec.description+" · "+spec.condition
		_info(row,help)
		if selectable and owned:
			var button := _option(row,"선택됨" if active else "선택",help,_choose.bind(id),active)
			button.size_flags_vertical = SIZE_SHRINK_CENTER
		else:
			var status := _label("해금 완료" if owned else "잠김",19,MUTED)
			status.custom_minimum_size.x = 90
			status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(status)

func _choose(id: String) -> void:
	if id in profile.perks:
		choice = id
		prepare()

func prepare() -> void:
	_begin("새 여정 준비")
	var body := _box(page,true)
	var left := _box(_card(body),false,2)
	var visual = legacy.visuals
	visual.choose(profile.background)
	_line(left,legacy.rules.backgrounds[visual.config.background].name,24,GREEN)
	var image: TextureRect = visual.background_layer()
	image.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(image)
	_line(left,"별호   ·   "+legacy.rules.titles[profile.title].name,22)
	var right := _box(body,false,3)
	_line(right,"가업을 하나 선택하세요",22,GREEN)
	_perks(right,true)
	confirm = _link(page,"여정 시작",_confirm,true)
	confirm.custom_minimum_size.y = 56

func _confirm() -> void:
	start_requested.emit(choice)
