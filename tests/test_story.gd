extends SceneTree

var s := preload("res://scripts/shop_state.gd").new()
var b: Dictionary
var j: Dictionary
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func setup() -> void:
	s.new_run(77,null,10)
	s.day = 6
	b = s.people.baek
	j = s.people.jang
	for p in s.people.values():
		p.requests = []
		p.stock = {}
		p.available = 11
	j.injured = false
	j.stock.rations = 1
	j.silver = 100
	for event in s.activities.rules.events.values():
		event.chance = 0
	s.activities.joint.rules.mentor.chance = 100
	s.activities.joint.rules.care.chance = 0

func close() -> void:
	s.open_shop()
	while not s.current.is_empty():
		s.finish_visit()

func supported(method: String, success: bool) -> void:
	setup()
	b.available = 6
	b.stock.hemostatic_powder = 1
	s.unit_costs.hemostatic_powder = [null,null,8]
	j.available = 6
	close()
	check(s.story.waiting() and not s.activities.joint.taught,"promise before activity")
	var chain := s.story.chain
	check(j.requests.front().state == "미충족", "manual requested")
	s.next_day()
	s.open_shop()
	check(s.current.id == "jang" and s.visit.urgent and s.needs().basic_sword_manual == 1,"urgent request")
	check("물품 교환" in s.visit.purposes and "기초검법" in s.visit.ask,"barter and request")
	check(s.trade(method,"basic_sword_manual") == "", "provide via " + method)
	check(chain.state == "준비 완료" and chain.support.method == method and chain.support.by == "점주","real support")
	check(s.visit.trades.back().event == chain.id and j.requests.is_empty(),"linked acquisition")
	close()
	check(chain.start == 7 and chain.end == 8 and j.activity.key == chain.id,"shared schedule")
	j.activity.success = 100 if success else 0
	s.next_day()
	close()
	check(chain.result == ("성공" if success else "실패") and j.stock.basic_sword_manual == 1,"result and retained book")
	s.next_day()
	b.available = 9
	s.open_shop()
	check(s.current.id == "baek" and s.visit.lines.size() == 2,"followup visit")
	check("무공 지도" in s.visit.lines[0] and "기초검법" in s.visit.lines[1],"result and indirect thanks")
	check(s.story.words.sources.manual[method] in s.visit.lines[1],"manual source " + method)
	check(s.journal.entries.baek.lines.back().event == chain.id and chain.thanked,"journal")
	check(s.inventory.hemostatic_powder == (4 if success else 3), "reward requires success")
	if success:
		check(b.stock.hemostatic_powder == 0, "reward debits owned stock")
		check(s.unit_costs.hemostatic_powder==[null,null,8,null],"reward has no purchase basis")
	var before: int = s.story.inbox.baek.size()
	s.story.notify("baek",chain.id+"thanks","thanks",{},chain.id)
	check(before == s.story.inbox.baek.size(),"no requeue")
	for note in s.story.inbox.baek:
		check(note.kind not in ["success","failure","thanks"], "no duplicate delivery")

func guards() -> void:
	setup()
	s.activities.joint.rules.mentor.chance = 0
	b.available = 6
	close()
	check(s.story.chain.is_empty() and s.story.inbox.baek.is_empty(),"no false promise")
	s.next_day()
	b.available = 7
	close()
	check(s.total == 0,"no empty visits")
	setup()
	j.stock.basic_sword_manual = 1
	close()
	check(s.activities.joint.taught and j.requests.is_empty(),"owned book")
	s.next_day()
	close()
	check(s.story.chain.support.is_empty(),"no invented support")
	for note in s.story.inbox.baek:
		check(note.kind != "thanks","no invented thanks")
	setup()
	close()
	var req: Dictionary = j.requests.front()
	s.inventory.erase("basic_sword_manual")
	s.next_day()
	s.open_shop()
	check(s.current.id == "jang","request even without inventory")
	close()
	for n in range(2):
		s.next_day()
		close()
	check(s.story.chain.result == "기한 초과" and req.state == "취소" and j.requests.is_empty(),"deadline")
	setup()
	close()
	s.next_day()
	s.activities.joint.injure(b,6,"중상")
	close()
	check(s.story.chain.result == "취소" and j.requests.is_empty(),"unavailable")

func needs() -> void:
	setup()
	s.activities.joint.rules.mentor.chance = 0
	j.injured = true
	j.available = 6
	var r: Dictionary = s.profiles.jang.requests[0].duplicate(true)
	s.story.register(s,j,r)
	j.requests.append(r)
	s.inventory.wound_medicine = 2
	s.open_shop()
	s.trade("gift","wound_medicine")
	check(r.state == "일부 충족" and s.needs().wound_medicine == 1,"partial")
	close()
	s.next_day()
	j.available = 7
	s.open_shop()
	check(s.needs().wound_medicine == 1,"remaining next visit")
	s.trade("gift","wound_medicine")
	check(r.state == "물품 확보" and j.injured,"acquired not healed")
	s.activities.rules.events.heal.chance = 100
	close()
	j.activity.success = 0
	s.next_day()
	close()
	check(r.state == "종료" and j.requests.front().uid != r.uid,"fresh request after failure")
	setup()
	s.activities.joint.injure(b,5,"중상")
	s.story.sync_patients(s)
	var patient: Dictionary = b.care_request
	check(patient.state == "미충족" and patient.owner == "hwa","injury requests medicine")
	s.activities.joint.recover(b)
	s.story.sync_patients(s)
	check(patient.state == "해결" and s.people.hwa.requests.is_empty(),"natural recovery clears request")

func speech() -> void:
	setup()
	var greetings := []
	for p in s.people.values():
		s.current = p
		for favor in [20,40,80]:
			p.favor = favor
			var greeting := s.story._say(s,"first",{"name":s.profiles[p.id].name})
			check(s.profiles[p.id].name in greeting and "{" not in greeting, "name substitution")
			var address := greeting.split(",")[0]
			check(address not in greetings, "distinct relation tone")
			greetings.append(address)
		greetings.clear()
	for outcome in ["입상","탈락"]:
		setup()
		s.day = 5
		s.activities.tournament = {"weapon":"iron_sword","result":"","reason":""}
		s.activities.rules.tournament.weapons.iron_sword = [0,100,0] if outcome == "입상" else [0,0,100]
		close()
		var news := false
		for note in s.story.inbox.baek:
			if note.key == "contest":
				news = outcome == note.data.result and note.kind == ("placed" if outcome == "입상" else "lost")
		check(news, "contest speech follows result")
		s.next_day()
		close()
		check(s.story.waiting(), "contest result does not gate promise")

func _initialize() -> void:
	speech()
	for action in ["gift","sale","swap"]:
		supported(action,action != "sale")
	guards()
	needs()
	print("Story checks: %d, failures: %d" % [checks,failures])
	quit(0 if failures == 0 else 1)
