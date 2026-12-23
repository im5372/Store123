extends "res://scripts/ui_base.gd"

signal closed
signal journal
signal market

const WIDTH := 204
var data := preload("res://scripts/route_data.gd").new()
var selected := 0
var track := ScrollContainer.new()
var detail := VBoxContainer.new()
var heading := _label("",22,GREEN)
var markers := {}
var previous := _button("이전 구간")
var following := _button("다음 구간")

class Milestone extends Button:
	var today := false
	var past := false
	var chosen := false
	var interval := false
	var day: int
	func _draw() -> void:
		var center := size/2
		var ink := Color("#34665e") if today else Color("#785337")
		var sand := Color("#c5a77c")
		var paper := Color("#fff3da")
		if chosen:
			draw_style_box(get_theme_stylebox("pressed"),Rect2(Vector2(5,3),size-Vector2(10,6)))
		if interval:
			draw_line(Vector2(0,size.y-10),Vector2(size.x,size.y-10),ink,4)
		var a := Vector2(0,center.y)
		var b := Vector2(size.x,center.y)
		if past:
			draw_line(a,b,ink,4,true)
		else:
			draw_dashed_line(a,b,sand,3,9)
		draw_circle(center,32,ink if today or chosen else sand,true,-1,true)
		draw_circle(center,29,ink if today or past else paper,true,-1,true)
		draw_string(get_theme_default_font(),center+Vector2(-40,7),"%d일"%day,HORIZONTAL_ALIGNMENT_CENTER,80,19,paper if today or past else ink)

func build(s) -> void:
	data.build(s)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#e5d1ac")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	add_child(layout)
	layout.set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,20)
	layout.add_theme_constant_override("separation",12)
	var top := HBoxContainer.new()
	layout.add_child(top)
	var back := _button("돌아가기")
	back.pressed.connect(close)
	top.add_child(back)
	var title := _label("   강호여정도",30,WOOD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(_label("오늘  ·  제%d일     "%data.today,21,GREEN))
	var home := _button("오늘로 이동",true)
	home.pressed.connect(jump.bind(data.today))
	previous.pressed.connect(move.bind(-1))
	following.pressed.connect(move.bind(1))
	for b in [previous,home,following]:
		top.add_child(b)
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel",_style(PAPER,WOOD,10,8))
	layout.add_child(paper)
	track.custom_minimum_size.y = 200
	track.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	track.scroll_deadzone = 8
	paper.add_child(track)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation",0)
	strip.size_flags_vertical = SIZE_EXPAND_FILL
	track.add_child(strip)
	for day in range(1,data.duration+1):
		_marker(strip,day)
	var bottom := HBoxContainer.new()
	bottom.size_flags_vertical = SIZE_EXPAND_FILL
	bottom.add_theme_constant_override("separation",14)
	layout.add_child(bottom)
	_column(bottom,heading,detail,1.45).add_child(_label("다음 공통 사건    "+data.next,17,GREEN))
	var rumors := VBoxContainer.new()
	_column(bottom,_label("강호풍문",22,GREEN),rumors,1.0)
	if data.rumors.is_empty():
		_line(rumors,"아직 전해진 풍문이 없습니다.",MUTED)
	for rumor in data.rumors.values():
		_line(rumors,rumor.title+"   ·   "+rumor.status,GREEN)
		_line(rumors,rumor.text)
		_line(rumors,"%s에게 들음   ·   제%d일 확인"%[rumor.name,rumor.day],MUTED)
		if rumor.result!="":
			_line(rumors,"제%d일  %s"%[rumor.updated,rumor.result])
	var footer := HBoxContainer.new()
	layout.add_child(footer)
	for caption in ["강호인연록","시세첩"]:
		var button := _button(caption)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.pressed.connect(journal.emit if caption=="강호인연록" else market.emit)
		footer.add_child(button)
	track.get_h_scroll_bar().changed.connect(_arrows)
	track.get_h_scroll_bar().value_changed.connect(func(_v): _arrows())
	jump(data.today)
	jump.call_deferred(data.today)

func _marker(strip: Control,day: int) -> void:
	var pin := Milestone.new()
	pin.day = day
	pin.today = day==data.today
	pin.past = day<data.today
	pin.custom_minimum_size.x = WIDTH
	pin.size_flags_vertical = SIZE_EXPAND_FILL
	pin.add_theme_stylebox_override("pressed",_style(Color("#daeadb"),GREEN,9,2))
	for mode in ["normal","hover","focus"]:
		pin.add_theme_stylebox_override(mode,StyleBoxEmpty.new())
	pin.pressed.connect(select.bind(day))
	strip.add_child(pin)
	markers[day] = pin
	var major: Array = data.days.get(day,[]).filter(func(r): return not r.get("minor",false))
	pin.interval = major.any(func(row): return row.get("last",0)>row.get("first",0))
	var above := "오늘" if pin.today else ("지난 기록" if pin.past else "앞으로")
	var below := ""
	if not major.is_empty():
		below = major[0].title
		if major.size()>1:
			below += "  외 %d건"%(major.size()-1)
	for upper in [true,false]:
		var label := _label(above if upper else below,18,GREEN if pin.today else (MUTED if upper else INK))
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if not upper:
			pin.tooltip_text = below
		pin.add_child(label)
		label.set_anchors_preset(PRESET_CENTER)
		label.offset_left = -93
		label.offset_right = 93
		label.offset_top = -74 if upper else 43
		label.offset_bottom = label.offset_top+30

func _column(parent: Control,title: Label,lines: VBoxContainer,ratio: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = ratio
	panel.add_theme_stylebox_override("panel",_style(PAPER,Color("#b49871"),9,14))
	parent.add_child(panel)
	var col := VBoxContainer.new()
	panel.add_child(col)
	col.add_child(title)
	col.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	lines.size_flags_horizontal = SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation",9)
	scroll.add_child(lines)
	return col

func _line(parent: Control,value: String,color := INK) -> void:
	var label := _label(value,18,color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)

func select(day: int) -> void:
	selected = day
	for id in markers:
		markers[id].chosen = id==day
		markers[id].queue_redraw()
	heading.text = "제%d일   ·   %s"%[day,"공개 일정" if day>data.today else "확인한 기록"]
	for child in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	detail.get_parent().scroll_vertical = 0
	if not data.days.has(day):
		_line(detail,"확인된 기록이 없습니다.",MUTED)
	for row in data.days.get(day,[]):
		var who := " · ".join(row.people)
		var caption: String = row.get("source",row.origin)
		if who!="" and not row.people.all(func(person): return person in row.text):
			caption += "  |  "+who
		var text: String = row.text
		if not row.has("source"):
			text = row.title + ("   ·   "+text if text!="" else "")
		_line(detail,caption+"   ·   "+text)

func jump(day: int) -> void:
	select(day)
	track.scroll_horizontal = maxi(0,int((day-0.5)*WIDTH-track.size.x/2))
	_arrows()

func move(direction: int) -> void:
	track.scroll_horizontal += direction*maxi(1,floori(track.size.x/WIDTH)-1)*WIDTH

func _arrows() -> void:
	var bar := track.get_h_scroll_bar()
	previous.disabled = bar.value<=0
	following.disabled = bar.value+bar.page>=bar.max_value-1

func close() -> void:
	hide()
	closed.emit()
	queue_free()
