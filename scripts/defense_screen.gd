extends MarginContainer
## Three views of the same journey. Only the preparation action resolves combat.
var action: Button
var home: Button
var screen := ""
var save_failed := false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for edge in ["left","right"]:
		add_theme_constant_override("margin_" + edge,48)
	for edge in ["top","bottom"]:
		add_theme_constant_override("margin_" + edge,32)

func _start() -> void:
	var shop = get_parent().state
	if shop.defense.result.is_empty() and not shop.start_defense().is_empty():
		var journey = get_parent().journey
		var path: String = journey.directory.path_join("last_defense.dat") if journey != null else shop.defense.SAVE_PATH
		save_failed = not shop.defense.save_result(path)
		if not get_parent()._save():
			save_failed = true
	display(true)

func _text(parent: Control,value: String,size: int,ink: Color,width := 0) -> Label:
	var line: Label = get_parent()._label(value,size,ink)
	line.custom_minimum_size.x = width
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(line)
	return line

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",18)
	parent.add_child(row)
	return row

func _spacer(parent: Control) -> void:
	var space := Control.new()
	space.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(space)

func _status(p: Dictionary) -> String:
	if not p.participates:
		return "불참  ·  " + p.reason
	var note := "경상" if p.injury == "경상" else ("옛 부상" if p.old_wound else "정상")
	return "참여  ·  " + note

func _memory(report: Dictionary,id: String) -> String:
	var lines: Array = report.journal.get(id,{}).get("lines",[])
	for i in range(lines.size()-1,-1,-1):
		var record: Dictionary = lines[i]
		if record.source in ["선물","판매","교환","소식","방문"]:
			return "제%d일  ·  %s  ·  %s" % [record.day,record.source,record.text]
	return ""

func display(resolved: bool,stories := false) -> void:
	var ui = get_parent()
	ui._clear(self)
	show()
	var defense = ui.state.defense
	var data: Dictionary = defense.result if resolved else defense.preparation
	if not resolved:
		save_failed = false
	screen = "stories" if stories else ("result" if resolved else "prepare")
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation",16)
	add_child(page)
	var top := _row(page)
	_text(top,"강호만물상",24,ui.WOOD)
	_spacer(top)
	_text(top,"제%d일   /   최종 항전" % data.day,20,ui.GREEN)
	var panel: PanelContainer = ui._panel()
	page.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",12)
	panel.add_child(col)
	var headline := _row(col)
	var title := "마교 침공"
	var summary := "아침이 밝았다. 각자의 자리에서 강호를 지킬 이들이 모였다."
	if resolved:
		var ending: Dictionary = defense.endings[data.ending]
		title = ("승리" if data.won else "패배") + "    ·    " + ending.title
		summary = ending.text
	if stories:
		title = "인물별 결말"
		summary = ""
	_text(headline,title,32,ui.GREEN if not resolved or data.won else Color("#933d2d"))
	_spacer(headline)
	if resolved:
		_text(headline,"주민 피해  " + data.civilians,20,ui.WOOD)
	_text(headline,"의료  " + data.medical_status + "      보급  " + data.supply_status,20,ui.WOOD)
	if summary != "":
		_text(col,summary,20,ui.INK)
	if resolved and not stories:
		var routes: Array[String] = []
		for rule in defense.rules.victory:
			if rule.id in data.conditions:
				routes.append(rule.title)
		_text(col,"승리 조건    " + ("충족하지 못함" if routes.is_empty() else "   /   ".join(routes)),18,ui.MUTED)
	for id in data.roster:
		var p: Dictionary = data.roster[id]
		col.add_child(HSeparator.new())
		var row := _row(col)
		row.size_flags_vertical = SIZE_EXPAND_FILL
		var illustration: String = defense.endings[p.ending].image if stories else ""
		row.add_child(ui.visuals.thumbnail(id,88,illustration))
		var name := _text(row,p.name,25,ui.INK,125)
		name.size_flags_vertical = SIZE_SHRINK_CENTER
		if stories:
			var info := VBoxContainer.new()
			info.size_flags_vertical = SIZE_SHRINK_CENTER
			row.add_child(info)
			var personal: Dictionary = defense.endings[p.ending]
			_text(info,personal.title + "    ·    " + p.rank,21,ui.GREEN)
			_text(info,personal.text,18,ui.INK)
			var memory := _memory(data,id)
			if memory != "":
				var line := _text(info,memory,16,ui.MUTED)
				line.clip_text = true
				info.size_flags_horizontal = SIZE_EXPAND_FILL
		else:
			_text(row,p.role,20,ui.MUTED,140)
			_text(row,p.rank,21,ui.INK,145)
			if resolved:
				_text(row,"참여" if p.participates else "불참",19,ui.MUTED,100)
				_text(row,p.status,22,Color("#933d2d") if not p.alive else ui.GREEN)
			else:
				_text(row,_status(p),21,ui.GREEN if p.participates else ui.MUTED)
	var bar := _row(page)
	var hint := "참여 인물과 물자는 확정됐습니다."
	if resolved:
		hint = "결과를 저장하지 못했습니다." if save_failed else "이번 항전의 기록을 확인할 수 있습니다."
	_text(bar,hint,18,ui.MUTED)
	_spacer(bar)
	if resolved:
		home = ui._button("메인 화면으로")
		home.pressed.connect(ui._main)
		bar.add_child(home)
	elif ui.journey != null:
		var back = ui._button("만물상 로비로")
		back.pressed.connect(ui._show_lobby)
		bar.add_child(back)
	var caption := "항전 시작" if not resolved else ("항전 결과" if stories else "인물별 결말")
	action = ui._button(caption,true)
	action.custom_minimum_size = Vector2(180,54)
	action.pressed.connect(display.bind(true,not stories) if resolved else _start)
	bar.add_child(action)
