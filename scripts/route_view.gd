extends "res://scripts/ui_base.gd"
## Read-only. Unknown slots are derived from the segment boundaries, never a hidden record.
signal closed
const Notice = preload("res://scripts/event_popup.gd")
var cards := []
var panel := PanelContainer.new()

func build(s) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.13,0.09,0.05,0.52)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	panel.add_theme_stylebox_override("panel",_style(PAPER,WOOD,12,24))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",14)
	panel.add_child(col)
	var header := HBoxContainer.new()
	col.add_child(header)
	var total := int(s.config.invasion_day)
	var title := _label("여정 진행표     제%d일  /  %d일     ·     마교 침공까지 %d일"%[s.day,total,maxi(total-s.day,0)],23,GREEN)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var back := _button("돌아가기")
	header.add_child(back)
	back.pressed.connect(func():
		hide()
		closed.emit()
		queue_free())
	var strip := GridContainer.new()
	strip.columns = 3
	strip.add_theme_constant_override("h_separation",14)
	strip.add_theme_constant_override("v_separation",8)
	col.add_child(strip)
	var days := GridContainer.new()
	days.columns = mini(15,total)
	col.add_child(days)
	for d in range(1,total+1):
		var mark := _label(str(d),19,PAPER if d<=s.day else WOOD)
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mark.custom_minimum_size = Vector2(49,44)
		mark.add_theme_stylebox_override("normal",_style(GREEN if d==s.day else (WOOD if d<s.day else Color("#ead8b6")),GREEN if d==s.day else PAPER,6,2))
		days.add_child(mark)
	var events: Array = s.world.major.public_events(s)
	var span: int = s.world.major.SPAN
	for first in range(1,total+1,span):
		var end := mini(total,first+span-1)
		var record := {}
		for event in events:
			if event.day>=first and event.day<=end:
				record = s.world.major.records[event.id]
				break
		_card(strip,s,record,end)

func _card(strip: Control,s,e: Dictionary,end: int) -> void:
	var day: int = e.get("day",end)
	var status: String = e.get("status","미확인")
	if status=="완료":
		status = "종료"
	elif e.get("id")=="invasion" and day==s.day and status=="예정":
		status = "진행 중"
	var active := status=="진행 중"
	var box := PanelContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.custom_minimum_size.x = 254
	box.add_theme_stylebox_override("panel",_style(Color("#fff4dd"),GREEN if active else Color("#cbb38c"),9,8))
	strip.add_child(box)
	var body := VBoxContainer.new()
	box.add_child(body)
	var date := _label("제%d일"%day,19,GREEN)
	date.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(date)
	var badge := Notice.picture(e.get("id","unknown"),104)
	body.add_child(badge)
	var card := _label(e.get("title","미확인 사건")+"\n"+status,19,GREEN if active else WOOD)
	card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(card)
	cards.append(card)
	if day<=s.day and status in ["진행 중","종료"]:
		var button := _button("다시 보기",active)
		body.add_child(button)
		button.pressed.connect(func():
			var popup := Notice.new()
			add_child(popup)
			popup.build(s,e,true))
