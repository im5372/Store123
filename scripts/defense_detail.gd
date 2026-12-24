extends "res://scripts/ui_base.gd"
## Before the battle, read only dated public observations. Past reports stand alone.
var body := VBoxContainer.new()

func line(text: String,size := 19,color := INK) -> void:
	var label := _label(text,size,color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(label)

func section(title: String) -> void:
	body.add_child(HSeparator.new())
	line(title,23,GREEN)

func build(s,report := {}) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel",_style(PAPER,WOOD,0,28))
	var col := VBoxContainer.new()
	panel.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	var back := _button("돌아가기")
	top.add_child(back)
	back.pressed.connect(queue_free)
	var preview: bool = report.is_empty()
	top.add_child(_label("    항전 준비 현황" if preview else "    항전 결과 상세",29,WOOD))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(scroll)
	scroll.add_child(body)
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",9)
	if preview:
		var view := preload("res://scripts/readiness.gd").new()
		body.add_child(view)
		view.build(s,top)
		return
	line("%s     ·     주민 피해 %s     ·     의료 %s     ·     물자 %s"%["승리" if report.won else "패배",report.civilians,report.medical_status,report.supply_status],22)
	var criteria: Dictionary = report.get("criteria",{})
	section("무림 전력    ·    다음 조건 중 하나 충족")
	if criteria.is_empty():
		line("이 여정에는 판정 기준이 저장되지 않았습니다.",18,MUTED)
	for route in criteria.get("victory",[]):
		var parts: Array[String] = []
		for rank in route.fighters:
			parts.append(rank+" 이상 무인 1명")
		var text := " 및 별도 ".join(parts)
		if parts.size()==2 and parts[0]==parts[1]:
			text = route.fighters[0]+" 이상 무인 2명"
		if route.has("medical"):
			text += "    +    의료 지원 "+route.medical+" 이상"
		text = ("충족     " if route.id in report.conditions else "미충족  ")+text
		line(text)
	var known: Dictionary = report.roster
	for p in known.values():
		line("%s    ·    %s    ·    %s"%[p.name,p.rank,"참전" if p.participates else "불참 · "+p.reason],19,WOOD)
	section("의료 지원")
	scale_info(criteria,"medical",report.get("medicine",0))
	for p in known.values():
		if p.role=="의료 지원":
			line("%s  ·  %s     치료 역량 %s     보유 약재 가치 %s     실제 지원 %s"%[p.name,p.rank,p.get("capacity","미확인"),p.get("value","미확인"),p.get("contribution","미확인")])
	line("참전 의원이 가진 약재는 각 의원의 치료 역량까지만 활용할 수 있습니다.",18,MUTED)
	section("물자 지원")
	scale_info(criteria,"supply",report.get("provisions",0))
	line("참전자가 지닌 건량만 집계합니다. 점주의 창고에 남은 물자는 포함되지 않습니다.",18,MUTED)
	section("다음 여정을 위한 조언")
	if not report.won:
		line("함께 싸울 무인의 경지와 부상 상태를 살펴 승리 조건을 갖추세요.")
	if report.medical_grade<2:
		var capacity := 0
		var value := 0
		for p in known.values():
			if p.role=="의료 지원" and p.participates:
				capacity += int(p.get("capacity",0))
				value += int(p.get("value",0))
		if criteria.is_empty():
			line("의료 지원이 부족했습니다. 의원의 참전과 약재 확보를 함께 살펴보세요.")
		elif capacity==0:
			line("침공일에 의원이 참여할 수 있도록 건강과 활동 일정을 살펴보세요.")
		else:
			var target: int = criteria.medical[report.medical_grade]
			if capacity<target:
				line("의원의 치료 역량을 높이려면 의술 수련을 도와주세요.")
			if value<target:
				line("의원에게 치료에 쓸 약재를 더 보내세요.")
	if report.supply_grade<2:
		line("침공 전에 참전할 이들에게 건량을 더 건네세요.")
	if report.won and report.medical_grade==2 and report.supply_grade==2:
		line("승리 조건을 갖추고 의료와 물자를 모두 충분히 마련했습니다.")

func scale_info(criteria: Dictionary,key: String,value: int) -> void:
	if not criteria.has(key):
		line("실제 지원 %d    ·    단계 기준 미확인"%value)
		return
	var limits: Array = criteria[key]
	var grades: Array = criteria.levels
	line("%s %d 미만     /     %s %d 이상     /     %s %d 이상"%[grades[0],limits[0],grades[1],limits[0],grades[2],limits[1]],18,MUTED)
	var tier := int(value>=limits[0])+int(value>=limits[1])
	var next := "최고 단계" if tier==2 else "%s까지 %d 부족"%[grades[tier+1],limits[tier]-value]
	line("%d / %d    ·    %s     ·     %s"%[value,limits[1],grades[tier],next],20,GREEN)
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 14
	bar.show_percentage = false
	bar.max_value = limits[1]
	bar.value = value
	bar.add_theme_stylebox_override("background",_style(Color("#dfccab"),PAPER,6,0))
	bar.add_theme_stylebox_override("fill",_style(GREEN,GREEN,6,0))
	body.add_child(bar)
