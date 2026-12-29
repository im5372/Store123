extends RefCounted
## Preparation is a detached snapshot. Only combat casualties use random draws.
const SAVE_PATH := "user://last_defense.dat"
var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/defense.json"))
var endings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/endings.json"))
var preparation := {}
var result := {}
var rng := RandomNumberGenerator.new()

func absence(s,p: Dictionary) -> String:
	if not p.alive:
		return "사망"
	if not p.activity.is_empty() and p.activity.end >= s.day:
		var id: String = p.activity.id
		var title: String = s.activities.rules.events.get(id,{}).get("title","무공 지도" if id == "mentor" else "치료")
		return "%s 중 · 제%d일 종료 예정" % [title,p.activity.end]
	if p.injury not in ["","경상"] and (p.hurt_until < 0 or p.hurt_until >= s.day):
		return p.injury
	return ""

func _level(amount: int,limits: Array) -> int:
	return int(amount >= limits[0]) + int(amount >= limits[1])

func criteria() -> Dictionary:
	var data := {}
	for key in ["medical","supply","levels","victory","provisions"]:
		data[key] = rules[key].duplicate(true)
	return data

func prepare(s) -> void:
	if not preparation.is_empty() or not s.invasion_reached():
		return
	rng.seed = hash([s.rng.seed,"defense"])
	var ranks: Array = s.activities.rules.paths.martial.ranks
	var med_rules: Dictionary = s.activities.joint.rules
	var supplies := 0
	var medicine := 0
	var roster := {}
	var attending := []
	var absent := {}
	for id in s.people:
		var p: Dictionary = s.people[id]
		var reason := absence(s,p)
		var role: String = rules.roles.get(id,{}).get("role",s.profiles[id].role)
		if id=="soyeon":
			reason = "비전투 직업"
		var injury: String = p.injury if p.hurt_until < 0 or p.hurt_until >= s.day else ""
		var row := {"name":s.profiles[id].name,"role":role,"rank":p.rank,"level":ranks.find(p.rank),
			"alive":p.alive,"injury":injury,"old_wound":p.injured,"reason":reason,
			"participates":reason.is_empty(),"activity":p.activity.duplicate(true),
			"equipment":s.economy.equipment(p),"income":p.income.duplicate(true),"silver":p.silver,
			"item_effects":p.get("item_effects",[]).duplicate(true),
			"training":p.training.duplicate(true),"progress":p.progress,
			"history":p.history.duplicate(true),"favor":p.favor,"stock":p.stock.duplicate()}
		if role=="의료 지원":
			var index: int = s.activities.rules.paths.medical.ranks.find(p.rank)
			row.capacity = int(med_rules.capacity[index])
			row.value = s.activities.joint.medicine_value(p)
			row.contribution = mini(row.capacity,row.value) if reason=="" else 0
			medicine += row.contribution
		roster[id] = row
		if reason != "":
			absent[id] = reason
			continue
		attending.append(id)
		for item in rules.provisions:
			supplies += int(p.stock.get(item,0)) * int(rules.provisions[item])
	var med := _level(medicine,rules.medical)
	var supply := _level(supplies,rules.supply)
	preparation = {"version":1,"run_id":s.run_id,"day":s.day,"roster":roster,
		"criteria":criteria(),"health":s.journal.announcements.filter(func(line):return line.source=="치료").duplicate(true),
		"participants":attending,"absent":absent,"ranks":ranks.duplicate(),
		"medicine":medicine,"medical_grade":med,"medical_status":rules.levels[med],
		"provisions":supplies,"supply_grade":supply,"supply_status":rules.levels[supply],
		"deliveries":s.delivery.orders.duplicate(true),
		"supplier_trades":s.supplier_trades.duplicate(true),
		"episodes":s.story.episodes.duplicate(true),"journal":s.journal.entries.duplicate(true),"chains":s.story.chains.duplicate(true),
		"world":s.world.events.duplicate(true)}

func conditions(snapshot: Dictionary) -> Array:
	var fighters := []
	for p in snapshot.roster.values():
		if p.participates and p.role == "전투":
			fighters.append(p.level)
	fighters.sort()
	fighters.reverse()
	var matches := []
	var limits: Dictionary = snapshot.get("criteria",rules)
	for route in limits.victory:
		if snapshot.medical_grade < limits.levels.find(route.get("medical","부족")):
			continue
		var requirements := []
		for rank in route.fighters:
			requirements.append(snapshot.ranks.find(rank))
		requirements.sort()
		requirements.reverse()
		if fighters.size() < requirements.size():
			continue
		# Strongest first, each fighter can fill just one slot in each route.
		var met := true
		for i in range(requirements.size()):
			if fighters[i] < requirements[i]:
				met = false
		if met:
			matches.append(route.id)
	return matches

func risk(p: Dictionary,report: Dictionary) -> int:
	var spec: Dictionary = rules.risk
	var value := int(spec[report.outcome]) + int(spec.medical[report.medical_grade])
	value -= int(p.level >= report.ranks.find(spec.strong))
	value += int(p.level < report.ranks.find(spec.weak_below))
	if p.injury == "경상":
		value += int(spec.minor)
	return clampi(value,0,spec.outcomes.size()-1)

func casualty(level: int,roll: int) -> String:
	var odds: Array = rules.risk.outcomes[level]
	if roll <= odds[0]:
		return "무사"
	return "부상" if roll <= odds[0]+odds[1] else "전사"

func overall(won: bool,civilians: String,survivors: int,total: int,deaths: int,wounds: int) -> String:
	if won:
		if deaths > 0 or civilians == "심각":
			return "costly"
		if survivors == total and wounds == 0 and civilians == "적음":
			return "peace"
		return "victory"
	if civilians == "심각" and deaths > 0:
		return "fall"
	if civilians != "심각" and survivors > 0:
		return "hope"
	return "scarred"

func personal(id: String,p: Dictionary,report: Dictionary) -> String:
	match id:
		"hayeon":
			return preload("res://scripts/swordsman.gd").new().ending(p,report)
		"soyeon":
			return preload("res://scripts/herbalist.gd").new().ending(p)
		"baek":
			if p.damage == "전사":
				return "last_sword"
			if not p.participates:
				return "dream"
			return "star" if p.level >= report.ranks.find("이류") else "late"
		"jang":
			if p.damage == "전사":
				return "sacrifice"
			if p.alive:
				for event in p.history:
					if event.id == "mentor" and event.get("student_advanced",false):
						return "teacher"
			if not p.participates:
				return "retired"
			for event in p.history:
				if event.id in ["heal","old_care"] and not p.old_wound and p.level >= report.ranks.find("절정"):
					return "returned"
			return "loyal"
		"hwa":
			if not p.participates or report.medical_grade == 0:
				return "shortfall"
			return "master" if report.medical_grade == 2 and p.rank in ["명의","신의"] else "healer"
	return ""

func resolve() -> Dictionary:
	if not result.is_empty() or preparation.is_empty():
		return result
	var report := preparation.duplicate(true)
	report.conditions = conditions(report)
	report.won = not report.conditions.is_empty()
	report.outcome = "victory" if report.won else "defeat"
	report.civilians = rules.civilian[report.outcome][report.medical_grade + report.supply_grade]
	var deaths := 0
	var wounds := 0
	var survivors := 0
	for id in report.roster:
		var p: Dictionary = report.roster[id]
		p.damage = ""
		if p.participates and p.role == "전투":
			p.risk = risk(p,report)
			p.damage = casualty(p.risk,rng.randi_range(1,100))
			if p.damage == "전사":
				p.alive = false
				deaths += 1
			elif p.damage == "부상":
				p.injury = "부상"
				wounds += 1
		survivors += int(p.alive and rules.roles.has(id))
		p.status = ("생존" if p.injury == "" else p.injury + " · 생존") if p.alive else ("전사" if p.damage == "전사" else "사망")
		p.ending = personal(id,p,report)
		# The ending still comes from actual history, never from advice alone.
		for episode in report.get("episodes",{}).values():
			if episode.actor==id and episode.get("choice")=="teacher" and episode.get("outcome")=="성공":
				for event in p.history:
					if event.id=="mentor" and event.get("key")==episode.event and event.get("student_advanced",false):
						p.story_note = "점주의 권유로 이어진 가르침 속에서 무공의 새 경지를 열었다."
	report.ending = overall(report.won,report.civilians,survivors,rules.roles.size(),deaths,wounds)
	result = report
	return result

func save_result(path := SAVE_PATH) -> bool:
	if result.is_empty():
		return false
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp,FileAccess.WRITE)
	if file == null:
		return false
	file.store_var(result)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok:
		return false
	var verify := FileAccess.open(tmp,FileAccess.READ)
	if not verify or verify.get_var(false) != result:
		return false
	verify.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),ProjectSettings.globalize_path(path)) == OK

func load_result(path := SAVE_PATH) -> bool:
	if not result.is_empty() or not preparation.is_empty() or not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path,FileAccess.READ)
	if not file:
		return false
	var data = file.get_var(false)
	if not data is Dictionary or data.get("version") != 1 or not endings.has(data.get("ending","")):
		return false
	if data.get("roster",{}).has("hayeon"):
		endings.merge(preload("res://scripts/swordsman.gd").new().endings())
	for id in ["baek","jang","hwa"]:
		if not endings.has(data.get("roster",{}).get(id,{}).get("ending","")):
			return false
	if data.roster.has("soyeon"):
		endings.merge(preload("res://scripts/herbalist.gd").new().endings())
	result = data
	return true
