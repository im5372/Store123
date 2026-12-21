extends RefCounted
## One journey. Only confirmed reports cross into the journal.
var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/activities_test.json"))
var joint := preload("res://scripts/interactions.gd").new()
var rng := RandomNumberGenerator.new()
var contest_rng := RandomNumberGenerator.new()
var tournament := {}
var last_day := 0
var last_morning := 0
var broken_day := 0
var reports: Array[String] = []

func setup(shop) -> void:
	joint.rng.seed = hash([shop.rng.seed, "interactions"])
	rng.seed = shop.rng.seed
	# Keep the draw independent of the number of activity and inventory rolls.
	contest_rng.seed = hash([shop.rng.seed, "tournament"])
	for p in shop.people.values():
		p.merge({"herb_loot":0,"activity":{}, "history":[], "attempted":{}, "bonus":0, "hurt_until":0,"injury":"","alive":true,
			"path":shop.profiles[p.id].path})

func busy(p: Dictionary, day: int) -> bool:
	return not p.alive or not p.activity.is_empty() or p.hurt_until == -1 or p.hurt_until >= day

func best_sword(p: Dictionary) -> String:
	return _first(p.stock, rules.tournament.priority)

func needs_priority_visit(p: Dictionary, day: int) -> bool:
	if day >= rules.tournament.day or busy(p, day) or best_sword(p) != "":
		return false
	if p.visits.is_empty():
		return day == rules.tournament.day - 1
	return broken_day > p.visits.back().day

func morning(shop) -> void:
	if shop.day <= last_morning or shop.invasion_reached():
		return
	last_morning = shop.day
	reports.clear()
	var p: Dictionary = shop.people.baek
	if shop.day < rules.tournament.day:
		_start(p, shop.day, true)
		if p.activity.get("id") == "break":
			broken_day = shop.day
			_finish(shop, p)
		return
	if shop.day != rules.tournament.day or not tournament.is_empty():
		return
	var weapon := best_sword(p)
	var reasons: Array[String] = []
	if weapon == "":
		reasons.append("적합한 검 부족")
	if not p.alive:
		reasons.append("사망")
	if p.hurt_until == -1 or p.hurt_until >= shop.day:
		reasons.append("부상")
	if not p.activity.is_empty():
		reasons.append("다른 활동 중")
	tournament = {"weapon":weapon if reasons.is_empty() else "", "result":"", "reason":", ".join(reasons)}
	if reasons.is_empty():
		p.activity = {"id":"tournament","start":shop.day,"end":shop.day,"duration":1}

func _first(stock: Dictionary, options: Array, amount: int = 1) -> String:
	for item in options:
		if stock.get(item, 0) >= amount:
			return item
	return ""

func _weighted(weights: Dictionary) -> String:
	return weights.keys()[rng.rand_weighted(PackedFloat32Array(weights.values()))]

func _roll(chance: float) -> bool:
	return rng.randi_range(1, 10000) <= roundi(chance * 100)

func growth_chance(p: Dictionary, base: float) -> float:
	var path: Dictionary = rules.paths[p.path]
	var index: int = path.ranks.find(p.rank)
	if index < 0 or index >= path.multipliers.size():
		return 0
	return minf(rules.growth_limit, base * path.multipliers[index] + p.bonus)

func grow(p: Dictionary, base: float) -> bool:
	var chance := growth_chance(p, base)
	if chance <= 0:
		return false
	if not _roll(chance):
		p.bonus = mini(rules.pity_limit, p.bonus + rules.pity_step)
		return false
	var ranks: Array = rules.paths[p.path].ranks
	p.rank = ranks[ranks.find(p.rank) + 1]
	p.bonus = 0
	return true

# Build a plan without spending anything until the weighted selection is final.
func plan(p: Dictionary, id: String, day: int) -> Dictionary:
	var e: Dictionary = rules.events[id]
	if p.id != e.actor or day < e.window[0] or day > e.window[1] or busy(p, day):
		return {}
	if p.attempted.has(id) and not e.get("repeat", false):
		return {}
	if e.has("requires") and p.stock.get(e.requires, 0) < 1:
		return {}
	var cost: Dictionary = e.get("cost", {}).duplicate()
	var duration := int(e.duration)
	var success := int(e.get("success", 100))
	var growth := int(e.get("growth", 0))
	if id == "heal":
		if not p.injured:
			return {}
		for item in e.medicine:
			if p.stock.get(item, 0) >= e.medicine[item][0]:
				cost[item] = e.medicine[item][0]
				success = e.medicine[item][1]
				break
		if cost.is_empty():
			return {}
	elif id == "retreat":
		var item := _first(p.stock, e.elixirs.keys())
		if item == "":
			return {}
		cost[item] = 1
		duration = e.elixirs[item][0]
		growth = e.elixirs[item][1]
	elif id == "study":
		var item := _first(p.stock, e.materials, e.amount)
		if item == "":
			return {}
		cost[item] = e.amount
	elif id == "escort":
		var weapon := _first(p.stock, e.weapons.keys())
		if weapon == "":
			return {}
		success += int(e.weapons[weapon])
	if e.has("rations") and p.stock.get("rations", 0) > 0:
		cost.rations = 1
		success += int(e.rations)
	if p.injured and id != "heal":
		success -= int(rules.old_wound_penalty)
	for item in cost:
		if p.stock.get(item, 0) < cost[item]:
			return {}
	return {"id":id,"start":day,"duration":duration,"end":day + duration - 1,
		"cost":cost,"success":success,"growth":growth}

func _start(p: Dictionary, day: int, before_open: bool = false) -> void:
	var plans := {}
	var weights := {}
	for id in rules.events:
		if rules.events[id].get("morning", false) != before_open:
			continue
		var candidate := plan(p, id, day)
		if not candidate.is_empty() and _roll(rules.events[id].chance):
			plans[id] = candidate
			weights[id] = rules.events[id].weight
	if weights.is_empty():
		return
	var id := _weighted(weights)
	p.activity = plans[id]
	p.attempted[id] = true
	for item in p.activity.cost:
		p.stock[item] -= int(p.activity.cost[item])
		if item == "century_herb":
			p.herb_loot = mini(p.herb_loot,p.stock[item])

func tournament_result(weapon: String, roll: int) -> String:
	if weapon == "":
		return "불참"
	var odds: Array = rules.tournament.weapons[weapon]
	if roll <= odds[0]:
		return "우승"
	return "입상" if roll <= odds[0] + odds[1] else "탈락"

func _report(shop, p: Dictionary, text: String, status: String = "", key: String = "") -> void:
	if shop.journal.confirm(shop, p, text, status, key):
		reports.append("%s  ·  %s" % [shop.profiles[p.id].name, text])

# A shared stage has one public headline, but both known participants keep it.
var reported := {}

func shared(shop,key: String,stage: String,message: String,people: Array,target_status := "") -> void:
	var token := key + ":" + stage
	if reported.has(token):
		return
	reported[token] = shop.day
	var visible := false
	for id in people:
		var status := target_status if id == people.back() else ""
		if shop.journal.confirm(shop,shop.people[id],message,status,key):
			visible = true
	if visible:
		reports.append(message)

func _growth(shop, p: Dictionary, base: float, key: String = "") -> void:
	if base > 0 and grow(p, base):
		shop.story.notify(p.id,"rank"+p.rank,"growth",{"rank":p.rank},key)
		_report(shop, p, "%s 상승  ·  %s" % ["전문성" if p.path == "medical" else "경지", p.rank], "", key)

func _contest(shop, p: Dictionary) -> void:
	var result := tournament_result(tournament.weapon, contest_rng.randi_range(1, 100))
	tournament.result = result
	var kind: String = {"탈락":"lost","불참":"absent"}.get(result,"placed")
	shop.story.notify("baek","contest",kind,{"result":result},"tournament")
	p.history.append({"id":"tournament","start":shop.day,"duration":1,"end":shop.day,"result":result,"weapon":tournament.weapon,"reason":tournament.reason})
	if p.activity.get("id") == "tournament":
		p.activity = {}
	_report(shop, p, "무림대회 " + result + (" · " + tournament.reason if result == "불참" else ""),"","tournament")
	_growth(shop, p, rules.tournament.growth.get(result, 0))

func _finish(shop, p: Dictionary) -> void:
	var a: Dictionary = p.activity
	var e: Dictionary = rules.events[a.id]
	var ok := _roll(a.success)
	var text: String = e.title + (" 성공" if ok else " 실패")
	var status := ""
	if a.id == "break":
		text = "철검이 부러졌다."
	elif a.id == "heal" and ok:
		p.injured = false
		text = "오래된 상처에서 회복했다."
		status = "옛 부상 회복"
	elif ok:
		if e.has("silver"):
			p.silver += rng.randi_range(e.silver[0], e.silver[1])
		if a.id == "gather":
			var loot: Dictionary = e.loot.duplicate()
			if shop.world.active("herbs",shop.day):
				loot.century_herb = loot.get("century_herb",0) + shop.world.events.herbs.effect.gather_rare_weight
			var item := _weighted(loot)
			a.loot = item
			p.stock[item] = int(p.stock.get(item, 0)) + int(e.amount)
		if a.id == "reunion" and _roll(e.rare_chance):
			a.loot = "century_herb"
			p.stock.century_herb = int(p.stock.get("century_herb", 0)) + 1
		if a.get("loot","") == "century_herb":
			p.herb_loot += int(e.get("amount",1))
	elif e.get("risk", false):
		var armor := _first(p.stock, rules.protection.keys())
		var risk := int(rules.injury_chance) - int(rules.protection.get(armor, 0))
		if a.id == "escort" and shop.world.active("road",shop.day):
			risk += int(shop.world.events.road.effect.escort_injury_points)
		a.risk = risk
		if _roll(risk):
			joint.injure(p, shop.day)
			status = p.injury + " · 휴식 중"
			text += " · " + status
	if a.id == "heal":
		shop.story.resolve(p,"old","해결" if ok else "종료")
	if a.id != "break":
		var kind := "success" if ok else "failure"
		if a.id == "heal":
			kind = "old_ok" if ok else "old_fail"
		elif a.id == "gather":
			kind = "gather_ok" if ok else "gather_fail"
		elif a.id == "escort" and ok:
			kind = "escort_ok"
		var key := "%d-%s" % [a.start,a.id]
		shop.story.notify(p.id,key,kind,{"event":e.title,"result":text,"item":shop.catalog[a.loot].name if a.has("loot") else ""},key)
	if a.id == "escort" and shop.world.active("road",shop.day):
		shop.world.activity_result(shop,"road",p,text)
	if a.id == "gather" and shop.world.active("herbs",shop.day):
		shop.world.activity_result(shop,"herbs",p,text + (" · " + shop.catalog[a.loot].name if ok else ""))
	a.result = text
	p.history.append(a)
	p.activity = {}
	_report(shop, p, text, status)
	_sync_requests(shop, p, a.id, ok)
	if ok:
		_growth(shop, p, a.growth)

func _sync_requests(shop, p: Dictionary, id: String, ok: bool) -> void:
	if id not in ["break", "heal", "gather"]:
		return
	var first: Dictionary = {} if p.requests.is_empty() else p.requests.front()
	for request in shop.profiles[p.id].requests:
		var existing := {}
		for pending in p.requests:
			if pending.options == request.options:
				existing = pending
				break
		if shop._missing(request, p.stock).is_empty():
			if not existing.is_empty():
				existing.state = "해결"
				p.requests.erase(existing)
		elif existing.is_empty():
			if id == "break" or (id == "heal" and not ok and request.get("injured_only", false)):
				var fresh: Dictionary = request.duplicate(true)
				shop.story.register(shop,p,fresh)
				p.requests.push_front(fresh)
	shop.journal.request_news(shop, p, not first.is_empty() and not p.requests.has(first))

func close_day(shop) -> void:
	if shop.day <= last_day or shop.invasion_reached() or not shop.opened or not shop.current.is_empty():
		return
	last_day = shop.day
	if shop.day == rules.tournament.day and tournament.result == "":
		reports.append("제5일 무림대회가 열렸다.")
		_contest(shop, shop.people.baek)
	var reserved := joint.process_day(shop)
	for p in shop.people.values():
		if p.id in reserved or not p.alive:
			continue
		if p.hurt_until == shop.day:
			joint.recover(p)
			_report(shop, p, "부상에서 회복했다.", "회복")
			continue
		if p.id == "baek" and shop.day == rules.tournament.day and p.activity.is_empty():
			continue
		if not busy(p, shop.day):
			_start(p, shop.day)
			if p.id == "hwa" and not p.activity.is_empty():
				for item in p.activity.cost:
					shop.story.care.consume(item,p.activity.cost[item])
		if not p.activity.is_empty() and p.activity.end <= shop.day:
			_finish(shop, p)
	shop.story.sync_patients(shop)
