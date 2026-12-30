extends SceneTree

var shop := preload("res://scripts/shop_state.gd").new()
var joint
var b: Dictionary
var j: Dictionary
var h: Dictionary
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func setup(day: int = 6) -> void:
	shop.new_run(77,null,10)
	shop.day = day
	b = shop.people.baek
	j = shop.people.jang
	h = shop.people.hwa
	for p in shop.people.values():
		p.stock = {}
		p.requests = []
		p.available = 11
		p.history.clear()
	j.stock.basic_sword_manual = 1
	j.injured = false
	for event in shop.activities.rules.events.values():
		event.chance = 0
	joint = shop.activities.joint
	joint.rules.care.chance = 100
	joint.rules.mentor.chance = 0

func close() -> void:
	shop.open_shop()
	while not shop.current.is_empty():
		shop.finish_visit()

func care() -> void:
	setup()
	b.available = 6
	close()
	shop.next_day()
	joint.injure(b, 6, "중상")
	h.available = 7
	shop.open_shop()
	check(shop.current.id == "hwa" and joint.care_plan(shop).is_empty(), "missing medicine")
	shop.inventory.wound_medicine = 3
	check(shop.trade("gift","wound_medicine") == "", "shop gift")
	check(joint.care_plan(shop).target == "baek", "gift enables treatment")
	joint.rules.care.limit = 100
	joint.rules.care.success = 100
	joint.rules.care.growth = 100
	shop.activities.rules.growth_limit = 100
	shop.activities.rules.events.gather.chance = 100
	close()
	check(b.injury == "" and h.rank == "숙련 의원", "healed and doctor advanced")
	check(h.stock.wound_medicine == 0 and joint.contribution(shop) == 0, "consumed once, shop excluded")
	check(h.activity.is_empty() and h.history.size() == 1 and b.history.size() == 1, "no gathering on completion")
	var key: String = h.history[0].key
	check(is_same(h.history[0], b.history[0]), "shared event")
	for id in ["baek","hwa"]:
		check(shop.journal.entries[id].lines.back().event == key, "linked journal")
	shop.activities.close_day(shop)
	check(h.history.size() == 1 and h.stock.wound_medicine == 0, "no repeated resolution")
	b.available = 8
	shop.next_day()
	shop.open_shop()
	check(shop.current.id == "baek", "recovered visitor")

func recovery() -> void:
	setup()
	joint.injure(b, 6, "경상")
	joint.injure(j, 6, "중상")
	j.injured = true
	h.stock = {"hemostatic_powder":1,"wound_medicine":1}
	shop.day = 7
	check(joint.care_plan(shop).target == "jang", "prioritize saved days")
	var end: int = j.hurt_until
	joint.rules.care.success = 0
	close()
	check(j.hurt_until == end and j.injury == "중상" and j.injured, "no extension or old wound change")
	check(b.injury == "" and b.rank == "삼류", "natural recovery without rank loss")
	check(h.progress == 5 and h.stock.wound_medicine == 0, "failed attempt consumed medicine")
	for severity in ["경상","부상","중상"]:
		var bounds: Array = joint.rules.recovery_days[severity]
		for n in range(10):
			joint.injure(b, 6, severity)
			check(b.hurt_until >= 6 + bounds[0] and b.hurt_until <= 6 + bounds[1], "duration")
	setup()
	joint.injure(b,5,"위독")
	h.stock.wound_medicine = 1
	close()
	check(joint.care_plan(shop).is_empty() and shop.activities.busy(b, 99), "critical cannot recover naturally")
	shop.next_day()
	h.stock.century_herb = 1
	var ranks: Array = shop.activities.rules.paths.medical.ranks
	for i in range(4):
		h.rank = ranks[i]
		check(joint.care_plan(shop).success == [45,60,75,90][i], "critical rate")
	joint.rules.critical.success[3] = 100
	joint.rules.care.limit = 100
	close()
	check(b.injury == "" and h.stock.century_herb == 0, "critical treated")

func old_wound() -> void:
	setup()
	j.injured = true
	j.stock.wound_medicine = 2
	h.stock.wound_medicine = 2
	j.requests = [shop.profiles.jang.requests[0]]
	j.available = 6
	shop.activities.rules.events.heal.chance = 100
	check(joint.care_plan(shop).success == 55, "old wound bonus")
	h.rank = "신의"
	h.stock.century_herb = 1
	check(joint.care_plan(shop).success == 95, "cap")
	close()
	check(j.injured and h.stock.century_herb == 0 and j.stock.wound_medicine == 2, "no concurrent self care")
	check(is_same(j.activity,h.activity) and j.activity.end == 7, "two schedules")
	j.activity.success = 100
	j.available = 7
	h.available = 7
	shop.next_day()
	close()
	check(shop.total == 0 and not j.injured and j.requests.is_empty(), "joint return and obsolete request removed")
	check(not shop.journal.entries.has("hwa") and not "화진" in str(shop.activities.reports), "unknown doctor private")
	setup()
	j.injured = true
	j.stock.wound_medicine = 2
	shop.activities.rules.events.heal.chance = 100
	close()
	check(j.activity.id == "heal" and j.stock.wound_medicine == 0 and h.activity.is_empty(), "self treatment still available")

func teaching() -> void:
	setup()
	joint.rules.mentor.chance = 100
	j.injured = true
	shop.activities.rules.events.saber.chance = 100
	j.stock.saber = 1
	close()
	check(j.activity.success == 55 and is_same(b.activity,j.activity), "teaching penalty")
	j.activity.success = 100
	j.activity.growth = 100
	shop.activities.rules.growth_limit = 100
	b.progress = 20
	j.progress = 10
	shop.next_day()
	close()
	check(b.rank == "이류" and b.progress == 0 and j.rank == "일류" and j.progress == 10, "only student grows")
	check(j.activity.is_empty() and j.history.size() == 1, "no double action")
	shop.next_day()
	close()
	check(j.activity.id == "saber" and b.activity.is_empty(), "unique teaching")
	setup()
	joint.rules.mentor.chance = 100
	b.rank = j.rank
	close()
	check(joint.pending.is_empty(), "equal ranks")
	setup(9)
	joint.rules.mentor.chance = 100
	close()
	shop.next_day()
	check(shop.day == 10 and b.activity.end == 10 and b.history.is_empty(), "missed deadline")

func eligibility() -> void:
	setup()
	joint.injure(b,5,"부상")
	h.stock.hemostatic_powder = 1
	check(joint.care_plan(shop).is_empty(), "powder insufficient for wound")
	h.stock.wound_medicine = 1
	var ranks: Array = shop.activities.rules.paths.medical.ranks
	for i in range(4):
		h.rank = ranks[i]
		check(joint.care_plan(shop).success == [75,80,85,90][i], "normal rate")
	joint.injure(h,5,"부상")
	check(joint.care_plan(shop).is_empty(), "injured doctor")
	joint.recover(h)
	b.alive = false
	check(joint.care_plan(shop).is_empty(), "no living patient")
	setup()
	joint.injure(b,5,"경상")
	h.stock.hemostatic_powder = 1
	joint.rules.care.success = 0
	close()
	check(b.injury == "" and h.stock.hemostatic_powder == 0, "failed care on natural recovery day")
	setup()
	joint.rules.mentor.chance = 100
	b.alive = false
	close()
	check(joint.pending.is_empty(), "living student required")
	setup()
	joint.rules.mentor.chance = 100
	joint.rules.mentor.success = 100
	b.available = 6
	j.available = 6
	close()
	shop.activities.rules.growth_limit = 0.001
	shop.next_day()
	close()
	check(b.progress == 40 and j.progress == 0, "student experience")
	check(shop.journal.entries.baek.lines.back().event == shop.journal.entries.jang.lines.back().event, "teacher and student journal")
	check("장무진" in shop.journal.entries.baek.lines.back().text and "백운" in shop.journal.entries.jang.lines.back().text, "known names")

func contribution() -> void:
	setup(9)
	h.stock = {"hemostatic_powder":1,"wound_medicine":2,"century_herb":1}
	check(joint.contribution(shop) == 4, "capacity bound")
	h.alive = false
	check(joint.contribution(shop) == 0, "dead")
	h.alive = true
	h.rank = "신의"
	close()
	shop.next_day()
	check(shop.medical_contribution == 9, "day ten inventory snapshot")
	setup(9)
	h.stock.wound_medicine = 3
	j.injured = true
	close()
	shop.next_day()
	check(h.stock.wound_medicine == 1 and shop.medical_contribution == 0 and j.injured, "unfinished care")
	shop.new_run(77,null,10)
	check(shop.medical_contribution == 0 and shop.activities.joint.pending.is_empty(), "reset")

func _initialize() -> void:
	eligibility()
	care()
	recovery()
	old_wound()
	teaching()
	contribution()
	print("Interactions checks: %d, failures: %d" % [checks,failures])
	quit(0 if failures == 0 else 1)
