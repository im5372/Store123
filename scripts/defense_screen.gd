extends MarginContainer
## Three views of the same journey. Only the preparation action resolves combat.
var action: Button
const Archive = preload("res://scripts/archive_screen.gd")
var viewer: Archive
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

func display(resolved: bool) -> void:
	var ui = get_parent()
	ui._clear(self)
	show()
	if resolved:
		screen = "result"
		viewer = Archive.new()
		ui.add_child(viewer)
		viewer.setup(ui)
		viewer.finale()
		return
	var data: Dictionary = ui.state.defense.preparation
	save_failed = false
	screen = "prepare"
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
	col.add_theme_constant_override("separation",7 if data.roster.size()>=5 else 12)
	panel.add_child(col)
	var headline := _row(col)
	var title := "마교 침공"
	var summary := "아침이 밝았다. 각자의 자리에서 강호를 지킬 이들이 모였다."
	_text(headline,title,32,ui.GREEN)
	_spacer(headline)
	_text(headline,"의료  " + data.medical_status + "      보급  " + data.supply_status,20,ui.WOOD)
	_text(col,summary,20,ui.INK)
	for id in data.roster:
		var p: Dictionary = data.roster[id]
		col.add_child(HSeparator.new())
		var row := _row(col)
		row.size_flags_vertical = SIZE_EXPAND_FILL
		row.add_child(ui.visuals.thumbnail(id,66 if data.roster.size()>3 else 88))
		_text(row,p.name,25,ui.INK,125)
		_text(row,p.role,20,ui.MUTED,140)
		_text(row,p.rank,21,ui.INK,145)
		_text(row,_status(p),21,ui.GREEN if p.participates else ui.MUTED)
	var bar := _row(page)
	_text(bar,"참여 인물과 물자는 확정됐습니다.",18,ui.MUTED)
	_spacer(bar)
	if ui.journey != null:
		var back = ui._button("만물상 로비로")
		back.pressed.connect(ui._show_lobby)
		bar.add_child(back)
	action = ui._button("항전 시작",true)
	action.custom_minimum_size = Vector2(180,54)
	action.pressed.connect(_start)
	bar.add_child(action)
