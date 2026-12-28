extends "res://scripts/ui_base.gd"

signal changed
signal closed

var s
var day: int
var dates_picker: OptionButton
var dates := {}
var list := VBoxContainer.new()
var form: VBoxContainer
var editor_title := _label("계획 추가",23,GREEN)
var heading := _label("",23,GREEN)
var editing := ""
var date: OptionButton
var kind: OptionButton
var person: OptionButton
var item: OptionButton
var phase: OptionButton
var goal := SpinBox.new()
var memo := LineEdit.new()
var hint := _label("",17,MUTED)

func _panel(parent: Control) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",_style(PAPER,Color("#b49871"),10,18))
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",10)
	card.add_child(col)
	return col

func _pick(parent: Control,choices: Dictionary) -> OptionButton:
	var button := OptionButton.new()
	_style_button(button,"",false)
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(button)
	for id in choices:
		button.add_item(choices[id])
		button.set_item_metadata(button.item_count-1,id)
	return button

func _field(title: String,control: Control) -> void:
	var row := HBoxContainer.new()
	form.add_child(row)
	var label := _label(title,19)
	label.custom_minimum_size.x = 115
	row.add_child(label)
	control.size_flags_horizontal = SIZE_EXPAND_FILL
	control.custom_minimum_size.y = 46
	if control.get_parent():
		control.reparent(row)
	else:
		row.add_child(control)

func build(state,selected: int) -> void:
	s = state
	for d in range(1,int(s.config.invasion_day)+1):
		dates[d] = "제%d일"%d + ("  ·  오늘" if d==s.day else "")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#e5d1ac")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	add_child(layout)
	layout.set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,24)
	layout.add_theme_constant_override("separation",16)
	var bar := HBoxContainer.new()
	layout.add_child(bar)
	bar.add_theme_constant_override("separation",24)
	var back := _button("돌아가기")
	back.pressed.connect(func():
		closed.emit()
		queue_free())
	bar.add_child(back)
	bar.add_child(_label("점주수첩",30,WOOD))
	dates_picker = _pick(bar,dates)
	dates_picker.select(selected-1)
	dates_picker.item_selected.connect(func(i): _open(i+1))
	bar.add_child(_label("오늘은 제%d일"%s.day,20,GREEN))
	var body := HBoxContainer.new()
	layout.add_child(body)
	body.add_theme_constant_override("separation",18)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	var left := _panel(body)
	left.add_child(heading)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	scroll.add_child(list)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	form = _panel(body)
	form.add_child(editor_title)
	date = _pick(form,dates)
	_field("계획 날짜",date)
	kind = _pick(form,s.notebook.KINDS)
	_field("계획 유형",kind)
	kind.item_selected.connect(func(_i): _fields())
	phase = _pick(form,s.notebook.STAGES)
	_field("완료 기준",phase)
	var people := {"":"모든 인물"}
	for id in s.profiles:
		people[id] = s.profiles[id].name
	person = _pick(form,people)
	_field("대상 인물",person)
	var items := {"":"모든 물품"}
	for id in s.catalog:
		items[id] = s.catalog[id].name
	item = _pick(form,items)
	_field("대상 물품",item)
	goal.min_value = 1
	goal.max_value = 9999
	goal.get_line_edit().add_theme_font_size_override("font_size",20)
	_field("목표 수량",goal)
	memo.placeholder_text = "잊지 말아야 할 일을 적어 두세요"
	memo.add_theme_font_size_override("font_size",19)
	memo.max_length = 180
	_field("기록",memo)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_vertical = SIZE_EXPAND_FILL
	form.add_child(hint)
	var actions := HBoxContainer.new()
	form.add_child(actions)
	var reset := _button("새로 쓰기")
	reset.pressed.connect(func(): _edit({}))
	actions.add_child(reset)
	var save := _button("계획 저장",true)
	save.size_flags_horizontal = SIZE_EXPAND_FILL
	save.pressed.connect(_store)
	actions.add_child(save)
	_open(selected)

func _value(picker: OptionButton):
	return picker.get_item_metadata(picker.selected)

func _fields() -> void:
	var k: String = _value(kind)
	person.get_parent().visible = k in ["support","delivery"]
	item.get_parent().visible = k in ["acquire","support","delivery"]
	phase.get_parent().visible = k=="delivery"
	goal.get_parent().visible = k!="free"
	hint.text = "등록 후 계획 날짜에 달성한 수량만 반영합니다."
	if k=="free":
		hint.text = "목록에서 직접 완료하면 실제 완료 날짜가 남습니다."
	elif k=="intel":
		hint.text = "계획 날짜에 새로 구입한 개방 정보 건수를 셉니다."
	elif k=="support":
		hint.text = "판매·교환·선물과 표국 배송으로 인물이 받은 물품을 셉니다."
	elif k=="delivery":
		hint.text = "계획 날짜에 발송하거나 실제로 수령한 물품 수량을 셉니다."
	if editing!="":
		hint.text += "  기록 외의 항목을 바꾸면 진행도가 초기화됩니다."

func _edit(p: Dictionary) -> void:
	editing = p.get("id","")
	editor_title.text = "계획 수정" if editing!="" else "계획 추가"
	date.select(p.get("day",day)-1)
	kind.select(s.notebook.KINDS.keys().find(p.get("kind","acquire")))
	phase.select(int(p.get("phase")=="arrival"))
	person.select(s.profiles.keys().find(p.get("person",""))+1)
	item.select(s.catalog.keys().find(p.get("item",""))+1)
	goal.value = p.get("goal",1)
	memo.text = p.get("text","")
	_fields()

func _store() -> void:
	goal.apply()
	var draft := {"day":_value(date),"kind":_value(kind),"text":memo.text}
	var targets := {"person":person,"item":item,"phase":phase}
	for key in targets:
		var picker: OptionButton = targets[key]
		if picker.get_parent().visible:
			draft[key] = _value(picker)
	if goal.get_parent().visible:
		draft.goal = int(goal.value)
	if not s.notebook.put(s,editing,draft):
		hint.text = "확보할 물품을 선택하세요." if draft.kind=="acquire" else "기록할 내용을 입력하세요."
		return
	dates_picker.select(draft.day-1)
	_open(draft.day)
	changed.emit()

func _delete(id: String) -> void:
	var dialog := ConfirmationDialog.new()
	add_child(dialog)
	dialog.title = "계획 삭제"
	dialog.dialog_text = "이 계획을 수첩에서 지울까요?"
	dialog.ok_button_text = "삭제"
	dialog.cancel_button_text = "취소"
	dialog.confirmed.connect(func():
		s.notebook.remove(id)
		_open(day)
		changed.emit())
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered()

func _finish(id: String) -> void:
	s.notebook.complete(s,id)
	_refresh()
	changed.emit()

func _open(d: int) -> void:
	day = d
	_edit({})
	_refresh()
	list.get_parent().scroll_vertical = 0

func _refresh() -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	for e in s.specials.records:
		if e.day==day:
			var line := _label("특별 일정 · "+e.status+"   "+e.title+"  "+e.reason+e.result,19,GREEN)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			list.add_child(line)
			list.add_child(HSeparator.new())
	var rows: Array = s.notebook.on_day(day)
	var count := rows.filter(func(p): return p.done).size()
	heading.text = "제%d일 계획   ·   %d / %d 완료"%[day,count,rows.size()]
	if rows.is_empty():
		list.add_child(_label("아직 적어 둔 계획이 없습니다.",19,MUTED))
	for p in rows:
		var line := _label(s.notebook.describe(s,p))
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(line)
		var bar := HBoxContainer.new()
		list.add_child(bar)
		var status := _label("제%d일 완료"%p.completed_day if p.done else "미완료",18,GREEN if p.done else MUTED)
		status.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.add_child(status)
		if p.kind=="free" and not p.done:
			var finish := _button("완료",true)
			finish.pressed.connect(_finish.bind(p.id))
			bar.add_child(finish)
		var edit := _button("수정")
		edit.pressed.connect(_edit.bind(p))
		bar.add_child(edit)
		var erase := _button("삭제")
		erase.pressed.connect(_delete.bind(p.id))
		bar.add_child(erase)
		list.add_child(HSeparator.new())
