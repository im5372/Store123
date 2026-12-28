extends RefCounted
## Preparation and provenance only. Interactions owns duration, costs and rolls.
var plans := {}
var supplied := {}

func receive(s,record: Dictionary) -> void:
	var item: String = record.given
	if not supplied.has(item):
		supplied[item] = []
	supplied[item].append({"day":s.day,"by":"점주","method":record.action,"item":item})

func consume(item: String,amount: int) -> Array:
	var used := []
	var lots: Array = supplied.get(item,[])
	for n in range(mini(amount,lots.size())):
		used.append(lots.pop_front())
	return used

func _state(s,c: Dictionary,state: String) -> void:
	if c.state != state:
		c.state = state
		c.steps.append({"day":s.day,"state":state})

func _plan(s,target: Dictionary,old: bool) -> Dictionary:
	var slot: String = "old" if old else target.id
	if plans.has(slot):
		return plans[slot]
	var options := {}
	if old:
		var medicine: Dictionary = s.activities.rules.events.heal.medicine
		for item in medicine:
			options[item] = int(medicine[item][0])
	else:
		options = s.activities.joint.rules.medicine[target.injury].duplicate()
	var id := "care-%s-%d-%d" % [slot,s.day,s.story.chains.size()]
	var c := {"id":id,"slot":slot,"cause":"옛 부상" if old else target.injury,
		"participants":["hwa",target.id],"target":target.id,"created":s.day,
		"deadline":int(s.config.invasion_day)-1 if old or target.hurt_until < 0 else mini(int(s.config.invasion_day)-1,target.hurt_until),
		"state":"","steps":[],"options":options,"support":[],"request":{},
		"start":0,"end":0,"result":"","messages":[]}
	plans[slot] = c
	s.story.chains[id] = c
	_state(s,c,"약속")
	return c

func _close_request(s,c: Dictionary,state: String) -> void:
	var r: Dictionary = c.request
	if r.is_empty():
		return
	r.state = state
	s.people.hwa.requests.erase(r)
	if c.slot != "old":
		s.people[c.target].care_request = {}

func _cancel(s,c: Dictionary,reason: String) -> void:
	_close_request(s,c,"취소")
	c.result = reason
	_state(s,c,"취소")
	plans.erase(c.slot)
	if c.get("disclosed",false):
		s.journal._log(s.journal.entries.hwa,s.day,"취소",reason,c.id)
		s.journal._request(s,s.journal.entries.hwa,s.people.hwa)

func _prepare(s,c: Dictionary) -> void:
	var h: Dictionary = s.people.hwa
	if c.state == "활동 진행 중":
		return
	var missing: Dictionary = s._missing(c,h.stock)
	if missing.is_empty():
		if not c.request.is_empty():
			c.request.state = "물품 확보"
			h.requests.erase(c.request)
		_state(s,c,"준비 완료")
		return
	_state(s,c,"물품 준비 중")
	if not c.request.is_empty() and h.requests.has(c.request):
		s.story.progress(s,h,c.request)
		return
	var old: bool = c.slot == "old"
	var r := {"kind":"old_care" if old else "patient","options":c.options,
		"line":s.story.words.facts.patient,"patient":c.target,"event":c.id}
	s.story.register(s,h,r)
	c.request = r
	if not old:
		s.people[c.target].care_request = r
		h.requests.push_front(r)
	else:
		h.requests.append(r)

func sync(s) -> void:
	var h: Dictionary = s.people.hwa
	for c in plans.values():
		var p: Dictionary = s.people[c.target]
		if c.state == "활동 진행 중":
			continue
		if not h.alive or not p.alive:
			_cancel(s,c,"치료에 참여할 수 없어 약재 요청을 거뒀다.")
		elif c.slot == "old" and (not p.injured or p.activity.get("id") == "heal"):
			_cancel(s,c,"환자가 스스로 치료해 공동 치료 계획을 접었다." if not p.injured else "자가 치료를 시작해 의원의 준비 요청을 거뒀다.")
		elif c.slot != "old" and p.has("aid") and p.hurt_until==s.day:
			_cancel(s,c,"지원받은 약으로 오늘 휴양을 마칠 수 있어 치료 요청을 거뒀다.")
		elif c.slot != "old" and p.injury == "":
			_cancel(s,c,"환자가 회복해 더 이상 약재가 필요하지 않다.")
			if not c.request.is_empty():
				c.request.state = "해결"
		elif s.day > c.deadline:
			_cancel(s,c,"치료 준비 기한이 지났다.")
	if not h.alive or s.day >= s.config.invasion_day:
		return
	for id in s.people:
		if id=="hwa":
			continue
		var patient: Dictionary = s.people[id]
		if not patient.alive:
			continue
		if patient.injury != "" and not (patient.has("aid") and patient.hurt_until==s.day):
			_prepare(s,_plan(s,patient,false))
		if id == "jang" and patient.injured and patient.activity.get("id") != "heal":
			_prepare(s,_plan(s,patient,true))

func begin(s,event: Dictionary) -> void:
	var c := _plan(s,s.people[event.target],event.id == "old_care")
	event.key = c.id
	c.start = event.start
	c.end = event.end
	c.cost = event.cost.duplicate()
	for item in c.cost:
		c.support.append_array(consume(item,c.cost[item]))
	_close_request(s,c,"물품 확보")
	_state(s,c,"활동 진행 중")

func finish(s,event: Dictionary,ok: bool) -> void:
	var c: Dictionary = s.story.chains[event.key]
	c.result = event.result
	_state(s,c,event.result)
	_close_request(s,c,"해결" if ok else "종료")
	plans.erase(c.slot)
	var data := {"event":event.condition+" 치료","target":event.target,"old":c.slot=="old","items":c.cost,"result":event.result}
	s.story.notify("hwa",c.id,"care_ok" if ok else "care_fail",data,c.id)
	if ok and not c.support.is_empty():
		var lot: Dictionary = c.support.front()
		var thanks := {"item":s.catalog[lot.item].name,"items":c.cost,"target":c.target,
			"source":s.story.words.sources.medicine[lot.method]}
		s.story.notify("hwa",c.id+"thanks","medicine_thanks",thanks,c.id)
	if c.slot == "old":
		s.story.notify("jang",c.id,"doctor_ok" if ok else "old_fail",{"target":"hwa","result":event.result},c.id)
	elif event.target == "baek":
		s.story.notify("baek",c.id,"care_ok" if ok else "care_fail",{"target":"hwa","result":event.result},c.id)
	else:
		s.story.notify(event.target,c.id,"care_ok" if ok else "care_fail",{"event":"부상 치료","target":"hwa"},c.id)
