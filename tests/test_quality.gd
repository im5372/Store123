extends SceneTree

var s := preload("res://scripts/shop_state.gd").new()
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

const HERB := "century_herb"
var b: Dictionary
var j: Dictionary
var h: Dictionary
var joint

func setup(day := 6) -> void:
	s.new_run(77,null,10)
	s.day = day
	s.world.events.clear()
	b = s.people.baek
	j = s.people.jang
	h = s.people.hwa
	for p in s.people.values():
		p.stock = {}
		p.requests = []
		p.available = 11
	j.injured = false
	joint = s.activities.joint
	joint.rules.care.chance = 0
	joint.rules.mentor.chance = 0
	for spec in s.activities.rules.events.values():
		spec.chance = 0

func visit(id: String) -> void:
	s.queue.assign([id])
	s._receive()

func dialogue() -> void:
	for id in ["baek","jang","hwa"]:
		setup(2)
		var person: Dictionary = s.people[id]
		person.requests = [s.profiles[id].requests.back().duplicate(true)]
		s.story.notify(id,"rank","growth",{"rank":person.rank})
		visit(id)
		check(s.profiles[id].name in s.visit.lines[0] and s.visit.lines.size() == 1,"intro first "+id)
		check(not s.visit.ask.is_empty() and "개" not in s.visit.ask and "또는" not in s.visit.ask,"natural request")
		check(s.story.inbox[id].size() == 1,"defer news")
		if id == "baek":
			check("무림대회" in s.visit.ask and "부러" not in s.visit.ask,"intact sword")
	setup(2)
	b.stock.iron_sword = 1
	s.activities.rules.events["break"].chance = 100
	s.activities.morning(s)
	visit("baek")
	check("백운" in s.visit.lines[0] and "부러" in s.visit.ask and s.needs().size() == 3,"real break")
	s.day = 6
	visit("baek")
	check("무림대회" not in s.visit.ask and "부러" not in s.visit.ask,"contest over")

func purchase() -> void:
	for shortage in [true,false]:
		setup(3)
		s.world.schedule(s,"herbs",4)
		if shortage:
			s.world.schedule(s,"shortage",4)
		s.world.morning(s)
		check(not s.buy(HERB) and not s.supplier_ids().has(HERB),"not scheduled stock")
		s.day = 4
		s.world.morning(s)
		var price := roundi((195 if shortage else 130)*s.world.rates[HERB]/100.0)
		s.silver = price-1
		check(not s.buy(HERB) and s.world.special_stock(HERB,4)==1,"insufficient funds")
		s.silver = price
		s.inventory = {"iron_sword":s.capacity()}
		check(not s.buy(HERB) and s.silver == price,"full warehouse")
		s.inventory.clear()
		check(s.buy(HERB) and s.silver==0 and s.inventory[HERB]==1,"special price")
		s.silver = 999
		s.day += 1
		s.world.morning(s)
		s.restock()
		check(not s.buy(HERB) and not s.supplier_stock.has(HERB),"no refill")
	setup()
	s.world.schedule(s,"herbs",6)
	s.world.morning(s)
	s.day = 9
	s.world.morning(s)
	check(not s.buy(HERB),"expired")

func barter() -> void:
	setup()
	h.stock.hemostatic_powder = 1
	h.requests = [s.profiles.hwa.requests[0].duplicate(true)]
	s.activities.rules.events.gather.loot = {HERB:100}
	h.activity = s.activities.plan(h,"gather",5)
	h.activity.success = 100
	s.activities._finish(s,h)
	visit("hwa")
	check(s.visit.offer.get("take") == HERB and h.herb_loot == 1,"gathering offer")
	j.injured = true
	s.story.sync_patients(s)
	check(s.trade("swap","hemostatic_powder") != "" and h.stock[HERB]==1,"reserve patient medicine")
	j.injured = false
	s.story.sync_patients(s)
	check(s.trade("swap","hemostatic_powder") == "" and h.stock[HERB]==0 and s.inventory[HERB]==1,"actual transfer")
	check(h.herb_loot == 0 and s.visit.offer.is_empty() and s.trade("gift",HERB)!="","no loop")
	h.stock[HERB] = 1
	check(not s._spare_herb(h,{}),"no stale provenance")
	h.herb_loot = 1
	h.stock.hemostatic_powder = 0
	check(not s._spare_herb(h,{}),"research reserve")
	setup(7)
	j.requests = [s.profiles.jang.requests.back().duplicate(true)]
	j.activity = s.activities.plan(j,"reunion",6)
	j.activity.success = 100
	s.activities.rules.events.reunion.rare_chance = 100
	s.activities._finish(s,j)
	check(s.offer_for(j,{}).get("take")==HERB,"reunion loot")
	j.injured = true
	check(s.offer_for(j,{}).is_empty(),"old wound reserve")

func promise(book := true) -> void:
	setup()
	for id in ["jang","baek","hwa"]:
		visit(id)
	if book:
		j.stock.basic_sword_manual = 1
	s.story.promise(s)

func lessons() -> void:
	promise()
	visit("baek")
	check("장무진" in s.visit.lines[0] and "가르칠 준비" in s.visit.lines[0],"student perspective")
	visit("jang")
	check("백운에게" in s.visit.lines[0],"teacher perspective")
	for id in ["baek","jang"]:
		promise()
		joint.injure(s.people[id],5,"경상")
		joint.process_day(s)
		check(s.story.chain.state=="연기" and s.profiles[id].name in s.story.chain.reason,"injury delay")
		check(s.activities.reports.size()==1,"one delay")
		joint.recover(s.people[id])
		s.day = 7
		joint.process_day(s)
		check(s.story.chain.state == "활동 진행 중","resumed")
		joint.pending.success = 100
		joint.pending.growth = 100
		s.activities.rules.growth_limit = 100
		s.day = 8
		s.activities.reports.clear()
		joint.process_day(s)
		check(s.activities.reports.size()==2 and "경지" in s.activities.reports[1],"shared plus growth")
		check(s.journal.entries.jang.lines.back().event == s.story.chain.id and s.journal.entries.baek.lines.back().event == s.story.chain.id,"both journals")
	promise()
	b.activity = {"id":"escort","end":7}
	joint.process_day(s)
	check(s.story.chain.state=="연기" and "호위" in s.story.chain.reason,"busy")
	promise()
	b.rank = j.rank
	joint.process_day(s)
	check(s.story.chain.result=="취소" and "경지" in s.story.chain.reason,"rank")
	promise()
	j.alive = false
	joint.process_day(s)
	check(s.story.chain.result=="취소" and "사망" in s.story.chain.reason,"death")
	promise(false)
	s.day = 9
	joint.process_day(s)
	check(s.story.chain.result=="기한 초과" and "비급" in s.story.chain.reason,"manual deadline")
	promise()
	s.day = 9
	joint.process_day(s)
	check(s.story.chain.result=="항전 시점 미완료" and b.activity.end==10 and "기간" in s.story.chain.reason,"unfinished")
	promise()
	j.injured = true
	h.stock.wound_medicine = 2
	joint.rules.care.chance = 100
	joint.process_day(s)
	check("치료" in s.story.chain.reason and s.story.chain.state=="연기","care priority")
	joint.pending.success = 0
	s.day = 7
	s.activities.reports.clear()
	joint.process_day(s)
	check(s.activities.reports.size()==1 and "화진" in s.activities.reports[0] and "장무진" in s.activities.reports[0] and "실패" in s.activities.reports[0],"one care failure")

func activity_lines() -> void:
	for id in ["saber","reunion","retreat","escort","study","gather","heal"]:
		for ok in [true,false]:
			setup(7)
			var spec = s.activities.rules.events[id]
			var actor = s.people[spec.actor]
			visit(actor.id)
			spec.rare_chance = 0
			actor.stock.saber = 1
			actor.activity = {"id":id,"start":6,"end":7,"success":100 if ok else 0,"growth":0}
			s.activities._finish(s,actor)
			var expected: String = ("old" if id == "heal" else id) + ("_ok" if ok else "_fail")
			check(s.story.inbox[actor.id][0].kind == expected,"outcome " + expected)
			s.day = 8
			visit(actor.id)
			var text: String = s.visit.lines[0]
			check("{" not in text and "감사" not in text and "고맙" not in text and "좋은 결실" not in text,"unassisted " + expected)
			check(s.visit.lines.size() == 1 and s.story.spoken.any(func(line): return line.id.begins_with(actor.id+"."+expected+".")) and not s.story.spoken.any(func(line): return ".growth." in line.id),"no false advancement " + expected)
	for method in ["gift","swap","sale"]:
		setup()
		j.stock.rations = 1
		j.requests = [s.profiles.jang.requests.back().duplicate(true)]
		j.silver = 200
		s.inventory.saber = 1
		visit("jang")
		check(s.trade(method,"saber") == "","saber acquisition")
		j.activity = s.activities.plan(j,"saber",6)
		j.activity.success = 100
		j.activity.growth = 200
		s.activities.rules.growth_limit = 100
		s.day = 7
		s.activities._finish(s,j)
		s.day = 8
		visit("jang")
		check(s.story.words.sources.blade[method] in s.visit.lines[0],"saber source " + method)
		check(j.rank == "절정" and j.rank in s.visit.lines[1],"separate growth")
	setup(7)
	s.activities.rules.events.reunion.rare_chance = 100
	j.activity = s.activities.plan(j,"reunion",6)
	j.activity.success = 100
	j.activity.growth = 0
	s.activities._finish(s,j)
	visit("jang")
	check("백년영초" in s.visit.lines[1] and "선물" not in s.visit.lines[1],"autonomous acquisition")

func _initialize() -> void:
	activity_lines()
	dialogue()
	purchase()
	barter()
	lessons()
	print("Quality checks: %d, failures: %d" % [checks,failures])
	quit(0 if failures == 0 else 1)
