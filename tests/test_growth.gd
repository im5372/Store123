extends SceneTree
const Journey = preload("res://scripts/journey.gd")
var s := Journey.Shop.new()
var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func practice() -> void:
	s.new_run(5,null,10)
	var b: Dictionary = s.people.baek
	var h: Dictionary = s.people.hwa
	var j: Dictionary = s.people.jang
	var a := s.activities
	b.stock = {}
	for item in ["","iron_sword","steel_sword","clear_sword"]:
		if item != "":
			b.stock[item] = 1
		var plan := a.practice(b)
		check(plan.points=={"":3,"iron_sword":8,"steel_sword":12,"clear_sword":16}[item],"sword "+item)
		check(plan.items.size()<=1,"one weapon")
	b.stock.basic_sword_manual = 1
	check(a.practice(b).points==20,"manual stacks with one blade")
	j.stock = {}
	j.injured = true
	check(a.practice(j).points==1.5,"old wound")
	j.stock.saber = 1
	check(a.practice(j).points==5,"wounded saber")
	j.injured = false
	check(a.practice(j).points==10,"healthy saber")
	h.stock = {}
	check(a.practice(h).points==5,"reading")
	h.stock.wound_medicine = 1
	a.daily(s,h)
	check(h.stock.wound_medicine==1 and h.progress==10,"observation")
	a.rules.growth_limit = 0.001
	a.daily(s,b)
	a.daily(s,b)
	check(b.training.size()==1 and b.progress==20 and b.practice_days==1,"one session")
	s.day = 2
	a.daily(s,b)
	check(b.training.back().attempt and b.practice_days==0 and b.progress==40,"second day")
	check(s.journal.entries.is_empty() and a.reports.is_empty(),"unseen hidden")
	b.progress = 50
	check(a.growth_chance(b,25)==0.001,"configured limit")
	a.rules.growth_limit = 95
	check(a.growth_chance(b,25)==45,"progress bonus")
	b.progress = 100
	check(b.rank=="삼류" and a.growth_chance(b,70)==95,"no automatic advance")
	b.practice_days = 1
	a.rules.growth_limit = 100
	a._growth(s,b,100,{"id":"mentor"})
	check(b.progress==0 and b.practice_days==0 and b.rank=="이류","special resets both")
	for field in ["alive","hurt_until","activity"]:
		var previous = b[field]
		b[field] = {"alive":false,"hurt_until":5,"activity":{"id":"escort"}}[field]
		s.day = 3
		a.daily(s,b)
		check(b.last_practice==2,"blocked "+field)
		b[field] = previous
	s.day = 10
	a.daily(s,b)
	check(b.last_practice==2,"invasion lock")

func special() -> void:
	s.new_run(9,null,10)
	var a := s.activities
	a.rules.growth_limit = 0.001
	var b: Dictionary = s.people.baek
	for kind in a.growth.miss:
		b.progress = 0.0
		var event := {"id":kind}
		if kind in ["우승","입상"]:
			event = {"id":"tournament","result":kind}
		if kind in ["small_elixir","great_elixir","millennium_ginseng"]:
			event = {"id":"retreat","cost":{kind:1}}
		if kind in ["care","serious"]:
			event = {"id":"care","condition":"중상" if kind=="serious" else "경상"}
		a._growth(s,b,50,event)
		a._growth(s,b,50,event)
		check(b.progress==a.growth.miss[kind],"single missed breakthrough "+kind)
	b.progress = 95
	a._growth(s,b,0,{"id":"tournament","result":"탈락"},"",true)
	check(b.progress==100 and not b.training.back().attempt,"eliminated")
	b.progress = 0
	b.alive = false
	a._growth(s,b,50,{"id":"mentor"})
	check(b.progress==0,"dead")

func support() -> void:
	for method in ["sale","gift","swap"]:
		s.new_run(1,null,10)
		var b: Dictionary = s.people.baek
		b.stock = {"rations":1}
		b.weapon_peak = 0
		b.silver = 500
		b.requests = [{"options":{"iron_sword":1},"line":"검"}]
		s.story.register(s,b,b.requests[0])
		s.queue = ["baek"]
		s._receive()
		if method=="swap":
			s.visit.offer = {"give":"iron_sword","take":"rations"}
		check(s.trade(method,"iron_sword")=="" and b.progress==8,"trade "+method)
		s.activities.daily(s,b)
		var record: Dictionary = b.training.back()
		check(b.progress==16 and record.used=={"iron_sword":1} and record.support.size()==1 and record.support[0].method==method,"actual use "+method)
		b.stock.steel_sword = 1
		s.day = 2
		s.activities.daily(s,b)
		check(b.training.back().support.is_empty(),"no attribution to unused sword")

func migration() -> void:
	var folder := "user://growth-test-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var slot := Journey.new()
	slot.directory = folder
	slot.start(89,"none",null,10)
	var b: Dictionary = slot.state.people.baek
	for key in ["progress","last_practice","practice_days","sources","training"]:
		b.erase(key)
	b.bonus = 20
	check(slot.save() and slot.resume(),"old slot")
	b = slot.state.people.baek
	check(not b.has("bonus") and is_equal_approx(slot.state.activities.growth_chance(b,25),50),"old bonus once")
	slot.state.activities.daily(slot.state,b)
	var snapshot := b.duplicate(true)
	check(slot.save() and slot.resume(),"save growth")
	slot.state.activities.daily(slot.state,slot.state.people.baek)
	check(snapshot==slot.state.people.baek,"no repeated day")
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)

func _initialize() -> void:
	practice()
	special()
	support()
	migration()
	print("Growth checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
