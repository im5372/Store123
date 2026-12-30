extends RefCounted

var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/interactions_test.json"))
var rng := RandomNumberGenerator.new()
var pending := {}
var taught := false

func injure(p: Dictionary, day: int, severity: String = "") -> void:
	if severity == "":
		var weights: Dictionary = rules.injury_weights
		severity = weights.keys()[rng.rand_weighted(PackedFloat32Array(weights.values()))]
	p.erase("aid")
	p.erase("aid_thanks")
	p.injury = severity
	p.injury_source = {"day":day,"activity":p.activity.get("id","")}
	var span = rules.recovery_days[severity]
	p.hurt_until = -1 if span == null else day + rng.randi_range(span[0], span[1])

# One effective dose per injury. The end date is inclusive.
func can_aid(s,p: Dictionary,item: String) -> bool:
	if not p.alive or p.injury=="" or p.has("aid") or p.activity.get("id","")=="care":
		return false
	if p.injury=="위독":
		return item==rules.aid.stabilizer
	return p.hurt_until>=s.day and rules.aid.days.get(p.injury,{}).get(item,0)>0

func aid(s,p: Dictionary,item: String,method: String,receipt := "") -> int:
	if not can_aid(s,p,item):
		return 0
	var spec: Dictionary = rules.aid
	var critical: bool = p.injury=="위독"
	var days: int = spec.days.get(p.injury,{}).get(item,0)
	var name: String = s.profiles[p.id].name
	var drug: String = s.catalog[item].name
	var message := "%s의 위중한 상태가 %s 덕분에 안정됐다. 아직 의원의 치료가 필요하다."%[name,drug]
	p.aid = {"receipt":receipt,"day":s.day,"item":item,"method":method,"before":p.hurt_until,"critical":critical}
	if not critical:
		p.hurt_until = maxi(s.day-1,p.hurt_until-days)
		message = "%s의 상처가 %s 덕분에 빠르게 아물고 있다."%[name,drug]
		var plan: Dictionary = s.story.care.plans.get(p.id,{})
		if not plan.is_empty():
			plan.deadline = mini(plan.deadline,p.hurt_until)
	p.aid.until = p.hurt_until
	var event := {"id":"aid"}
	var entry: Dictionary = s.activities.effects.record(p,item,p.aid,s.day,event,"instant","응급 처치",true)
	entry.recovery = p.aid.duplicate()
	s.activities.effects.finish(p,event,s.day,"위독 안정" if critical else "회복 기간 단축")
	if critical or p.hurt_until>=s.day:
		s.journal.health(s,p,message,"안정 · 치료 필요" if critical else "제%d일까지 휴양"%p.hurt_until)
	if not critical and p.hurt_until<s.day:
		recover(p,s)
	s.story.sync_patients(s)
	return int(spec.critical_favor if critical else spec.favor)

func _level(shop) -> int:
	return shop.activities.rules.paths.medical.ranks.find(shop.people.hwa.rank)

func contribution(shop) -> int:
	var h: Dictionary = shop.people.hwa
	if shop.activities.busy(h, shop.day):
		return 0
	return available_points(h,rules.capacity[_level(shop)])

func available_points(h: Dictionary,capacity: int) -> int:
	return mini(medicine_value(h),capacity)

func medicine_value(h: Dictionary) -> int:
	var points := 0
	for item in rules.points:
		points += int(h.stock.get(item, 0)) * int(rules.points[item])
	return points

func _patient_plan(shop, patient: Dictionary) -> Dictionary:
	var h: Dictionary = shop.people.hwa
	if (patient.has("aid") and patient.hurt_until==shop.day) or not patient.alive or not patient.activity.is_empty() or patient.injury == "":
		return {}
	var options: Dictionary = rules.medicine[patient.injury]
	var level := _level(shop)
	for item in options:
		if h.stock.get(item, 0) < options[item]:
			continue
		var critical: bool = patient.injury == "위독"
		var spec: Dictionary = rules.critical if critical else rules.care
		var rate: int = spec.success[level] if critical else spec.success + spec.bonus[level]
		if critical and patient.get("aid",{}).get("critical",false):
			rate += int(rules.aid.bonus)
		return {"id":"care","cause":patient.get("injury_source",{}).duplicate(),"target":patient.id,"condition":patient.injury,
			"cost":{item:int(options[item])},"success":mini(rate,rules.care.limit),
			"duration":int(spec.duration),"growth":spec.growth}
	return {}

func _old_plan(shop) -> Dictionary:
	var j: Dictionary = shop.people.jang
	if not j.injured or shop.activities.busy(j, shop.day):
		return {}
	var heal: Dictionary = shop.activities.rules.events.heal
	for item in heal.medicine:
		var choice: Array = heal.medicine[item]
		if shop.people.hwa.stock.get(item, 0) >= choice[0]:
			var rate: int = choice[1] + rules.old_wound.bonus[_level(shop)]
			return {"id":"old_care","target":"jang","condition":"옛 부상",
				"cost":{item:int(choice[0])},"success":mini(rate,rules.care.limit),
				"duration":int(heal.duration),"growth":rules.old_wound.growth}
	return {}

func care_plan(shop) -> Dictionary:
	if shop.activities.busy(shop.people.hwa, shop.day):
		return {}
	var best := {}
	var saved := -1
	for id in shop.people:
		if id=="hwa":
			continue
		var patient: Dictionary = shop.people[id]
		var plan := _patient_plan(shop, patient)
		if plan.is_empty():
			continue
		if patient.injury == "위독":
			return plan
		var days: int = patient.hurt_until - (shop.day + plan.duration - 1)
		if days > saved:
			best = plan
			saved = days
	if saved > 0:
		return best
	var old := _old_plan(shop)
	return best if old.is_empty() else old

func mentor_block(shop,active := false) -> Dictionary:
	var ranks: Array = shop.activities.rules.paths.martial.ranks
	var last := mini(int(rules.mentor.window[1]),int(shop.config.invasion_day)-1)
	var block := {}
	for id in ["jang","baek"]:
		var p: Dictionary = shop.people[id]
		var name: String = shop.profiles[id].name if shop.journal.entries.has(id) else ("스승" if id == "jang" else "제자")
		if not p.alive:
			return {"reason":name+"의 사망으로 함께할 수 없어","terminal":true}
		if not p.activity.is_empty() and not (active and is_same(p.activity,pending)):
			var action: String = shop.activities.rules.events.get(p.activity.id,{}).get("title","부상 치료")
			block = {"reason":name+"의 "+action+" 일정이 겹쳐","terminal":p.activity.end >= last}
		elif p.hurt_until == -1 or p.hurt_until >= shop.day:
			var too_late: bool = p.hurt_until >= last or p.hurt_until == -1
			var care := _patient_plan(shop,p)
			var can_treat: bool = not care.is_empty() and not shop.activities.busy(shop.people.hwa,shop.day) and shop.day + care.duration <= last
			block = {"reason":name+"의 "+p.injury+" 치료가 필요해","terminal":too_late and not can_treat and p.hurt_until != -1}
		if block.get("terminal",false):
			return block
	if ranks.find(shop.people.jang.rank) <= ranks.find(shop.people.baek.rank):
		return {"reason":"스승의 경지가 제자보다 높지 않아","terminal":true}
	return block

func _mentor_plan(shop) -> Dictionary:
	var spec: Dictionary = rules.mentor
	if taught or shop.day < spec.window[0] or shop.day > spec.window[1] or not mentor_block(shop).is_empty():
		return {}
	var j: Dictionary = shop.people.jang
	var penalty := int(shop.activities.rules.old_wound_penalty) if j.injured else 0
	return {"id":"mentor","target":"baek","cost":{},"success":spec.success - penalty,
		"duration":int(spec.duration),"growth":spec.growth}

func _start(shop) -> void:
	var plan := care_plan(shop)
	if plan.is_empty() or rng.randi_range(1,100) > rules.care.chance:
		plan = _mentor_plan(shop)
		if plan.is_empty():
			return
		if shop.story.chain.is_empty():
			if rng.randi_range(1,100) > rules.mentor.chance:
				return
			shop.story.promise(shop)
		if shop.story.chain.state == "연기":
			if shop.story.waiting():
				shop.story._stage(shop,"물품 준비 중","waiting")
			else:
				shop.story._stage(shop,"준비 완료","ready")
		if shop.story.chain.state != "준비 완료" or shop.people.jang.stock.get(shop.story.BOOK,0) < 1:
			return
	var mentor: bool = plan.id == "mentor"
	if mentor:
		taught = true
	plan.actor = "jang" if mentor else "hwa"
	plan.start = shop.day
	plan.end = shop.day + plan.duration - 1
	plan.key = "%d-%s" % [shop.day, plan.id]
	if mentor:
		shop.story.started(shop,plan)
	else:
		shop.story.care.begin(shop,plan)
	shop.activities.use_items(shop.people[plan.actor],plan,{"basic_sword_manual":1} if mentor else plan.cost)
	pending = plan
	shop.people[plan.actor].activity = plan
	shop.people[plan.target].activity = plan

# All current pairs overlap, so at most one joint event can be active.
# Return the reserved IDs even on completion to prevent another action tonight.
func process_day(shop) -> Array:
	if pending.is_empty():
		_start(shop)
	var story = shop.story
	var chain: Dictionary = story.chain
	if pending.get("id") == "mentor":
		var reason: String = mentor_block(shop,true).get("reason","")
		if shop.people.jang.stock.get(story.BOOK,0) < 1:
			reason = "지도에 필요한 기초검법 비급이 없어"
		if reason != "":
			var interrupted := [pending.actor,pending.target]
			story.cancel(shop,false,reason)
			pending.result = "취소 · " + reason
			shop.activities.effects.finish(shop.people[pending.actor],pending,shop.day,pending.result)
			for id in interrupted:
				var person: Dictionary = shop.people[id]
				if is_same(person.activity,pending):
					person.activity = {}
				person.history.append(pending)
			pending = {}
			return interrupted
	if chain.get("state","") in ["물품 준비 중","준비 완료","연기"]:
		var block := mentor_block(shop)
		if not story.waiting() and shop.people.jang.stock.get(story.BOOK,0) < 1:
			story.cancel(shop,false,"지도에 필요한 기초검법 비급이 없어")
		elif block.get("terminal",false):
			story.cancel(shop,false,block.reason)
		elif shop.day >= chain.deadline:
			story.cancel(shop,true,block.get("reason","기초검법 비급을 구하지 못해"))
		elif not block.is_empty():
			story.lesson_notice(shop,"연기",block.reason)
	if chain.get("state","") == "활동 진행 중" and shop.day == shop.config.invasion_day-1 and chain.end > shop.day:
		chain.result = "항전 시점 미완료"
		story.lesson_notice(shop,chain.result,"제%d일까지 수련해야 하지만 항전 전까지 남은 기간이 부족해" % chain.end)
	if pending.is_empty():
		if chain.get("state","") == "물품 준비 중" and not chain.get("asked",false):
			return shop.story.chain.participants.duplicate()
		return []
	var reserved := [pending.actor, pending.target]
	if pending.end <= shop.day:
		_finish(shop)
	return reserved

func recover(patient: Dictionary,shop = null) -> void:
	if shop!=null and patient.get("injury_source",{}).get("activity")=="bandits":
		var incident: Dictionary = shop.world.major.records.get("bandits",{})
		if incident.has("facts"):
			incident.facts.append({"actor":patient.id,"day":shop.day,"activity":"recovery","result":"회복",
				"known":shop.journal.entries.has(patient.id),"support":patient.get("aid",{}).duplicate()})
	if patient.has("aid") and shop!=null:
		var name: String = shop.profiles[patient.id].name
		var drug: String = shop.catalog[patient.aid.item].name
		shop.journal.health(shop,patient,"%s의 상처가 아물었다. %s 지원 덕에 다시 활동할 수 있게 됐다."%[name,drug],"회복")
		patient.aid_thanks = patient.aid.item
	patient.erase("aid")
	patient.erase("injury_source")
	patient.injury = ""
	patient.hurt_until = 0

func _finish(shop) -> void:
	var event := pending
	pending = {}
	var actor: Dictionary = shop.people[event.actor]
	var target: Dictionary = shop.people[event.target]
	var mentor: bool = event.id == "mentor"
	var ok: bool = rng.randi_range(1,100) <= event.success
	event.result = "성공" if ok else "실패"
	var status := ""
	if event.id == "care":
		if ok or target.hurt_until == shop.day:
			recover(target,shop)
			status = "회복"
	elif event.id == "old_care" and ok:
		target.injured = false
		shop.story.resolve(target,"old","해결")
		status = "옛 부상 회복"
	for person in [actor,target]:
		person.activity = {}
		person.history.append(event)
	var names: Dictionary = shop.profiles
	var known: Dictionary = shop.journal.entries
	var who: String = names[actor.id].name if known.has(actor.id) else ("한 무인" if mentor else "한 의원")
	var whom: String = names[target.id].name if known.has(target.id) else ("한 후학" if mentor else "환자")
	var engine = shop.activities
	var message: String
	if mentor:
		message = "%s의 무공 지도 덕에 %s이 검법 수련을 마쳤다." % [who,whom] if ok else "%s의 무공 지도에도 %s의 수련은 뜻대로 되지 않았다." % [who,whom]
	else:
		var wound: String = "오래된 상처" if event.id == "old_care" else event.condition
		message = "%s이 %s의 %s 치료에 성공했다." % [who,whom,wound] if ok else "%s이 %s의 %s 치료를 시도했으나 회복에는 실패했다." % [who,whom,wound]
		if not ok and status != "":
			message += " 이후 자연 회복했다."
	engine.shared(shop,event.key,event.result,message,[actor.id,target.id],status)
	if mentor:
		shop.story.finished(shop,ok)
	else:
		shop.story.care.finish(shop,event,ok)
		shop.economy.treatment(shop,event)
	if event.id == "old_care" and ok:
		for request in target.requests.duplicate():
			if request.get("injured_only", false):
				request.state = "해결"
				target.requests.erase(request)
				shop.journal.request_news(shop, target, true, "치료로 요청 해결")
	var prior: String = target.rank
	engine._growth(shop,target if mentor else actor,event.growth,event,event.key,not ok)
	if mentor:
		event.student_advanced = prior != target.rank
	engine.effects.finish(actor,event,shop.day,event.result)
