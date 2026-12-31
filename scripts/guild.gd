extends RefCounted
## Active journey only. Receipts contain disclosed snapshots, never live NPC dictionaries.
const Route = preload("res://scripts/route_data.gd")
var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/guild.json"))
var records := []
var offers := []
var offer_day := 0

func product(id: String) -> Dictionary:
	if id.begins_with("major/"):
		return {"kind":"world","teaser":"다가올 주요 사건의 일정과 내막을 알려 드립니다."}
	return rules.events.get(id,{})

func available(s,id: String) -> bool:
	if id.begins_with("major/"):
		var e: Dictionary = s.world.major.records.get(id.trim_prefix("major/"),{})
		return not e.is_empty() and e.sale and not e.public and e.status=="예정" and e.day>s.day and e.conditions.is_empty() and e.exclude.is_empty() and (e.world_event=="" or not s.world.events.has(e.world_event))
	var event: Dictionary = s.world.events.get(id,{})
	return not event.is_empty() and not event.resolved and event.end>=s.day and event.start<s.config.invasion_day

func refresh(s) -> void:
	if offer_day!=s.day:
		offer_day = s.day
		offers = []
		var pool := []
		for id in rules.events:
			if not available(s,id):
				continue
			if rules.events[id].kind=="rare":
				if posmod(hash([s.rng.seed,"guild",s.day,id]),100)<rules.rare_percent:
					offers.append(id)
			elif latest("world",id).is_empty():
				pool.append(id)
		var stream := RandomNumberGenerator.new()
		stream.seed = hash([s.rng.seed,"guild",s.day])
		for i in mini(pool.size(),int(rules.world_limit)):
			offers.append(pool.pop_at(stream.randi_range(0,pool.size()-1)))
	for id in s.world.major.records:
		var key := "major/"+str(id)
		if available(s,key) and key not in offers:
			offers.append(key)
	for r in records:
		if r.kind=="market":
			for day in r.original:
				if day>s.day:
					var quote: Dictionary = s.world.predict(s,r.target,day)
					if quote!=r.quotes[day]:
						r.changed = true
						r.quotes[day] = quote
			r.status = "만료" if s.day>=r.last else ("전망 변경" if r.changed else "유효")
		elif r.kind=="person":
			if r.day<s.day:
				r.status = "지난 보고"
		elif r.has("major_id"):
			r.status = s.world.major.records.get(r.major_id,{}).get("status","취소")
		else:
			var e: Dictionary = s.world.events.get(r.target,{})
			r.status = e.get("status","취소")
			if r.status=="취소" and not r.has("cancelled"):
				r.cancelled = s.day

func latest(kind: String,id: String) -> Dictionary:
	for i in range(records.size()-1,-1,-1):
		var r: Dictionary = records[i]
		if r.kind==kind and r.target==id:
			return r
	return {}

func horizon(s) -> int:
	return mini(s.day+int(rules.days),int(s.config.invasion_day)-(0 if s.config.invasion_day==15 else 1))

func forecast(id: String,today: int,key: String) -> Dictionary:
	var result := {}
	for r in records:
		if r.kind=="market" and r.target==id:
			for day in r.quotes:
				if day>today:
					result[day] = r.quotes[day][key]
	return result

func _person(s,id: String) -> Dictionary:
	var p: Dictionary = s.people[id]
	var needs: Array[String] = []
	var details: Array[String] = []
	var activity := {}
	var reachable: bool = not s.activities.busy(p,s.day)
	if not p.alive:
		details.append("사망")
	else:
		var wounds: Array[String] = []
		if p.injured:
			wounds.append("오래된 상처")
		if p.injury!="":
			wounds.append(p.injury+(" · 자연 회복 불가" if p.hurt_until<0 else " · 제%d일까지 휴식 예정"%p.hurt_until))
		details.append("부상 없음" if wounds.is_empty() else ", ".join(wounds))
		for request in p.requests:
			if request.get("state","") in ["해결","취소","종료","물품 확보"]:
				continue
			var missing: Dictionary = s._missing(request,p.stock)
			var options: Array[String] = []
			for item in missing:
				options.append("%s ×%d"%[s.catalog[item].name,missing[item]])
			if not options.is_empty():
				needs.append(" 또는 ".join(options))
		if not p.activity.is_empty():
			var a: Dictionary = p.activity
			var title: String = s.activities.rules.events.get(a.id,{}).get("title",
				{"mentor":"무공 지도","tournament":"무림대회","care":"환자 치료","old_care":"옛 부상 치료"}.get(a.id,"활동"))
			activity = {"first":a.start,"last":a.end,"title":title,"key":a.get("key",id+str(a.start))}
			details.append("%s · 제%d~%d일"%[title,a.start,a.end])
		var chain: Dictionary = s.story.chain
		if id in chain.get("participants",[]):
			details.append("무공 지도 약속 · "+chain.state)
		for plan in s.story.care.plans.values():
			if id in ["hwa",plan.target]:
				details.append("치료 의뢰 · "+plan.state)
		details.append("필요 물품  "+("없음" if needs.is_empty() else ", ".join(needs)))
	details.append("연락 가능" if reachable else "연락 불가")
	return {"text":"\n".join(details),"contactable":reachable,"activity":activity,
		"status":details[0],"need":", ".join(needs) if needs.size() else "없음"}

func purchased(s,kind: String,id: String) -> Dictionary:
	var r := latest(kind,id)
	if r.is_empty():
		return {}
	if kind=="person":
		var report := _person(s,id)
		if r.report!=report:
			for previous in records:
				if previous.kind==kind and previous.target==id and previous.day==s.day and previous.report==report:
					return previous
			return {}
	if kind=="market" and r.last<horizon(s):
		return {}
	return r

func buy(s,kind: String,id: String) -> Dictionary:
	if s.invasion_reached() or not s.defense.result.is_empty() or not rules.prices.has(kind):
		return {}
	var cost := int(rules.prices[kind])
	if s.silver<cost:
		return {}
	match kind:
		"person":
			if not s.people.has(id):
				return {}
		"market":
			if not s.catalog.has(id) or horizon(s)<=s.day:
				return {}
		_:
			if s.day!=offer_day or id not in offers or product(id).get("kind")!=kind or not available(s,id):
				return {}
	if not purchased(s,kind,id).is_empty():
		return {}
	var r := {"id":"guild-%d-%d"%[s.day,records.size()],"kind":kind,"target":id,
		"day":s.day,"cost":cost,"source":"개방","status":"확인","first":s.day,"last":s.day}
	if kind=="person":
		r.report = _person(s,id)
		r.position = s.journal.entries.get(id,{}).get("lines",[]).size()
		r.title = s.profiles[id].name+"의 근황"
		r.scope = ["강호열전"]
		if not r.report.activity.is_empty():
			r.scope.append("다가오는 일정")
			r.last = r.report.activity.last
	elif kind=="market":
		r.title = s.catalog[id].name+" 시세 전망"
		r.first = s.day+1
		r.last = horizon(s)
		r.original = {}
		for day in range(r.first,r.last+1):
			r.original[day] = s.world.predict(s,id,day)
		r.quotes = r.original.duplicate(true)
		r.changed = false
		r.status = "유효"
		r.scope = ["개방"]
	elif id.begins_with("major/"):
		r.major_id = id.trim_prefix("major/")
		var event: Dictionary = s.world.major.records[r.major_id]
		s.world.major.reveal(r.major_id)
		event.revealed = s.day
		r.title = event.title
		r.scope = ["다가오는 일정"]
		r.first = event.day
		r.last = event.last
		r.status = event.status
		r.text = event.description
	else:
		var e: Dictionary = s.world.events[id]
		r.title = Route.TITLES[id]
		r.scope = ["다가오는 일정"]
		r.first = e.start
		r.last = e.end
		r.status = e.status
		var people: Array[String] = []
		var items: Array[String] = []
		for actor in e.people:
			people.append(s.profiles[actor].name)
		for item in e.items:
			items.append(s.catalog[item].name)
		r.text = rules.events[id].effect+"\n관련 인물  "+", ".join(people)+"\n관련 물품  "+", ".join(items)
		if kind=="rare":
			r.text += "\n구매 당시 안내 · "+("백년영초 1개 특별 입고 예정" if e.start>s.day else "백년영초 특별 입고 · 구매 시점 재고 %d개"%s.supplier_quantity("century_herb"))
	s.silver -= cost
	records.append(r)
	s.notebook.record(s,"intel",id if kind=="person" else "",id if kind=="market" else "")
	s.Chronicle.postscript(s)
	return r

func describe(r: Dictionary) -> String:
	var text := "%s   ·   제%d일 확인\n"%[r.title,r.day]
	if r.kind=="person":
		return text+r.report.text
	if r.kind!="market":
		return text+"제%d~%d일  ·  %s\n%s"%[r.first,r.last,r.status,r.text]
	text += "매입가  /  상인 판매가  /  인물 판매가  (은자)"
	for day in r.quotes:
		var q: Dictionary = r.quotes[day]
		text += "\n제%d일     %d  /  %d  /  %d"%[day,q.buy,q.merchant,q.visitor]
	if r.changed:
		text += "\n구매 후 전망이 변경됐습니다. 구매 당시 예상가"
		for day in r.original:
			var old: Dictionary = r.original[day]
			if old!=r.quotes[day]:
				text += "\n제%d일     %d  /  %d  /  %d"%[day,old.buy,old.merchant,old.visitor]
	return text
