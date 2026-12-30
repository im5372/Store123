extends RefCounted
## One journey. Only confirmed reports cross into the journal.
var growth: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/growth.json"))
var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/activities_test.json"))
var effects := preload("res://scripts/item_effects.gd").new()
var economy
var joint := preload("res://scripts/interactions.gd").new()
var rng := RandomNumberGenerator.new()
var contest_rng := RandomNumberGenerator.new()
var tournament := {}
var contest_day := 0
var last_day := 0
var last_morning := 0
var broken_day := 0
var reports: Array[String] = []

func setup(shop) -> void:
	economy = shop.economy
	effects.bind_public_records(shop)
	joint.rng.seed = hash([shop.rng.seed, "interactions"])
	rng.seed = shop.rng.seed
	# Keep the draw independent of the number of activity and inventory rolls.
	contest_rng.seed = hash([shop.rng.seed, "tournament"])
	for p in shop.people.values():
		initialize_growth(p)
		p.merge({"herb_loot":0,"activity":{}, "history":[], "attempted":{}, "hurt_until":0,"injury":"","alive":true,
			"path":shop.profiles[p.id].path})

func busy(p: Dictionary, day: int) -> bool:
	return not p.alive or not p.activity.is_empty() or p.hurt_until == -1 or p.hurt_until >= day

func best_sword(p: Dictionary) -> String:
	var weapon: String = economy.equipment(p).get("weapon","")
	return weapon if weapon in rules.tournament.priority else ""

func needs_priority_visit(p: Dictionary, day: int) -> bool:
	if day >= contest_day or busy(p, day) or best_sword(p) != "":
		return false
	if p.visits.is_empty():
		return day == contest_day - 1
	return broken_day > p.visits.back().day

func morning(shop) -> void:
	if shop.day <= last_morning or shop.invasion_reached():
		return
	last_morning = shop.day
	var p: Dictionary = shop.people.baek
	if shop.day < contest_day:
		_start(p, shop.day, true)
		if p.activity.get("id") == "break":
			broken_day = shop.day
			_finish(shop, p)
		return
	if shop.day != contest_day or not tournament.is_empty():
		return
	tournament = qualify(p,shop.day)
	if shop.swordsman:
		shop.people.hayeon.contest = qualify(shop.people.hayeon,shop.day)

func qualify(p: Dictionary,day: int) -> Dictionary:
	var weapon := best_sword(p)
	var reasons: Array[String] = []
	if weapon == "":
		reasons.append("적합한 검 부족")
	if not p.alive:
		reasons.append("사망")
	if p.hurt_until == -1 or p.hurt_until >= day:
		reasons.append("부상")
	if not p.activity.is_empty():
		reasons.append("다른 활동 중")
	var entry := {"weapon":weapon if reasons.is_empty() else "", "result":"", "reason":", ".join(reasons)}
	if reasons.is_empty():
		p.activity = {"id":"tournament","start":day,"end":day,"duration":1}
	return entry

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
	return minf(rules.growth_limit, base * path.multipliers[index] + p.progress * growth.bonus_rate)

func grow(p: Dictionary, base: float, stream: RandomNumberGenerator = null) -> bool:
	var chance := growth_chance(p, base)
	if chance <= 0:
		return false
	if (stream if stream else rng).randi_range(1,10000) > roundi(chance*100):
		return false
	var ranks: Array = rules.paths[p.path].ranks
	p.rank = ranks[ranks.find(p.rank) + 1]
	p.progress = 0.0
	p.practice_days = 0
	return true

# Build a plan without spending anything until the weighted selection is final.
func plan(p: Dictionary, id: String, day: int) -> Dictionary:
	var e: Dictionary = rules.events[id]
	if (p.id != e.actor and p.id not in e.get("fallback_actors",[])) or day < e.window[0] or day > e.window[1] or busy(p, day):
		return {}
	if p.attempted.has(id) and not e.get("repeat", false):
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
	elif e.has("weapons"):
		var weapon: String = economy.equipment(p).get("weapon","")
		if not e.weapons.has(weapon):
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
	# A secondary occupation never displaces a selected personal activity.
	for fallback in [false,true]:
		for id in rules.events:
			var spec: Dictionary = rules.events[id]
			if (p.id != spec.actor) != fallback or spec.get("morning",false) != before_open:
				continue
			var candidate := plan(p,id,day)
			if not candidate.is_empty() and _roll(spec.chance):
				plans[id] = candidate
				weights[id] = spec.weight
		if not weights.is_empty():
			break
	if weights.is_empty():
		return
	var id := _weighted(weights)
	p.activity = plans[id]
	begin_plan(p,id)

func begin_plan(p: Dictionary,id: String) -> void:
	p.attempted[id] = true
	var used: Dictionary = p.activity.cost.duplicate()
	if rules.events[id].has("weapons"):
		used[economy.equipment(p).weapon] = 1
	var spec: Dictionary = rules.events[id]
	if spec.has("reference") and p.stock.get(spec.reference,0)>0:
		used[spec.reference] = 1
		p.activity.growth += int(spec.bonus)
	use_items(p,p.activity,used)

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

func initialize_growth(p: Dictionary) -> void:
	var prior := float(p.get("bonus",0))
	p.merge({"progress":clampf(prior / growth.bonus_rate,0,growth.limit),"practice_days":0,
		"last_practice":0,"item_effects":[],"training":[],"sources":{}})
	p.erase("bonus")

# Use donated/sold units first, matching the treatment ledger. Reusable
# equipment retains its origin. Unknown pre-migration stock stays unattributed.
func use_items(p: Dictionary,event: Dictionary,items: Dictionary) -> void:
	if event.has("used"):
		return
	event.used = {}
	event.supporters = []
	for item in items:
		var effect: String = event.get("title",rules.events.get(event.id,{}).get("title",event.id))
		effects.consume_or_use(p,event,item,int(items[item]),event.start,effect,event.get("cost",{}).has(item))

func _gain(p: Dictionary,amount: float) -> void:
	if p.rank != rules.paths[p.path].ranks.back():
		p.progress = minf(growth.limit,p.progress+amount)

func practice(p: Dictionary) -> Dictionary:
	var spec: Dictionary = growth.daily[p.id]
	var items := {}
	var title := ""
	var points := 0.0
	match p.id:
		"baek","hayeon":
			var weapon := best_sword(p)
			title = "기본 검술 수련"
			points = spec.weapons.get(weapon,spec.unarmed)
			if weapon != "":
				items[weapon] = 1
			if economy.equipment(p).manual == "basic_sword_manual":
				items.basic_sword_manual = 1
				points += spec.manual
				title += " · 무공 비급 학습"
		"jang":
			var blade: String = economy.equipment(p).weapon
			var armed := blade!=""
			title = "도법 연마" if armed else "기본 내공 수련"
			if armed:
				items[blade] = 1
			points = spec.get(blade,spec.unarmed)
			if armed and p.stock.get("basic_saber_manual",0)>0:
				items.basic_saber_manual = 1
				points += spec.manual
				title += " · 도법 비급 학습"
			points *= (spec.wounded if p.injured else 1.0)
		"hwa":
			var medicine := _first(p.stock,rules.events.study.materials)
			title = "의서 탐독" if medicine == "" else "약재 관찰"
			points = spec.reading if medicine == "" else spec.research
			if medicine != "":
				items[medicine] = 1
	return {"id":"daily","title":title,"points":points,"items":items}

func daily(shop,p: Dictionary) -> void:
	if p.path=="gathering" or busy(p,shop.day) or shop.invasion_reached() or p.last_practice >= shop.day:
		return
	p.last_practice = shop.day
	var event := practice(p)
	event.start = shop.day
	shop.economy.commission(shop,p,event)
	use_items(p,event,event.items)
	p.practice_days += 1
	var attempt: bool = p.practice_days >= growth.daily.interval
	if attempt:
		p.practice_days = 0
	# A single deterministic roll per person/day, independent of special events.
	var stream := RandomNumberGenerator.new()
	stream.seed = hash([shop.rng.seed,"practice",p.id,shop.day])
	_growth(shop,p,growth.daily.chance if attempt else 0,event,"",false,stream)
	effects.finish(p,event,shop.day,event.title)
	if not event.supporters.is_empty() and event.training.before != event.training.after:
		var names := PackedStringArray()
		for source in event.supporters:
			names.append(shop.catalog[source.item].name)
		_report(shop,p,"만물상에서 마련한 %s 덕에 %s."%[", ".join(names),
			"약재의 성질을 더 깊이 익혔다" if p.path=="medical" else "수련에 진전이 있었다"])

func _growth(shop,p: Dictionary,base: float,event: Dictionary,key := "",failed := false,stream: RandomNumberGenerator = null) -> void:
	if not p.alive or shop.invasion_reached() or event.has("training"):
		return
	var prior: String = p.rank
	var before: float = p.progress
	var kind: String = event.id
	if kind == "daily":
		_gain(p,event.points)
	elif kind == "tournament":
		kind = event.result
	elif kind == "retreat":
		kind = event.cost.keys()[0]
	elif kind == "care" and event.condition in ["중상","위독"] and not failed:
		kind = "serious"
	var attempt: bool = not failed and base > 0 and prior != rules.paths[p.path].ranks.back()
	var advanced := attempt and grow(p,base,stream)
	if advanced:
		shop.story.notify(p.id,"rank"+p.rank,"growth",{"rank":p.rank},key)
		var message := "의술이 한층 깊어졌습니다." if p.path == "medical" else ("채집 솜씨가 늘었습니다." if p.path=="gathering" else "새로운 경지에 도달했습니다.")
		_report(shop,p,"%s   %s → %s" % [message,prior,p.rank],"",key)
	elif attempt:
		_gain(p,growth.miss.get(kind,0))
	elif failed:
		_gain(p,growth.experience.get(kind,0))
	var record := {"day":shop.day,"activity":event.get("title",kind),"key":key,"actor":p.id,
		"used":event.get("used",{}),"support":event.get("supporters",[]),"attempt":attempt,
		"event":event.id,"failed":failed,"before":before,"after":p.progress,"from":prior,"to":p.rank}
	p.training.append(record)
	event.training = record
	if shop.journal.entries.has(p.id):
		shop.journal.entries[p.id].progress = p.progress

func _contest(shop, p: Dictionary) -> void:
	var entry: Dictionary = tournament if p.id=="baek" else p.contest
	if entry.result!="":
		return
	var roll := contest_rng.randi_range(1,100)
	if shop.config.invasion_day==15 and entry.weapon!="":
		var kit: Dictionary = economy.equipment(p)
		var bonus := mini(6,2*rules.paths.martial.ranks.find(p.rank)+int(p.progress/40)+int(kit.armor!=""))
		roll = maxi(1,roll-bonus)
	var result := tournament_result(entry.weapon,roll)
	if p.id=="hayeon" and result=="우승" and tournament.result=="우승":
		result = "입상"
	entry.result = result
	var kind: String = {"탈락":"lost","불참":"absent"}.get(result,"placed")
	shop.story.notify(p.id,"contest",kind,{"result":result},"tournament")
	p.history.append({"id":"tournament","start":shop.day,"duration":1,"end":shop.day,"result":result,"weapon":entry.weapon,"reason":entry.reason})
	if p.activity.get("id") == "tournament":
		p.activity = {}
	_report(shop, p, "무림대회 " + result + (" · " + entry.reason if result == "불참" else ""),"","tournament")
	if result != "불참":
		var event: Dictionary = p.history.back()
		shop.economy.contest(shop,p,event)
		use_items(p,event,{entry.weapon:1})
		_growth(shop,p,rules.tournament.growth.get(result,0),event,"tournament",result=="탈락")
		effects.finish(p,event,shop.day,result)

# One roll partitions the original injury range. No second random draw.
func injury_roll(shop,p: Dictionary,a: Dictionary,roll: int) -> bool:
	var armor: String = economy.equipment(p).get("armor","")
	var risk := int(rules.injury_chance)
	if a.id in ["escort","harvest"] and shop.world.active("road",shop.day):
		risk += int(shop.world.events.road.effect.escort_injury_points)
	if rules.protection.has(armor):
		var unarmored := risk
		risk = maxi(int(rules.guard.minimum),risk-int(rules.protection[armor]))
		if roll > risk * 100 and roll <= unarmored * 100:
			a.saved_by_armor = armor
		effects.consume_or_use(p,a,armor,1,shop.day,"부상 위험 감소",false)
	a.risk = risk
	if roll > risk * 100:
		return false
	var guard: Dictionary = rules.guard
	if p.stock.get(guard.item,0)>0 and roll > maxi(guard.minimum,risk-int(guard.reduction))*100:
		effects.consume_or_use(p,a,guard.item,1,shop.day,"부상 방지",true)
		a.protected = guard.item
		return false
	return true

func _finish(shop, p: Dictionary) -> void:
	var a: Dictionary = p.activity
	var e: Dictionary = rules.events[a.id]
	var ok := _roll(a.success)
	var text: String = e.title + (" 성공" if ok else " 실패")
	var status := ""
	if a.id == "break":
		text = "철검이 부러졌다."
		p.equipment = shop.economy.equipment(p)
		if shop.journal.entries.has(p.id):
			shop.journal.entries[p.id].equipment = p.equipment.duplicate(true)
			if p.equipment.weapon != "":
				text += " 현재 무기 · "+shop.catalog[p.equipment.weapon].name
	elif a.id == "heal" and ok:
		p.injured = false
		text = "오래된 상처에서 회복했다."
		status = "옛 부상 회복"
	elif ok:
		if a.id=="stall":
			a.from_harvest = true
			p.picked.mountain_herb -= 1
			use_items(p,a,a.cost)
		if e.has("silver"):
			shop.economy.special(shop,p,a,rng.randi_range(e.silver[0],e.silver[1]))
		if a.id=="harvest":
			shop.herbalist.loot(shop,p,a)
			text += " · %s ×%d"%[shop.catalog[a.loot].name,a.quantity]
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
		if injury_roll(shop,p,a,rng.randi_range(1,10000)):
			joint.injure(p, shop.day)
			a.injury = p.injury
			status = p.injury + " · 휴식 중"
			text += " · " + status
	for item in a.get("used",{}):
		if shop.catalog[item].get("catalog_revision")==2:
			text += " · "+shop.catalog[item].name+" 활용"
	if a.has("saved_by_armor"):
		text += " · %s 덕에 부상을 피했다." % shop.catalog[a.saved_by_armor].name
	if a.has("protected"):
		text += " · 호신부 덕에 위기를 넘겼다."
	if a.id == "retreat" and a.has("used"):
		text += " · %s 복용" % shop.catalog[a.cost.keys()[0]].name
	if a.id == "heal":
		shop.story.resolve(p,"old","해결" if ok else "종료")
	if a.id != "break":
		shop.story.activity_news(shop,p,a,ok,text)
	if a.id == "escort" and shop.world.active("road",shop.day):
		shop.world.activity_result(shop,"road",p,text)
	if a.id == "gather" and shop.world.active("herbs",shop.day):
		shop.world.activity_result(shop,"herbs",p,text + (" · " + shop.catalog[a.loot].name if ok else ""))
	a.ok = ok
	a.result = text
	p.history.append(a)
	p.activity = {}
	_report(shop, p, text, status)
	_sync_requests(shop, p, a.id, ok)
	if a.growth > 0:
		_growth(shop,p,a.growth,a,"",not ok)
	effects.finish(p,a,shop.day,text)
	if p.path=="gathering":
		shop.herbalist.observe(shop,p,a)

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
	# On the last morning the shop closes straight into battle, without a free night.
	if shop.day==shop.config.invasion_day:
		shop.story.special.close(shop)
		return
	if shop.day == contest_day and tournament.get("result","-") == "":
		reports.append("제%d일 무림대회가 열렸다."%shop.day)
		_contest(shop, shop.people.baek)
		if shop.swordsman and shop.people.hayeon.has("contest"):
			_contest(shop,shop.people.hayeon)
	var reserved := joint.process_day(shop)
	shop.world.major.season.resolve(shop,reserved)
	if shop.herbalist:
		shop.herbalist.appraise(shop,reserved)
	if shop.swordsman:
		shop.swordsman.evening(shop,reserved)
	for p in shop.people.values():
		if p.id in reserved or not p.alive:
			continue
		if p.hurt_until == shop.day:
			if not p.has("aid"):
				_report(shop, p, "부상에서 회복했다.", "회복")
			joint.recover(p,shop)
			continue
		if p.id in ["baek","hayeon"] and shop.day == contest_day and p.activity.is_empty():
			continue
		if not busy(p, shop.day) and not shop.story.special.practice_first(shop,p):
			if p.path=="gathering":
				shop.herbalist.fieldwork(shop,p)
			else:
				_start(p, shop.day)
			if p.id == "hwa" and not p.activity.is_empty():
				for item in p.activity.cost:
					shop.story.care.consume(item,p.activity.cost[item])
		if not p.activity.is_empty() and p.activity.end <= shop.day:
			_finish(shop, p)
		elif p.path!="gathering" and not busy(p,shop.day) and not (p.id=="baek" and broken_day==shop.day):
			daily(shop,p)
	shop.story.sync_patients(shop)
	shop.world.major.season.record(shop)
	shop.world.major.close_day(shop)
	shop.story.special.close(shop)
	for person in shop.people.values():
		person.equipment = shop.economy.equipment(person)
