extends SceneTree

var s := preload("res://scripts/shop_state.gd").new()
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func close() -> void:
	s.open_shop()
	while not s.current.is_empty():
		check(s.visit.lines.size() + int(s.visit.get("ask","") != "") <= 2, "dialogue limit")
		s.finish_visit()

func neutral_run() -> void:
	s.new_run(3,null,10)
	s.world.market.daily_percent = [100]
	for id in s.catalog:
		s.world.rates[id] = 100

func prices() -> void:
	neutral_run()
	var e: Dictionary = s.world.events.shortage
	check(e.start == 5 and e.end == 7, "demo dates")
	s.supplier_stock.wound_medicine = 10
	for day in range(1,10):
		var active := day >= 5 and day <= 7
		check(s.world.price(s,"wound_medicine") == (38 if active else 25), "round unit first")
		check(s.world.price(s,"hemostatic_powder") == (15 if active else 10), "powder")
		check(s.world.price(s,"century_herb") == (195 if active else 130), "rare quote")
		check(not s.supplier_stock.has("century_herb") and s.world.price(s,"rations") == 5, "catalog restriction")
		check(s.catalog.wound_medicine.buy_price == 25 and s.catalog.wound_medicine.sell_price == 40,"base unchanged")
		if day == 4:
			check(s.buy("wound_medicine") and s.silver == 275,"early purchase")
		if day == 5:
			check(s.silver == 275 and s.inventory.wound_medicine == 1,"no retroactive charge")
			s.silver = 75
			check(not s.buy("wound_medicine",2) and s.silver == 75, "current price affordability")
			s.silver = 100
			check(s.buy("wound_medicine",2) and s.silver == 24, "existing stock uses 38 each")
		close()
		if day == 3:
			check(e.heard == 3, "actual advance notice")
		s.next_day()
	check(s.day == 10 and not s.next_day(),"ten days")
	var dates := []
	for line in s.journal.entries.hwa.lines:
		if line.event == "shortage":
			dates.append(line.day)
	check(dates == [3,5,8] and e.status == "종료", "one report plus start and end")
	neutral_run()
	check(s.world.price(s,"wound_medicine") == 25 and s.world.events.shortage.heard == 0 and s.journal.entries.is_empty(),"reset")
	s.people.hwa.available = 11
	for day in range(1,9):
		close()
		if day == 6:
			check(s.world.price(s,"wound_medicine") == 38,"no speaker required")
		s.next_day()
	check(not s.journal.entries.has("hwa") and s.world.events.shortage.occurred,"private history")
	neutral_run()
	s.world.cancel(s,"shortage","공급 회복")
	for day in range(1,7):
		close()
		s.next_day()
	check(not s.world.events.shortage.occurred and s.world.events.shortage.heard == 0 and s.world.price(s,"wound_medicine")==25,"cancelled means no prediction or effect")

func relations() -> void:
	s.new_run(7,null,10)
	s.current = s.people.baek
	for n in [0,20,39,40,79,80,100]:
		s.current.favor = n
		var expected := "경계" if n < 40 else ("신뢰" if n < 80 else "은인")
		check(s.relationship() == expected,"relation boundary")
		var text := s.story._say(s,"first",{"name":"백운"})
		check(text.begins_with(s.story.words.baek.tone[s.tier(n)]),"tone")
		check(s.story._say(s,"personal",{}).is_empty() == (n < 40),"personal tier")
	for n in [20,40,80]:
		s.new_run(3,null,10)
		s.people.hwa.favor = n
		s.world.events.shortage.disclosure = 80
		s.day = 2
		s.world.morning(s)
		check(s.story.inbox.hwa.is_empty() == (n < 40),"information tier")

func treatment(old: bool, supply: bool, success: bool) -> void:
	s.new_run(77,null,10)
	s.world.events.clear()
	var h: Dictionary = s.people.hwa
	var j: Dictionary = s.people.jang
	var b: Dictionary = s.people.baek
	j.injured = old
	j.stock = {}
	h.requests = []
	h.stock = {}
	s.activities.joint.rules.care.chance = 100
	s.activities.joint.rules.care.limit = 100
	s.activities.joint.rules.care.success = 100 if success else 0
	for event in s.activities.rules.events.values():
		event.chance = 0
	if not old:
		s.activities.joint.injure(b,0,"중상")
	var target := j if old else b
	for p in s.people.values():
		p.available = 11
	h.available = 1
	var qty := 2 if old else 1
	if not supply:
		h.stock.wound_medicine = qty
	s.inventory.wound_medicine = qty
	s.open_shop()
	if supply:
		check(s.needs().wound_medicine == qty, "linked shortage")
		for i in range(qty):
			check(s.trade("gift","wound_medicine") == "", "actual provision")
			if i == 0 and old:
				check(s.needs().wound_medicine == 1,"remaining unit")
	else:
		check(s.needs().is_empty(), "already prepared")
	close()
	if old:
		check(h.activity.id == "old_care" and h.activity.cost.wound_medicine == 2,"old joint cost")
		h.activity.success = 100 if success else 0
		s.next_day()
		close()
	var event: Dictionary = target.history.back()
	var c: Dictionary = s.story.chains[event.key]
	check(c.state == ("성공" if success else "실패") and h.stock.wound_medicine == 0,"single actual outcome")
	check(c.support.size() == (qty if supply else 0), "exact supplier")
	check((not j.injured if old else b.injury == "") == success, "patient state")
	s.next_day()
	h.available = s.day
	s.open_shop()
	var texts := " ".join(s.visit.lines)
	check(("감사" in texts or "고맙" in texts) == (success and supply), "thanks only for actual successful support")
	check(not "장무진" in texts and not "백운" in texts,"unmet names hidden")
	check(not "{" in texts, "complete substitution")
	close()

func side_events() -> void:
	s.new_run(3,null,10)
	s.world.events.clear()
	s.world.schedule(s,"road",6)
	s.world.schedule(s,"herbs",6)
	s.day = 6
	s.world.morning(s)
	var b: Dictionary = s.people.baek
	b.stock = {"steel_sword":1,"cotton_armor":1}
	b.activity = s.activities.plan(b,"escort",6)
	b.activity.success = 0
	var h: Dictionary = s.people.hwa
	h.activity = s.activities.plan(h,"gather",6)
	h.activity.success = 100
	s.day = 7
	s.activities._finish(s,b)
	s.activities._finish(s,h)
	check(b.history.back().risk == 20,"road bonus retains cotton protection")
	check(h.history.back().has("loot") and s.world.events.herbs.history.size() == 2,"real gathering result")
	check(s.journal.entries.is_empty(), "no private side effects in journal")
	s.world.cancel(s,"road","호위로 확보")
	check(not s.world.active("road",7) and s.world.events.road.result == "호위로 확보","cancel reason")
	s.new_run(3,null,10)
	s.day = 5
	s.world.morning(s)
	s.people.hwa.stock = {}
	s.people.hwa.requests = [s.profiles.hwa.requests[1].duplicate(true)]
	s.people.jang.injured = false
	for p in s.people.values():
		p.available = 10
	s.people.hwa.available = 5
	s.inventory.wound_medicine = 1
	s.open_shop()
	check(s.trade("sale","wound_medicine") == "" and s.silver == 300+roundi(60*s.world.rates.wound_medicine/100.0),"visitor price during shortage")
	check(s.visit.trades.back().price==s.world.quotes[5].wound_medicine.visitor,"visitor trade matches graph")

func _initialize() -> void:
	side_events()
	prices()
	relations()
	for old in [false,true]:
		treatment(old,true,true)
		treatment(old,true,false)
		treatment(old,false,true)
	print("World checks: %d, failures: %d" % [checks,failures])
	quit(0 if failures == 0 else 1)
