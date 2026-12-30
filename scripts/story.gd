extends RefCounted

const BOOK := "basic_sword_manual"
var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogues.json"))
var rng := RandomNumberGenerator.new()
var episodes := {}
var special := preload("res://scripts/visit_stories.gd").new()
var chain := {}
var chains := {}
var spoken := []
var requests := []
var delivered := {}
var inbox := {}
var last_choice := {}

func _init() -> void:
	for rule in words.rules.values():
		if not rule.has("tiers"):
			rule.tiers = words.default_tiers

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

# Optional work requests follow the first meeting; story and patient requests stay ahead.
func prepare_work(s) -> void:
	for p in s.people.values():
		for prior in p.requests.duplicate():
			if prior.has("work") and s.day>prior.get("through",s.config.invasion_day):
				prior.state = "종료"
				p.requests.erase(prior)
		if p.visits.is_empty() or s.activities.busy(p,s.day):
			continue
		var goals: Dictionary = s.profiles[p.id].get("work",{})
		for item in goals:
			var goal: Dictionary = goals[item]
			if p.stock.get(item,0)>0 or requests.any(func(r):return r.owner==p.id and r.get("work")==item):
				continue
			if goal.has("weapon") and s.economy.equipment(p).weapon=="":
				continue
			var through: int = s.config.invasion_day-1
			if goal.has("activity"):
				var spec: Dictionary = s.activities.rules.events[goal.activity]
				through = mini(int(spec.window[1]),int(s.config.invasion_day-spec.duration))
				if s.day<spec.window[0] or s.day>through:
					continue
			if goal.has("after") and not p.history.any(func(e):return e.id==goal.after):
				continue
			if p.requests.any(func(r):return r.options.has(item)):
				continue
			var request := {"options":{item:1},"line":goal.line,"work":item,"through":through}
			register(s,p,request)
			p.requests.append(request)
			break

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

# The result and its wording are fixed when the activity ends. A later trade
# cannot retroactively turn a visitor's own equipment into a shop contribution.
func activity_news(s,p: Dictionary,activity: Dictionary,ok: bool,result: String) -> void:
	var key := "%d-%s" % [activity.start,activity.id]
	var kind := str(activity.id) + ("_ok" if ok else "_fail")
	var data := {"result":result,"activity":activity.id}
	match activity.id:
		"heal":
			kind = "old_ok" if ok else "old_fail"
		"saber":
			var method := "own"
			# A retained saber is attributable only when there is a single blade.
			if not activity.has("supporters") and p.stock.get("saber",0) == 1:
				for visit in p.visits:
					if visit.day > activity.start:
						break
					for trade in visit.trades:
						if trade.given == "saber":
							method = trade.action
			for source in activity.get("supporters",[]):
				if source.item in ["saber","steel_saber"]:
					method = source.method
			data.blade = words.sources.blade[method]
			if activity.get("used",{}).has("steel_saber"):
				data.blade = data.blade.replace("장도","강철도")
		"gather","harvest":
			if ok:
				data.item = s.catalog[activity.loot].name
		"reunion":
			if ok and activity.get("loot","") == "century_herb":
				kind = "reunion_herb"
	var used: Dictionary = activity.get("used",{})
	if used.has("basic_saber_manual"):
		data.prelude = "기초도법 비급에 나온 자세부터 다시 짚어 봤소. "
	elif used.has("herbal_book"):
		data.prelude = "본초록을 펴 놓고 처방을 살폈어요. "
	elif used.has("herb_basket"):
		data.prelude = "바구니에 약초를 더 담아 왔어요! "
	elif used.has("herb_hoe"):
		data.prelude = "호미로 뿌리 주변을 살살 파 봤어요. "
	if activity.has("protected"):
		kind = "protected"
	notify(p.id,key,kind,data,key)

func _stage(s,state: String,fact := "",reason := "") -> void:
	chain.state = state
	chain.reason = reason
	chain.steps.append({"day":s.day,"state":state,"reason":reason})
	for id in chain.participants:
		inbox[id] = inbox[id].filter(func(n): return n.event != chain.id)
		if fact != "" and not (id == "jang" and fact == "waiting"):
			var personal := reason.replace(s.profiles[id].name+"의", "제" if id == "baek" else "내")
			notify(id,chain.id + state,fact,{"reason":personal},chain.id,true)

func lesson_notice(s,state: String,reason: String) -> void:
	if chain.state == state and chain.reason == reason:
		return
	var kind: String = {"연기":"delay","취소":"cancelled","기한 초과":"expired"}.get(state,"")
	_stage(s,state,kind,reason)
	var known: Dictionary = s.journal.entries
	var teacher := "장무진" if known.has("jang") else "한 무인"
	var student := "백운" if known.has("baek") else "제자"
	var outcome: String = {"연기":"연기됐다","취소":"취소됐다","기한 초과":"준비 기한을 넘겼다","항전 시점 미완료":"항전 전까지 끝나지 못했다"}[state]
	var text := "%s %s과 %s의 무공 지도가 %s." % [reason,teacher,student,outcome]
	s.activities.shared(s,chain.id,state,text,chain.participants)

func promise(s) -> void:
	var j: Dictionary = s.people.jang
	var contest: Dictionary = s.activities.tournament
	chain = {"id":"mentor-%d" % s.day,"cause":"후학 양성","participants":["jang","baek"],
		"contest":contest.get("result",""),"steps":[],"support":{},"deadline":int(s.activities.joint.rules.mentor.window[1]),
		"item":BOOK,"quantity":1,"start":0,"end":0,"result":"","messages":[]}
	chains[chain.id] = chain
	j.promise = chain.id
	chain.needs_book = j.stock.get(BOOK,0) == 0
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
	chain.needs_book = false
	chain.support = {"by":"점주","to":"jang","item":BOOK,"method":record.action,"day":s.day}
	_stage(s,"준비 완료","ready")

func cancel(s,expired: bool,reason: String) -> void:
	var j: Dictionary = s.people.jang
	for r in j.requests.duplicate():
		if r.get("event","") == chain.id:
			r.state = "취소"
			j.requests.erase(r)
	resolve(j,"mentor","취소")
	chain.result = "기한 초과" if expired else "취소"
	lesson_notice(s,chain.result,reason)
	if s.journal.entries.has("jang"):
		s.journal._request(s,s.journal.entries.jang,j)

func started(s,plan: Dictionary) -> void:
	var j: Dictionary = s.people.jang
	var lots: Array = j.sources.get(BOOK,[])
	if not lots.is_empty() and j.stock[BOOK] == lots.size():
		chain.support = {"by":"점주","to":"jang","item":BOOK,"method":lots.front().method,"day":lots.front().day}
	else:
		chain.support = {}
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
		notify("baek",chain.id+"thanks","thanks",{"source":words.sources.manual[chain.support.method]},chain.id)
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
	return chain.get("state","") in ["물품 준비 중","연기"] and chain.get("needs_book",false)

func purposes(s,p: Dictionary) -> Array:
	var result := []
	if s.tier(p.favor) > 0:
		notify(p.id,"personal","personal",{})
	if p.visits.is_empty():
		result.append("첫 만남")
	if p.has("aid_thanks"):
		result.append("감사 인사")
	if not p.requests.is_empty() and not s._missing(p.requests[0],p.stock).is_empty():
		result.append("필요 물품 확보")
		var kind: String = p.requests[0].get("kind","")
		if kind == "patient" or (p.id == "baek" and s.activities.broken_day > 0 and s.day < s.activities.contest_day):
			result.append("긴급 요청")
		elif kind in ["mentor","old_care"] or (p.id == "baek" and s.day < s.activities.contest_day):
			result.append("사건 준비")
		if not s.offer_for(p,{}).is_empty():
			result.append("물품 교환")
	if p.path=="gathering" and not s.offer_for(p,{}).is_empty() and "물품 교환" not in result:
		result.append("물품 교환")
	if s.economy.wants_upgrade(s,p):
		result.append("장비 개선")
		if "물품 교환" not in result and not s.economy.upgrade_offer(s,p,{}).is_empty():
			result.append("물품 교환")
	for note in inbox[p.id]:
		if note.kind == "reward" and not _can_reward(s,p):
			continue
		if note.kind == "personal" and s.tier(p.favor) == 0:
			continue
		var label: String = {"info":"정보 전달","thanks":"감사 인사","reward":"보답","medicine_thanks":"감사 인사","personal":"정보 전달"}.get(note.kind,"근황 전달")
		if s.world.events.has(note.event):
			label = "정보 전달"
		if label not in result:
			result.append(label)
	return result

func _say(s,kind: String,values: Dictionary, greet := true) -> String:
	var p: Dictionary = s.current
	var lines: Dictionary = words[p.id]
	var tone: int = s.tier(p.favor)
	var spec: Dictionary = words.rules[kind]
	if words.relations[tone].name not in spec.tiers:
		return ""
	var choices: Array = lines[kind]
	var index := rng.randi_range(0,choices.size()-1)
	var key: String = p.id + "." + kind
	if choices.size() > 1 and index == last_choice.get(key,-1):
		index = (index + 1) % choices.size()
	last_choice[key] = index
	var message: String = (lines.tone[tone] if greet else "") + values.get("prelude","") + choices[index].format(values)
	spoken.append({"id":"%s.%s.%d" % [p.id,kind,index],"actor":p.id,"day":s.day,
		"purpose":spec.purpose,"tier":s.relationship(),"conditions":spec.tiers,
		"priority":spec.priority,"once":spec.once,"journal":spec.journal,
		"text":message,"values":values.duplicate(true),"delivered":true})
	return message

func _record(s,entry: Dictionary,key := "",related := "",items := {},result := "") -> void:
	var line: Dictionary = spoken.back()
	line.merge({"event":key,"related":related,"items":items,"result":result})
	if line.journal:
		s.journal._log(entry,s.day,"대화",line.text,key)
		entry.lines.back().dialogue = line.id

func _kind(s,n: Dictionary) -> String:
	var actor: String = s.current.id
	if n.event == chain.get("id","-"):
		if n.kind in ["success","failure"]:
			return "lesson_" + n.kind
		if waiting() and actor == "baek" and n.kind == "waiting":
			return "promise"
	var target: String = n.data.get("target","")
	if s.journal.entries.has(target):
		if n.kind == "care_ok" and actor == "hwa":
			if target == "jang" and n.data.get("old",false):
				return "named_old_ok"
			if target == "baek":
				return "named_baek_ok"
		if n.kind == "doctor_ok":
			return "named_doctor"
	return n.kind

func _priority(s,n: Dictionary) -> int:
	if s.world.events.has(n.event):
		return s.world.events[n.event].priority
	var score: int = words.rules[_kind(s,n)].priority
	if n.event == chain.get("id","-") and n.kind != "growth":
		score += 5
	return score

func speak(s) -> void:
	var p: Dictionary = s.current
	var visit: Dictionary = s.visit
	var lines: Array[String] = []
	var entry: Dictionary = s.journal.entries[p.id]
	inbox[p.id].sort_custom(func(a,b): return _priority(s,a) > _priority(s,b))
	var feature: Dictionary = visit.get("feature",{})
	visit.erase("feature")
	if not feature.is_empty():
		for note in inbox[p.id]:
			if note.key==feature.key:
				inbox[p.id].erase(note)
				inbox[p.id].push_front(note)
				break
	var limit := 2 if s.needs().is_empty() else 1
	if p.visits.size() == 1:
		lines.append(_say(s,"first",{"name":entry.name}))
		_record(s,entry)
	if not feature.is_empty():
		limit = maxi(limit,lines.size()+1)
	var last := ""
	var last_event := ""
	for note in inbox[p.id].duplicate():
		if s.relationship() not in words.rules[_kind(s,note)].tiers:
			continue
		var combine: bool = note.kind == "reward" and last == "thanks"
		if note.kind == "medicine_thanks" and last == "care_ok" and note.event == last_event:
			combine = true
		if note.kind == "thanks" and last in ["success","failure"] and lines.size() >= limit and note.event == last_event:
			combine = true
		if note.kind=="field_report" and visit.has("scene"):
			continue
		if lines.size() >= limit and not combine:
			break
		if note.kind == "reward":
			if not _can_reward(s,p):
				continue
			p.stock.hemostatic_powder -= 1
			if not p.sources.get("hemostatic_powder",[]).is_empty():
				p.sources.hemostatic_powder.pop_front()
				care.consume("hemostatic_powder",1)
			s._receive_units("hemostatic_powder",1)
			s.inventory.hemostatic_powder = int(s.inventory.get("hemostatic_powder",0)) + 1
			s.notebook.record(s,"acquire","","hemostatic_powder")
			visit.received.hemostatic_powder = 1
		inbox[p.id].erase(note)
		var kind := _kind(s,note)
		var values: Dictionary = note.data.duplicate()
		if note.event == chain.get("id","-"):
			values.teacher = "장무진 선배님" if s.journal.entries.has("jang") else "선배님"
			values.student = "백운" if s.journal.entries.has("baek") else "제자"
		if kind in ["study_ok","study_fail"]:
			values.material = ""
			if feature.get("key")==note.key:
				var herb: String = feature.event.used.keys().front()
				values.material = "이번엔 %s 한 첩을 달여 보았어요. "%s.catalog[herb].name
		var message: String = _say(s,kind,values,lines.is_empty())
		if kind=="field_report":
			var event: Dictionary = s.world.major.records[note.event]
			event.get_or_add("heard",{})[p.id] = s.day
			var key: String = note.event+"-"+p.id
			episodes[key] = {"id":key,"title":event.title,"major":note.event,"actor":p.id,"day":s.day,"text":message,"status":"완료","event":note.event,"inline":true}
			if not visit.has("scene"):
				visit.scene = key
				visit.options = []
		if not feature.is_empty() and note.key==feature.key:
			special.feature(s,feature,message)
		delivered[p.id + note.key] = s.day
		if combine:
			lines[-1] += " " + message
		else:
			lines.append(message)
		last = note.kind
		last_event = note.event
		var related: String = note.data.get("target","")
		if not related.is_empty() and not s.journal.entries.has(related):
			related = ""
		_record(s,entry,note.get("link",note.event),related,note.data.get("items",{}),note.data.get("result",note.kind))
		if s.world.events.has(note.event):
			var e: Dictionary = s.world.events[note.event]
			spoken.back().items = e.items
			spoken.back().priority = e.priority
			s.world.heard(s,note.event,entry.lines.back())
		elif chains.has(note.event) and note.event != chain.get("id",""):
			chains[note.event].messages.append({"speaker":p.id,"day":s.day,"key":note.key})
		if not chain.is_empty() and note.event == chain.id:
			chain.messages.append({"speaker":p.id,"day":s.day,"key":note.key})
			if note.kind == "thanks":
				chain.thanked = true
			if note.kind in ["success","failure","thanks","reward"]:
				chain.steps.append({"day":s.day,"state":"후속 전달","type":note.kind})
	if lines.size()<limit and p.has("aid_thanks"):
		p.erase("aid_thanks")
		s.delivery.acknowledge(p.id)
		lines.append(s.activities.joint.rules.aid.thanks[p.id])
		s.journal._log(entry,s.day,"대화",lines.back())
	elif lines.size()<limit and s.delivery.acknowledge(p.id):
		lines.append(s.delivery.rules.thanks[p.id])
		s.journal._log(entry,s.day,"대화",lines.back())
	if "장비 개선" in visit.purposes and limit == 2 and lines.is_empty():
		lines.append(_say(s,"upgrade",{},lines.is_empty()))
		_record(s,entry)
	elif p.visits.size() == 1 and lines.size() == 1 and limit == 2:
		lines.append(_say(s,"browse",{},false))
		_record(s,entry)
	if "인연 초청" in visit.purposes and lines.is_empty() and s.needs().is_empty():
		lines.append(_say(s,"browse",{}))
		_record(s,entry)
	if p.path=="gathering" and lines.size()<limit and not s.offer_for(p,{}).is_empty():
		var message := "산에서 직접 캔 약재를 가져왔어요. 산행에 쓸 물건과 바꿀 수 있을까요?"
		lines.append(message)
		s.journal._log(entry,s.day,"대화",message)
	visit.lines = lines
	request_line(s)

func request_line(s) -> void:
	var missing: Dictionary = s.needs()
	var content := "" if missing.is_empty() else str(s.current.requests.front().get("uid",missing.keys()))
	if content == s.visit.get("request",""):
		return
	s.visit.request = content
	s.visit.ask = ""
	if content != "":
		var r: Dictionary = s.current.requests.front()
		var kind := "request"
		var related := str(r.get("patient",""))
		match r.get("kind",""):
			"mentor":
				related = "baek"
				kind = "known_manual" if s.journal.entries.has("baek") else "manual"
			"old":
				kind = "old_request"
			"patient":
				kind = "patient"
			"old_care":
				kind = "known_old" if s.journal.entries.has("jang") else "old_request"
		if s.current.id == "baek" and s.day < s.activities.contest_day and s.activities.best_sword(s.current) == "":
			kind = "broken" if s.activities.broken_day > 0 else "prepare"
		if r.has("work"):
			s.visit.ask = r.line
			s.visit.addressed = true
			s.journal._log(s.journal.entries[s.current.id],s.day,"대화",r.line)
			return
		if s.current.id == "hwa" and kind == "request":
			kind = "powder" if missing.has("hemostatic_powder") else "wound"
		s.visit.ask = _say(s,kind,{},s.visit.lines.is_empty() and not s.visit.get("addressed",false))
		if s.current.path=="gathering" and s.current.item_effects.any(func(e):return e.item=="rations" and e.consumed and e.has("finished") and e.method!=""):
			s.visit.ask = "지난번 건량은 산에서 잘 먹었어요. 다음 산행 몫도 구할 수 있을까요?"
			spoken.back().text = s.visit.ask
		s.visit.addressed = true
		_record(s,s.journal.entries[s.current.id],r.get("event",""),related if s.journal.entries.has(related) else "",missing)
		if chains.has(r.get("event","")):
			chains[r.event].disclosed = true

func reaction(s,request: Dictionary) -> void:
	var kind := ""
	if request.get("kind","") == "mentor":
		kind = "ready"
	elif s.current.id in ["baek","hwa"]:
		kind = "secured"
	if kind != "" and s.needs().is_empty() and s.visit.lines.size() < 2:
		if kind == "ready":
			inbox.jang = inbox.jang.filter(func(n): return n.event != chain.id or n.kind != "ready")
		s.visit.lines.append(_say(s,kind,{"student":"백운" if s.journal.entries.has("baek") else "제자"},false))
		_record(s,s.journal.entries[s.current.id],request.get("event",""))

var care := preload("res://scripts/care_chains.gd").new()

func sync_patients(s) -> void:
	care.sync(s)
