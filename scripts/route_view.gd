extends "res://scripts/ui_base.gd"

signal closed
signal rescheduled
signal journal
signal market
signal chronicle(day: int)

var shop
var notes := _button("강호록")
var booking := _button("특별 일정 등록",true)
var restriction := _label("",17,MUTED)

var segment := -1
var cards := []
var strip := HBoxContainer.new()
var events := VBoxContainer.new()
var data := preload("res://scripts/route_data.gd").new()
var selected := 0
var track := HBoxContainer.new()
var detail := VBoxContainer.new()
var heading := _label("",22,GREEN)
var markers := {}
var previous := _button("이전 구간")
var following := _button("다음 구간")

class Milestone extends Button:
	var today := false
	var past := false
	var chosen := false
	var day: int
	func _draw() -> void:
		var center := size/2
		var ink := Color("#34665e") if today else Color("#785337")
		var sand := Color("#c5a77c")
		var paper := Color("#fff3da")
		if chosen:
			draw_style_box(get_theme_stylebox("pressed"),Rect2(Vector2(5,3),size-Vector2(10,6)))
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
	shop = s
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
	back.tooltip_text = "강호여정도 닫기"
	var title := _label("강호여정도",30,WOOD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(_label("제%d일    ·    마교 침공까지 %d일     "%[data.today,data.duration-data.today],21,GREEN))
	top.add_child(back)
	layout.add_child(track)
	track.add_theme_constant_override("separation",8)
	for i in data.sections.size():
		var card := _button("")
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.pressed.connect(move_to.bind(i))
		card.clip_text = true
		# Fill only from a disclosed event; otherwise retain the plain card.
		var art := TextureRect.new()
		art.name = "EventArt"
		art.mouse_filter = MOUSE_FILTER_IGNORE
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		card.add_child(art)
		art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		track.add_child(card)
		cards.append(card)
	var home := _button("오늘로 이동",true)
	home.pressed.connect(jump.bind(data.today))
	previous.pressed.connect(move.bind(-1))
	following.pressed.connect(move.bind(1))
	var bottom := HBoxContainer.new()
	bottom.size_flags_vertical = SIZE_EXPAND_FILL
	bottom.add_theme_constant_override("separation",14)
	layout.add_child(bottom)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.12
	left.add_theme_constant_override("separation",10)
	bottom.add_child(left)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",_style(PAPER,Color("#b49871"),9,10))
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 2.1
	left.add_child(panel)
	var timeline := VBoxContainer.new()
	panel.add_child(timeline)
	strip.add_theme_constant_override("separation",0)
	strip.custom_minimum_size.y = 132
	timeline.add_child(strip)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	timeline.add_child(scroll)
	events.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(events)
	var rumors := VBoxContainer.new()
	var rumor_col := _column(left,_label("강호풍문",21,GREEN),rumors,1.0)
	rumor_col.get_parent().size_flags_vertical = SIZE_EXPAND_FILL
	var info := _column(bottom,heading,detail,1.0)
	info.add_child(restriction)
	info.add_child(booking)
	booking.pressed.connect(_reserve)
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
	for b in [previous,home,following]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		footer.add_child(b)
	notes.pressed.connect(func(): chronicle.emit(selected))
	footer.add_child(notes)
	for caption in ["강호인연록","시세첩"]:
		var button := _button(caption)
		button.custom_minimum_size.x = 150
		button.pressed.connect(journal.emit if caption=="강호인연록" else market.emit)
		footer.add_child(button)
	jump(data.today)

func reload(s) -> void:
	data.build(s)
	segment = -1
	jump(selected)

func _reserve() -> void:
	var editor := preload("res://scripts/special_view.gd").new()
	add_child(editor)
	editor.saved.connect(func(day):
		selected = day
		reload(shop)
		rescheduled.emit())
	editor.build(shop,selected)

func _marker(day: int) -> void:
	var pin := Milestone.new()
	pin.day = day
	pin.today = day==data.today
	pin.past = day<data.today
	pin.size_flags_horizontal = SIZE_EXPAND_FILL
	pin.size_flags_vertical = SIZE_EXPAND_FILL
	pin.add_theme_stylebox_override("pressed",_style(Color("#daeadb"),GREEN,9,2))
	for mode in ["normal","hover","focus"]:
		pin.add_theme_stylebox_override(mode,StyleBoxEmpty.new())
	pin.pressed.connect(select.bind(day))
	strip.add_child(pin)
	markers[day] = pin
	var above := "오늘" if pin.today else ("지난 기록" if pin.past else "예정")
	var count: int = data.days.get(day,[]).size()+int(data.prices.has(day))
	if data.days.get(day,[]).any(func(row): return row.origin=="점주수첩"):
		above += " · 계획"
	for upper in [true,false]:
		var label := _label(above if upper else ("%d건"%count if count else "—"),17,GREEN if pin.today else MUTED)
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pin.add_child(label)
		label.set_anchors_preset(PRESET_CENTER)
		label.offset_left = -48
		label.offset_right = 48
		label.offset_top = -61 if upper else 35
		label.offset_bottom = label.offset_top+24

func _lanes(first: int,last: int) -> void:
	var lanes := []
	for day in range(first,last+1):
		var rows: Array = data.days.get(day,[]).duplicate()
		if data.prices.has(day):
			rows.append({"title":"시세 변동"})
		for event in rows:
			if day!=maxi(first,event.get("first",day)):
				continue
			var end := mini(last,event.get("last",day))
			var lane := 0
			while lane<lanes.size() and lanes[lane].end>=day:
				lane += 1
			if lane==lanes.size():
				var line := Control.new()
				line.custom_minimum_size.y = 39
				events.add_child(line)
				lanes.append({"end":0,"line":line})
			lanes[lane].end = end
			var chip := _button(event.title,end>day or event.get("origin")=="특별 일정")
			chip.add_theme_font_size_override("font_size",16)
			chip.clip_text = true
			chip.custom_minimum_size = Vector2.ZERO
			chip.tooltip_text = event.title
			chip.pressed.connect(select.bind(day))
			lanes[lane].line.add_child(chip)
			chip.anchor_left = float(day-first)/(last-first+1)
			chip.anchor_right = float(end-first+1)/(last-first+1)
			chip.anchor_bottom = 1
			chip.offset_left = 2
			chip.offset_right = -2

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
	notes.disabled = day>shop.day
	var e: Dictionary = shop.specials.at(day)
	restriction.text = shop.specials.blocked(shop,day,e.get("id",0))
	restriction.visible = restriction.text!=""
	booking.disabled = restriction.visible
	booking.text = "예약 변경 및 취소" if e.get("status")=="예약됨" else "특별 일정 등록"
	for id in markers:
		markers[id].chosen = id==day
		markers[id].queue_redraw()
	heading.text = "제%d일   ·   %s"%[day,"공개 일정" if day>data.today else "확인한 기록"]
	for child in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	detail.get_parent().scroll_vertical = 0
	if not data.days.has(day) and not data.prices.has(day):
		_line(detail,"확인된 기록이 없습니다.",MUTED)
	for row in data.days.get(day,[]):
		var who := " · ".join(row.people)
		var caption: String = row.get("source",row.origin)
		if who!="" and not row.people.all(func(person): return person in row.text):
			caption += "  |  "+who
		var text: String = row.text
		if not row.has("source"):
			text = row.title + ("   ·   "+text if text!="" else "")
		var status := "예정" if day>data.today else "확인"
		if row.has("source"):
			caption = "인연록 · "+caption if who!="" else "강호 소식 · "+caption
		if row.origin=="개방":
			status = "구매 정보" if day<=data.today else "예정"
		elif row.origin=="공통 일정":
			status = "공개 일정"
		_line(detail,caption+"    ·    "+row.get("phase",status),GREEN)
		_line(detail,text)
		detail.add_child(HSeparator.new())
	if data.prices.has(day):
		_line(detail,"시세첩   ·   전일 대비 확정 시세",GREEN)
		_line(detail,"매입가  /  상인 판매가  /  인물 판매가  (은자)",MUTED)
		for change in data.prices[day]:
			_line(detail,change)

func jump(day: int) -> void:
	var index := floori(float(day-1)/data.SPAN)
	if index!=segment:
		segment = index
		for i in cards.size():
			var spec: Dictionary = data.sections[i]
			var title := "제%d~%d일   ·   %s\n%s"%[spec.first,spec.last,spec.status,spec.title]
			if spec.theme!="":
				title = spec.theme+"\n"+title
			var art: TextureRect = cards[i].get_node("EventArt")
			if spec.illustration.begins_with("res://") and ResourceLoader.exists(spec.illustration,"Texture2D"):
				art.texture = load(spec.illustration) as Texture2D
				art.anchor_right = 0.2
				art.modulate.a = 0.5
			_style_button(cards[i],title,i==segment)
			cards[i].add_theme_font_size_override("font_size",16 if spec.theme!="" else 18)
			cards[i].custom_minimum_size.y = 78
			cards[i].tooltip_text = title
		for holder in [strip,events]:
			for child in holder.get_children():
				holder.remove_child(child)
				child.queue_free()
		markers.clear()
		var part: Dictionary = data.sections[index]
		for n in range(part.first,part.last+1):
			_marker(n)
		_lanes(part.first,part.last)
		events.get_parent().scroll_vertical = 0
		previous.disabled = segment==0
		following.disabled = segment==cards.size()-1
	select(day)

func move_to(index: int) -> void:
	jump(data.sections[index].first)

func move(direction: int) -> void:
	move_to(clampi(segment+direction,0,cards.size()-1))

func close() -> void:
	hide()
	closed.emit()
	queue_free()
