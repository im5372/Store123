extends RefCounted

var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/interactions_test.json"))
var rng := RandomNumberGenerator.new()
var pending := {}
var taught := false

func injure(p: Dictionary, day: int, severity: String = "") -> void:
	if severity == "":
		var weights: Dictionary = rules.injury_weights
		severity = weights.keys()[rng.rand_weighted(PackedFloat32Array(weights.values()))]
	p.injury = severity
	var span = rules.recovery_days[severity]
	p.hurt_until = -1 if span == null else day + rng.randi_range(span[0], span[1])

func _level(shop) -> int:
	return shop.activities.rules.paths.medical.ranks.find(shop.people.hwa.rank)

func contribution(shop) -> int:
	var h: Dictionary = shop.people.hwa
	if shop.activities.busy(h, shop.day):
		return 0
	return available_points(h,rules.capacity[_level(shop)])

func available_points(h: Dictionary,capacity: int) -> int:
	var points := 0
	for item in rules.points:
		points += int(h.stock.get(item, 0)) * int(rules.points[item])
	return mini(points,capacity)

func _patient_plan(shop, patient: Dictionary) -> Dictionary:
	var h: Dictionary = shop.people.hwa
	if not patient.alive or not patient.activity.is_empty() or patient.injury == "":
		return {}
	var options: Dictionary = rules.medicine[patient.injury]
	var level := _level(shop)
	for item in options:
		if h.stock.get(item, 0) < options[item]:
			continue
		var critical: bool = patient.injury == "위독"
		var spec: Dictionary = rules.critical if critical else rules.care
		var rate: int = spec.success[level] if critical else spec.success + spec.bonus[level]
		return {"id":"care","target":patient.id,"condition":patient.injury,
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
	for id in ["baek","jang"]:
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

func _mentor_plan(shop) -> Dictionary:
	var spec: Dictionary = rules.mentor
	if taught or shop.day < spec.window[0] or shop.day > spec.window[1]:
		return {}
	var j: Dictionary = shop.people.jang
	var b: Dictionary = shop.people.baek
	var engine = shop.activities
	if engine.busy(j, shop.day) or engine.busy(b, shop.day):
		return {}
	var ranks: Array = engine.rules.paths.martial.ranks
	if ranks.find(j.rank) <= ranks.find(b.rank):
		return {}
	var penalty := int(engine.rules.old_wound_penalty) if j.injured else 0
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
		if shop.story.chain.state != "준비 완료":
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
	for item in plan.cost:
		shop.people.hwa.stock[item] -= plan.cost[item]
	pending = plan
	shop.people[plan.actor].activity = plan
	shop.people[plan.target].activity = plan

# All current pairs overlap, so at most one joint event can be active.
# Return the reserved IDs even on completion to prevent another action tonight.
func process_day(shop) -> Array:
	if shop.story.chain.get("state","") in ["물품 준비 중","준비 완료"]:
		if _mentor_plan(shop).is_empty():
			var delayed := false
			for id in shop.story.chain.participants:
				var p: Dictionary = shop.people[id]
				if not p.activity.is_empty() and p.activity.end < shop.story.chain.deadline and p.alive:
					delayed = true
			if delayed:
				for id in shop.story.chain.participants:
					shop.story.notify(id,shop.story.chain.id+"delay","delay",{},shop.story.chain.id)
			else:
				shop.story.cancel(shop,false)
	if pending.is_empty():
		_start(shop)
	if shop.story.chain.get("state","") in ["물품 준비 중","준비 완료"] and shop.day >= shop.story.chain.deadline:
		shop.story.cancel(shop,shop.story.waiting())
	if pending.is_empty():
		if shop.story.waiting() and not shop.story.chain.get("asked",false):
			return shop.story.chain.participants
		return []
	var reserved := [pending.actor, pending.target]
	if pending.end <= shop.day:
		_finish(shop)
	return reserved

func recover(patient: Dictionary) -> void:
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
			recover(target)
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
	var whom: String = names[target.id].name if known.has(target.id) else ("제자" if mentor else "환자")
	var action: String = "무공 지도" if mentor else event.condition + " 치료"
	var engine = shop.activities
	engine._report(shop, actor, "%s · %s %s" % [whom,action,event.result], "", event.key)
	var outcome := "무공 지도를 받았다." if mentor else "치료를 받았다."
	if not ok:
		outcome = "무공 지도가 실패했다." if mentor else "치료가 실패했다."
	if status != "":
		outcome += " " + ("건강을 되찾았다." if ok else "자연 회복했다.")
	var message := "%s의 %s" % [who,outcome]
	if ok and event.id == "old_care":
		message = "%s의 치료로 옛 부상에서 회복했다." % who
	engine._report(shop, target, message, status, event.key)
	if mentor:
		shop.story.finished(shop,ok)
	else:
		shop.story.care.finish(shop,event,ok)
	if event.id == "old_care" and ok:
		for request in target.requests.duplicate():
			if request.get("injured_only", false):
				request.state = "해결"
				target.requests.erase(request)
				shop.journal.request_news(shop, target, true, "치료로 요청 해결")
	if ok:
		var prior: String = target.rank
		engine._growth(shop, target if mentor else actor, event.growth, event.key)
		if mentor:
			event.student_advanced = prior != target.rank
