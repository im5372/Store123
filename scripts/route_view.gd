extends "res://scripts/ui_base.gd"
## Read-only. Unknown slots are derived from the segment boundaries, never a hidden record.
signal closed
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
		var text := "제%d일      미확인 사건"%end
		var active := false
		for event in events:
			if event.day>=first and event.day<=end:
				text = "제%d일      %s     ·     %s"%[event.day,event.title,event.status]
				active = event.status=="진행 중"
				break
		var card := _label(text,21,PAPER if active else INK)
		card.add_theme_stylebox_override("normal",_style(GREEN if active else Color("#fff4dd"),Color("#cbb38c"),6,9))
		col.add_child(card)
		cards.append(card)
