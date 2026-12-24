extends "res://scripts/ui_base.gd"
## This panel only reads observations, never live character state.
var column: VBoxContainer
var medicine := -1
var food := -1
var fighters := []
var matches := []

func dated(value: String,day: int) -> String:
	return "%s (제%d일)"%[value,day] if day else "미확인"

func observations(s) -> Dictionary:
	var known: Dictionary = s.journal.ledger(s)
	for id in known:
		var file: Dictionary = s.guild.latest("person",id)
		if file.is_empty():
			continue
		var observation: Dictionary = known[id].duplicate(true)
		if file.day>observation.get("status_day",0) or (file.day==observation.get("status_day",0) and file.position==s.journal.entries.get(id,{}).get("lines",[]).size()):
			observation.status = file.report.status
			if not file.report.activity.is_empty():
				observation.status += " · "+file.report.activity.title
			observation.status_day = file.day
		known[id] = observation
	for line in s.journal.announcements:
		if line.source=="치료" and known.has(line.actor) and line.day>known[line.actor].get("status_day",0):
			known[line.actor] = known[line.actor].duplicate()
			known[line.actor].status = line.status
			known[line.actor].status_day = line.day
	return known

func card(parent: Control,title: String) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel",_style(Color("#fff4dd"),Color("#c6ac85"),10,16))
	parent.add_child(panel)
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation",8)
	panel.add_child(column)
	write(title,23,GREEN)

func write(text: String,size := 18,color := INK) -> void:
	var label := _label(text,size,color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(label)

func meter(value: int,goal: int,threshold := 0) -> void:
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 16
	bar.show_percentage = false
	bar.max_value = maxi(goal,value)
	bar.value = maxi(0,value)
	bar.add_theme_stylebox_override("background",_style(Color("#dfccab"),PAPER,6,0))
	bar.add_theme_stylebox_override("fill",_style(GREEN,GREEN,6,0))
	column.add_child(bar)
	if threshold:
		for n in [threshold,goal]:
			var mark := ColorRect.new()
			mark.color = WOOD
			bar.add_child(mark)
			mark.anchor_left = n/bar.max_value
			mark.anchor_right = mark.anchor_left
			mark.anchor_bottom = 1
			mark.offset_left = -3
			mark.offset_top = -3
			mark.offset_bottom = 3

func support(value: int,limits: Array,levels: Array) -> void:
	var grade := int(value>=limits[0])+int(value>=limits[1])
	var message := "미확인"
	if value>=0:
		var need := "최고 단계" if grade==2 else "%s까지 %d 부족"%[levels[grade+1],limits[grade]-value]
		message = "%d / %d   ·   %s   ·   %s"%[value,limits[1],levels[grade],need]
	write("예상 지원   "+message,21,WOOD)
	meter(value,limits[1],limits[0])
	write("%s %d 미만       %s %d 이상       %s %d 이상"%[levels[0],limits[0],levels[1],limits[0],levels[2],limits[1]],17,MUTED)

func condition(route: Dictionary,ranks: Array,criteria: Dictionary) -> void:
	var pool := fighters.duplicate()
	var names := []
	var missing := []
	var goals: Array = route.fighters.duplicate()
	goals.sort_custom(func(a,b):return ranks.find(a)>ranks.find(b))
	for rank in goals:
		if pool.is_empty() or pool.front().level<ranks.find(rank):
			missing.append(rank+" 이상 1명")
		else:
			names.append(pool.pop_front().name)
	matches.append(names)
	var medical := ""
	var ok := missing.is_empty()
	if route.has("medical"):
		var goal: int = criteria.medical[criteria.levels.find(route.medical)-1]
		medical = "의료 %s 이상   ·   "%route.medical+("미확인" if medicine<0 else ("충족" if medicine>=goal else "%d점 부족"%(goal-medicine)))
		ok = ok and medicine>=goal
	var title := " 이상 1명 + 별도 ".join(goals)+" 이상 1명"
	if goals.size()==2 and goals[0]==goals[1]:
		title = goals[0]+" 이상 2명"
	column.add_child(HSeparator.new())
	var count := str(names.size()) if fighters else "?"
	write("%s     %s / %d명    ·    %s"%[title,count,goals.size(),"충족" if ok else ("준비 중" if fighters else "미확인")],20,WOOD)
	meter(names.size(),goals.size())
	write("해당  "+((", ".join(names)) if names else ("없음" if fighters else "미확인"))+("     더 필요  "+", ".join(missing) if missing else ""))
	if medical:
		write(medical,18,GREEN)

func build(s,top: Control) -> void:
	var info := _label("     제%d일  ·  확인분 기준으로 실제 참전과 지원량은 달라질 수 있습니다."%s.day,17,MUTED)
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(info)
	var help := _button("의료 기준 상세")
	top.add_child(help)
	var box := AcceptDialog.new()
	box.title = "의술 경지별 역량과 약재 가치"
	box.get_label().add_theme_font_size_override("font_size",20)
	add_child(box)
	help.pressed.connect(func():box.popup_centered(Vector2i(425,370)))
	var rules: Dictionary = s.activities.joint.rules
	var paths: Dictionary = s.activities.rules.paths
	var detail := []
	for i in paths.medical.ranks.size():
		detail.append("%s    최대 %d점"%[paths.medical.ranks[i],rules.capacity[i]])
	detail.append("")
	for id in rules.points:
		detail.append("%s    %d점"%[s.catalog[id].name,rules.points[id]])
	box.dialog_text = "\n".join(detail)
	custom_minimum_size.y = 590
	var row := HBoxContainer.new()
	add_child(row)
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	row.minimum_size_changed.connect(func():custom_minimum_size.y=maxf(590,row.get_combined_minimum_size().y))
	row.add_theme_constant_override("separation",16)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	for side in [left,right]:
		row.add_child(side)
		side.size_flags_horizontal = SIZE_EXPAND_FILL
		side.add_theme_constant_override("separation",12)
	var criteria: Dictionary = s.defense.criteria()
	var known := observations(s)
	var doctors := []
	var rations := []
	var people := []
	for id in known:
		var p: Dictionary = known[id]
		var rank: String = p.get("rank","") if p.get("rank_day",0)>0 else ""
		var date: int = p.get("stock_day",0)
		var status: String = p.get("status","미확인")
		people.append("%s    %s    ·    %s"%[p.name,dated(rank,p.get("rank_day",0)),dated(status,p.get("status_day",0))])
		if status in ["사망","전사"] or not s.defense.rules.roles.has(id):
			continue
		var role: String = s.defense.rules.roles[id].role
		if role=="전투" and rank in paths.martial.ranks:
			fighters.append({"name":p.name,"level":paths.martial.ranks.find(rank)})
		var amount := "미확인"
		if date and p.has("rations"):
			amount = dated("%d개"%p.rations,date)
			food = maxi(food,0)+int(p.rations*criteria.provisions.get("rations",1))
		rations.append(p.name+"  "+amount)
		if role!="의료 지원":
			continue
		var index: int = paths.medical.ranks.find(rank)
		var cap := int(rules.capacity[index]) if index>=0 else -1
		var value: int = s.activities.joint.medicine_value({"stock":p.medicine}) if date and p.has("medicine") else -1
		doctors.append("%s   %s   ·   역량 %s"%[p.name,dated(rank,p.get("rank_day",0)),str(cap) if cap>=0 else "미확인"])
		if value>=0:
			doctors.append("약재 %d점   ·   "%value+dated(s.delivery.summary(s,p.medicine) if p.medicine else "없음",date))
		else:
			doctors.append("약재 미확인")
		if mini(cap,value)>=0:
			medicine = maxi(medicine,0)+mini(cap,value)
			for target in criteria.medical:
				if mini(cap,value)>=target:
					continue
				if cap<target and value<target:
					doctors.append("다음 단계에는 의술 성장과 약재가 모두 필요합니다.")
				elif cap<target:
					doctors.append("약재는 충분합니다. 의원의 의술을 키우세요.")
				else:
					doctors.append("치료 역량은 충분합니다. 약재를 더 확보하세요.")
				break
	fighters.sort_custom(func(a,b):return a.level>b.level)
	card(left,"무림 전력   ·   아래 조건 중 하나만 충족")
	for route in criteria.victory:
		condition(route,paths.martial.ranks,criteria)
	column.add_child(HSeparator.new())
	write("확인된 인물",21,GREEN)
	write("\n".join(people) if people else "인물 정보 미확인")
	card(right,"의료 지원")
	support(medicine,criteria.medical,criteria.levels)
	write("\n".join(doctors) if doctors else "의원과 약재 미확인")
	card(right,"물자 지원   ·   건량")
	support(food,criteria.supply,criteria.levels)
	write("\n".join(rations) if rations else "보유 건량 미확인")
