extends RefCounted

const BOOK := "basic_sword_manual"
var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogues.json"))
var rng := RandomNumberGenerator.new()
var chain := {}
var requests := []
var delivered := {}
var inbox := {}

func setup(s) -> void:
	rng.seed = hash([s.rng.seed,"story"])
	var j: Dictionary = s.people.jang
	if rng.randi_range(1,100) > s.rules.manual_percent:
		j.stock.erase(BOOK)
		j.stock.rations = 1
	for p in s.people.values():
		inbox[p.id] = []
		p.requests = p.requests.duplicate(true)
		for request in p.requests:
			register(s,p,request)

func register(s,p: Dictionary,r: Dictionary) -> void:
	r.uid = requests.size() + 1
	r.owner = p.id
	if r.get("injured_only",false):
		r.kind = "old"
	r.day = s.day
	requests.append(r)
	progress(s,p,r)

func progress(s,p: Dictionary,r: Dictionary) -> void:
	if s._missing(r,p.stock).is_empty():
		r.state = "물품 확보"
		return
	r.state = "미충족"
	for item in r.options:
		if p.stock.get(item,0) > 0:
			r.state = "일부 충족"

func resolve(p: Dictionary,kind: String,state: String) -> void:
	for r in requests:
		if r.owner == p.id and r.get("kind","") == kind and r.state == "물품 확보":
			r.state = state

func notify(id: String,key: String,kind: String,data: Dictionary,event: String = "",front := false) -> void:
	if kind == "growth":
		inbox[id] = inbox[id].filter(func(n): return n.kind != "growth")
	if delivered.has(id + key):
		return
	for n in inbox[id]:
		if n.key == key:
			return
	var note := {"key":key,"kind":kind,"data":data,"event":event}
	if front:
		inbox[id].push_front(note)
	else:
		inbox[id].append(note)

func _stage(s,state: String,fact := "") -> void:
	chain.state = state
	chain.steps.append({"day":s.day,"state":state})
	for id in chain.participants:
		inbox[id] = inbox[id].filter(func(n): return n.event != chain.id)
		if fact != "" and not (id == "jang" and fact == "waiting"):
			notify(id,chain.id + state,"info",{"news":words.facts[fact]},chain.id,true)

func promise(s) -> void:
	var j: Dictionary = s.people.jang
	var contest: Dictionary = s.activities.tournament
	chain = {"id":"mentor-%d" % s.day,"cause":"후학 양성","participants":["jang","baek"],
		"contest":contest.get("result",""),"steps":[],"support":{},"deadline":int(s.activities.joint.rules.mentor.window[1]),
		"item":BOOK,"quantity":1,"start":0,"end":0,"result":"","messages":[]}
	j.promise = chain.id
	_stage(s,"약속")
	if j.stock.get(BOOK,0) > 0:
		_stage(s,"준비 완료","ready")
	else:
		var r := {"options":{BOOK:1},"event":chain.id,"line":words.facts.manual,"kind":"mentor"}
		register(s,j,r)
		j.requests.push_front(r)
		_stage(s,"물품 준비 중","waiting")
	for id in chain.participants:
		if s.journal.entries.has(id):
			s.journal._log(s.journal.entries[id],s.day,"소식","무공 지도 약속 · " + chain.state,chain.id)
			if id == "baek":
				for line in s.journal.entries[id].lines:
					if line.event == "tournament":
						line.event = chain.id
	for note in inbox.baek:
		if note.event == "tournament":
			note.link = chain.id

func supplied(s,record: Dictionary) -> void:
	chain.support = {"by":"점주","to":"jang","item":BOOK,"method":record.action,"day":s.day}
	_stage(s,"준비 완료","ready")

func cancel(s,expired: bool) -> void:
	var j: Dictionary = s.people.jang
	for r in j.requests.duplicate():
		if r.get("event","") == chain.id:
			r.state = "취소"
			j.requests.erase(r)
	resolve(j,"mentor","취소")
	chain.result = "기한 초과" if expired else "취소"
	_stage(s,chain.result,"expired" if expired else "cancelled")
	for id in chain.participants:
		s.activities._report(s,s.people[id], "무공 지도 " + chain.result,"",chain.id)
	if s.journal.entries.has("jang"):
		s.journal._request(s,s.journal.entries.jang,j)

func started(s,plan: Dictionary) -> void:
	chain.start = plan.start
	chain.end = plan.end
	plan.key = chain.id
	_stage(s,"활동 진행 중")

func finished(s,ok: bool) -> void:
	chain.result = "성공" if ok else "실패"
	_stage(s,chain.result)
	resolve(s.people.jang,"mentor","해결" if ok else "종료")
	for id in chain.participants:
		notify(id,chain.id+"result","success" if ok else "failure",{"event":"무공 지도"},chain.id,true)
	if not chain.support.is_empty():
		notify("baek",chain.id+"thanks","thanks",{"support":words.facts.support},chain.id)
		inbox.baek.insert(1,inbox.baek.pop_back())
		if ok and s.people.baek.stock.get("hemostatic_powder",0) > 0:
			notify("baek",chain.id+"reward","reward",{"item":s.catalog.hemostatic_powder.name},chain.id)
			inbox.baek.insert(2,inbox.baek.pop_back())

func _can_reward(s,p: Dictionary) -> bool:
	if p.stock.get("hemostatic_powder",0) <= 0:
		return false
	var after: Dictionary = s.inventory.duplicate()
	after.hemostatic_powder = int(after.get("hemostatic_powder",0)) + 1
	return s.slots_used(after) <= s.capacity()

func waiting() -> bool:
	return chain.get("state","") == "물품 준비 중"

func purposes(s,p: Dictionary) -> Array:
	var result := []
	if p.visits.is_empty():
		result.append("첫 만남")
	if not p.requests.is_empty() and not s._missing(p.requests[0],p.stock).is_empty():
		result.append("필요 물품 확보")
		if not s.offer_for(p,{}).is_empty():
			result.append("물품 교환")
	for note in inbox[p.id]:
		if note.kind == "reward" and not _can_reward(s,p):
			continue
		var label: String = {"info":"정보 전달","thanks":"감사 인사","reward":"보답"}.get(note.kind,"근황 전달")
		if label not in result:
			result.append(label)
	return result

func _say(s,kind: String,values: Dictionary, greet := true) -> String:
	var p: Dictionary = s.current
	var lines: Dictionary = words[p.id]
	var choices: Array = lines[kind]
	var tone := 0 if p.favor < 40 else (1 if p.favor < 80 else 2)
	return (lines.tone[tone] if greet else "") + choices[rng.randi_range(0,choices.size()-1)].format(values)

func speak(s) -> void:
	var p: Dictionary = s.current
	var visit: Dictionary = s.visit
	var lines: Array[String] = []
	var entry: Dictionary = s.journal.entries[p.id]
	if p.visits.size() == 1:
		lines.append(_say(s,"first",{"name":entry.name}))
		s.journal._log(entry,s.day,"대화",lines.back())
	var limit := 2 if s.needs().is_empty() else 1
	var last := ""
	for note in inbox[p.id].duplicate():
		var combine: bool = note.kind == "reward" and last == "thanks"
		if note.kind == "thanks" and last in ["success","failure"] and limit == 1:
			combine = true
		if lines.size() >= limit and not combine:
			break
		if note.kind == "reward":
			if not _can_reward(s,p):
				continue
			p.stock.hemostatic_powder -= 1
			s.inventory.hemostatic_powder = int(s.inventory.get("hemostatic_powder",0)) + 1
			visit.received.hemostatic_powder = 1
		inbox[p.id].erase(note)
		delivered[p.id + note.key] = s.day
		var kind: String = note.kind
		if p.id == "baek" and note.event == chain.get("id","-") and kind in ["success","failure"]:
			kind = "lesson_" + kind
		var message: String = _say(s,kind,note.data,lines.is_empty())
		if combine:
			lines[-1] += " " + message
		else:
			lines.append(message)
		last = note.kind
		s.journal._log(entry,s.day,"대화",message,note.get("link",note.event))
		if not chain.is_empty() and note.event == chain.id:
			chain.messages.append({"speaker":p.id,"day":s.day,"key":note.key})
			if note.kind == "thanks":
				chain.thanked = true
			if note.kind in ["success","failure","thanks","reward"]:
				chain.steps.append({"day":s.day,"state":"후속 전달","type":note.kind})
	visit.lines = lines
	request_line(s)

func request_line(s) -> void:
	var missing: Dictionary = s.needs()
	var names: Array[String] = []
	for item in missing:
		names.append("%s %d개" % [s.catalog[item].name,missing[item]])
	var content := " 또는 ".join(names)
	if content == s.visit.get("request",""):
		return
	s.visit.request = content
	s.visit.ask = ""
	if content != "":
		var r: Dictionary = s.current.requests.front()
		var kind := "manual" if r.get("kind","") == "mentor" else "request"
		s.visit.ask = _say(s,kind,{"item":content},s.visit.lines.is_empty())
		s.journal._log(s.journal.entries[s.current.id],s.day,"대화",s.visit.ask,r.get("event",""))

# Link a new injury to a real shortage in the doctor's inventory. An existing
# supply request for the same medicine takes precedence over a second reward.
func sync_patients(s) -> void:
	var h: Dictionary = s.people.hwa
	for id in ["baek","jang"]:
		var patient: Dictionary = s.people[id]
		var active: Dictionary = patient.get("care_request",{})
		if not active.is_empty():
			if patient.injury == "" or not patient.alive:
				active.state = "해결" if patient.alive else "취소"
				h.requests.erase(active)
				patient.care_request = {}
				continue
			if active.state == "물품 확보":
				if s._missing(active,h.stock).is_empty() or not patient.activity.is_empty():
					continue
				active.state = "종료"
				patient.care_request = {}
			else:
				progress(s,h,active)
				if active.state == "물품 확보":
					h.requests.erase(active)
				continue
		if not patient.alive or patient.injury == "" or not patient.activity.is_empty():
			continue
		var options: Dictionary = s.activities.joint.rules.medicine[patient.injury]
		var r := {"kind":"patient","options":options,"line":words.facts.patient,"patient":id}
		if s._missing(r,h.stock).is_empty():
			continue
		var duplicate := false
		for existing in h.requests:
			for item in options:
				if existing.options.has(item):
					duplicate = true
		if not duplicate:
			register(s,h,r)
			h.requests.push_front(r)
			patient.care_request = r
