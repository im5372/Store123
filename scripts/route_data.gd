extends RefCounted
## Only public snapshots enter the travel scroll. No character plans or event rolls.
const TITLES := {"shortage":"약재 품귀","road":"산길의 위험","herbs":"희귀 약초 소식"}
const SPAN := preload("res://scripts/major_events.gd").SPAN
var sections := []
var prices := {}
var days := {}
var rumors := {}
var today: int
var duration: int
var next: String

static func common(s) -> Array:
	return s.world.major.public_events(s)

static func upcoming(s) -> String:
	for event in common(s):
		if event.day<s.day or event.status in ["완료","취소","변경"]:
			continue
		return "제%d일  ·  %s     %s" % [event.day,event.title,"오늘" if event.day==s.day else "%d일 후" % (event.day-s.day)]
	return "공개된 다음 일정이 없습니다."

# Future providers pass only explicitly disclosed intervals and public status.
func schedule(first: int,last: int,title: String,origin: String,detail := "",phase := "") -> void:
	for day in range(maxi(1,first),mini(duration,last)+1):
		var row := {"title":title,"origin":origin,"first":first,"last":last,"text":detail,"people":[]}
		if phase!="":
			row.phase = phase
		days.get_or_add(day,[]).append(row)

func build(s) -> void:
	days.clear()
	rumors.clear()
	today = s.day
	duration = int(s.config.invasion_day)
	next = upcoming(s)
	sections.clear()
	prices.clear()
	var events := common(s)
	for first in range(1,duration+1,SPAN):
		var last := mini(duration,first+SPAN-1)
		var titles := []
		var art := ""
		var status := "미확인"
		var index := sections.size()
		var labels: Array = s.world.major.titles
		var theme: String = labels[index] if duration==labels.size()*SPAN else ""
		for event in events:
			if event.day<=last and event.last>=first:
				titles.append(event.title)
				art = event.illustration if event.illustration!="" else event.icon
				status = event.status
		sections.append({"first":first,"last":last,"title":" · ".join(titles) if titles else "미공개",
			"illustration":art,"status":status,"theme":theme})
	for event in events:
		schedule(event.day,event.last,event.title,event.source,event.description+(" "+s.world.major.records[event.id].get("summary","") if event.status=="완료" else ""),event.status)
	for e in s.specials.records:
		schedule(e.day,e.day,e.title,"특별 일정",e.reason if e.reason!="" else e.result,e.status)
	for p in s.notebook.plans:
		var phase := "제%d일 완료"%p.completed_day if p.done else "내 계획"
		schedule(p.day,p.day,s.notebook.describe(s,p),"점주수첩","",phase)
	for note in s.world.major.notes:
		if note is Dictionary and note.get("kind") in s.world.major.NOTE_TYPES and note.get("first") is int and note.get("title") is String:
			schedule(note.first,note.get("last",note.first),note.title,"점주수첩")
	for day in s.world.quotes:
		if day>today or not s.world.quotes.has(day-1):
			continue
		var changes := []
		for item in s.world.quotes[day]:
			if not s.catalog.has(item) or not s.world.quotes[day-1].has(item):
				continue
			var before: Dictionary = s.world.quotes[day-1][item]
			var after: Dictionary = s.world.quotes[day][item]
			if before!=after:
				changes.append("%s   %d → %d   /   %d → %d   /   %d → %d"%[s.catalog[item].name,before.buy,after.buy,before.merchant,after.merchant,before.visitor,after.visitor])
		if changes:
			prices[day] = changes
	var facts := {}
	for entry in s.journal.entries.values():
		for line in entry.lines:
			if line.day>today:
				continue
			if line.source=="풍문":
				rumors.get_or_add(line.event,{"title":TITLES.get(line.event,"강호 소식"),
					"text":line.text,"name":entry.name,"day":line.day,"status":"날짜 미상","result":""})
			elif line.source in ["소식","요청","결과","진행 중","종료","취소","선물","판매","교환"] or line.text=="첫 만남":
				_add(facts,line,entry.name)
	for line in s.journal.announcements:
		if line.day<=today:
			_add(facts,line,"")
	for row in facts.values():
		if rumors.has(row.id) and row.source in ["진행 중","종료","취소","결과"]:
			var rumor: Dictionary = rumors[row.id]
			if row.day>=rumor.get("updated",rumor.day):
				rumor.updated = row.day
				rumor.result = row.text
				rumor.status = row.source
		days.get_or_add(row.day,[]).append(row)
	_purchases(s)
	for o in s.delivery.orders:
		var detail: String = "%s · %s"%[o.name,o.summary]
		for step in o.steps:
			schedule(step.day,step.day,step.title,"천하표국",detail+(" · "+step.reason if step.reason!="" else ""))
		var stop: int = o.get("finished",o.eta)
		schedule(o.start+1,stop-1,"배송 중","천하표국",detail)
		if not o.processed:
			schedule(o.eta,o.eta,"수령 예정","천하표국",detail)

func _add(facts: Dictionary,line: Dictionary,actor: String) -> void:
	var source: String = line.source
	var event: String = line.event
	var title: String = TITLES.get(event,source)
	var trade := source in ["판매","선물","교환"]
	if line.text=="첫 만남":
		title = "첫 만남"
	elif source=="소식":
		title = line.text.get_slice(" · ",0).left(12)
		if "→" in line.text:
			title = "의술 성장" if "의술" in line.text else "경지 상승"
		elif "무공 지도" in line.text:
			title = "무공 지도"
		elif "치료" in line.text:
			title = "치료 소식"
	var shared := not event.is_empty() and not trade and source!="요청"
	var key := [line.day,event,source,line.text,"" if shared else actor,line.get("sequence",0) if trade else 0]
	var row: Dictionary = facts.get_or_add(key,{"id":event,"day":line.day,"title":title,
		"origin":"확인일","source":source,"text":line.text,"people":[],
		"minor":trade and event=="" and not " · 요청 해결" in line.text and not " · 물품 확보" in line.text})
	if actor!="" and actor not in row.people:
		row.people.append(actor)

func _purchases(s) -> void:
	var shown := {}
	for r in s.guild.records:
		if r.kind in ["market","person"]:
			schedule(r.day,r.day,r.title,"개방",r.report.text if r.kind=="person" else "예상 시세 구입 · 개방 구매 기록에서 확인")
		if r.has("major_id") or (r.kind=="person" and r.report.activity.is_empty()) or r.kind=="market":
			continue
		if r.kind=="person":
			var a: Dictionary = r.report.activity
			if not shown.has(a.key):
				schedule(a.first,a.last,a.title,"개방",s.profiles[r.target].name+" · 확인된 활동")
				shown[a.key] = true
			continue
		if rumors.has(r.target):
			rumors[r.target].status = "개방 확인 · "+r.status
		# A paid schedule replaces duplicate public headlines, retaining the actual text.
		var until: int = r.last
		if r.has("cancelled"):
			until = r.cancelled
		for day in range(mini(r.first,until),mini(duration,until)+1):
			var rows: Array = days.get_or_add(day,[])
			var caption := "제%d~%d일 · %s"%[r.first,r.last,r.status]
			for row in rows.duplicate():
				if row.get("id")==r.target and row.source in ["진행 중","종료","취소"]:
					caption += " · "+row.text
					rows.erase(row)
			rows.append({"title":r.title,"text":caption+"\n"+r.text,"origin":"개방",
				"people":[],"first":r.first,"last":until})
