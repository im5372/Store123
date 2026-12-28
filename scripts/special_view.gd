extends "res://scripts/ui_base.gd"

signal saved(day: int)
var shop
var prior := {}
var dates := OptionButton.new()
var people := OptionButton.new()
var remaining := _label("",22,GREEN)
var hint := _label("",19,WOOD)
var save := _button("일정 등록",true)
var choices := {}
var selected := ""

func build(s,day: int) -> void:
	shop = s
	prior = s.specials.at(day)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color("#e5d1ac")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := PanelContainer.new()
	add_child(card)
	card.set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,66)
	card.add_theme_stylebox_override("panel",_style(PAPER,WOOD,12,26))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",16)
	card.add_child(col)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",28)
	header.add_child(_label("특별 일정",28,WOOD))
	col.add_child(header)
	_style_button(dates,"",false)
	header.add_child(dates)
	dates.custom_minimum_size.x = 200
	for d in range(s.day+1,int(s.config.invasion_day)):
		dates.add_item("제%d일"%d,d)
		if d==day:
			dates.select(dates.item_count-1)
		dates.set_item_disabled(dates.item_count-1,s.specials.blocked(s,d,prior.get("id",0))!="")
	dates.item_selected.connect(func(_i): _targets())
	header.add_child(remaining)
	col.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",14)
	scroll.add_child(rows)
	for id in s.specials.rules.events:
		var rule: Dictionary = s.specials.rules.events[id]
		var row := HBoxContainer.new()
		rows.add_child(row)
		row.add_theme_constant_override("separation",20)
		var b := _button(rule.name)
		row.add_child(b)
		choices[id] = b
		b.pressed.connect(_choose.bind(id))
		var desc := _label(rule.description,19)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(desc)
	_style_button(people,"",false)
	col.add_child(people)
	col.add_child(hint)
	var bar := HBoxContainer.new()
	col.add_child(bar)
	bar.add_theme_constant_override("separation",14)
	var back := _button("돌아가기")
	back.pressed.connect(queue_free)
	bar.add_child(back)
	if not prior.is_empty():
		var cancel := _button("예약 취소")
		cancel.pressed.connect(func():
			if shop.specials.cancel(shop,prior.day):
				saved.emit(prior.day)
				queue_free())
		bar.add_child(cancel)
		save.text = "예약 변경"
	save.size_flags_horizontal = SIZE_EXPAND_FILL
	save.pressed.connect(_store)
	bar.add_child(save)
	selected = prior.get("kind",choices.keys().front())
	_targets()

func _targets() -> void:
	var day := dates.get_selected_id()
	remaining.text = "해당 구간 남은 기회  %d회   ·   예약 무료"%shop.specials.remaining(day)
	people.clear()
	for id in shop.specials.guests(shop,day):
		people.add_item("초청 대상    ·    "+shop.profiles[id].name)
		people.set_item_metadata(people.item_count-1,id)
		if id==prior.get("target"):
			people.select(people.item_count-1)
	_choose(selected)

func _choose(kind: String) -> void:
	selected = kind
	for id in choices:
		_style_button(choices[id],shop.specials.rules.events[id].name,id==kind)
		choices[id].custom_minimum_size = Vector2(225,68)
	var visit: bool = shop.specials.rules.events[kind].effect=="visit"
	people.visible = visit and people.item_count>0
	save.disabled = visit and not people.visible
	if save.disabled:
		hint.text = "이날 초청할 수 있는 인연이 없습니다."
	elif visit:
		hint.text = "초청은 일반 방문객 한 자리를 사용합니다."
	else:
		hint.text = "최대 %d종 추가 입고 · 당일 시세 적용 · 전날까지 변경 및 취소 가능"%shop.specials.rules.extra_types

func _store() -> void:
	var day := dates.get_selected_id()
	var id: String = people.get_item_metadata(people.selected) if people.visible else ""
	if shop.specials.reserve(shop,day,selected,id,prior.get("day",0)):
		saved.emit(day)
		queue_free()
	else:
		hint.text = "예약 조건을 다시 확인해 주세요."
