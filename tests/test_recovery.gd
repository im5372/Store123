extends SceneTree

var s := preload("res://scripts/shop_state.gd").new()
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


const Journey = preload("res://scripts/journey.gd")
var folder := "user://recovery-%d" % Time.get_ticks_usec()

func slot() -> Journey:
	var j := Journey.new()
	j.directory = folder
	return j

func _initialize() -> void:
	call_deferred("run")

func patient(severity: String,end: int) -> Dictionary:
	s.new_run(4,null,10)
	s.world.events.clear()
	s.day = 6
	var p: Dictionary = s.people.baek
	p.stock.clear()
	p.requests.clear()
	s.queue = ["baek"]
	s._receive()
	s.activities.joint.injure(p,s.day,severity)
	p.hurt_until = end
	return p

func direct() -> void:
	for row in [["경상","hemostatic_powder",7,6],["부상","wound_medicine",9,7],["중상","wound_medicine",10,9],["중상","century_herb",10,7]]:
		var p = patient(row[0],row[2])
		var item: String = row[1]
		s.inventory[item] = 2
		check(s.trade("gift",item)=="" and p.hurt_until==row[3],"shorten "+row[0])
		check(p.favor==35 and not p.stock.has(item),"one bonus and consumed")
		check(s.trade("gift",item)=="" and p.stock[item]==1 and p.favor==35,"duplicate stock")
	var p = patient("위독",-1)
	s.inventory.century_herb = 2
	var joint = s.activities.joint
	s.people.hwa.stock = {"century_herb":1}
	var base = joint._patient_plan(s,p).success
	s.trade("gift","century_herb")
	check(p.favor==42 and p.hurt_until==-1 and p.injury=="위독","stabilization only")
	check(joint._patient_plan(s,p).success==base+10,"physician benefit")
	joint.rules.care.chance = 100
	joint._start(s)
	s.trade("gift","century_herb")
	check(p.stock.century_herb==1 and p.favor==42,"no double treatment")
	joint.pending.success = 100
	joint._finish(s)
	check(p.injury=="" and s.people.hwa.stock.century_herb==0,"doctor required")
	p = patient("부상",9)
	s.inventory.hemostatic_powder = 1
	s.trade("gift","hemostatic_powder")
	check(p.stock.hemostatic_powder==1 and p.hurt_until==9,"wrong drug")
	p = patient("경상",6)
	s.trade("gift","hemostatic_powder")
	check(not s.activities.busy(p,6),"last day relief")

func shipping() -> void:
	var j := slot()
	check(j.start(3,"none",null,10),"start")
	s = j.state
	s.world.events.clear()
	s.day = 6
	s.world.morning(s)
	s.guild.buy(s,"person","baek")
	var p = s.people.baek
	s.activities.joint.injure(p,5,"부상")
	p.hurt_until = 9
	s.inventory.wound_medicine = 1
	check(s.delivery.dispatch(s,"baek","urgent",{"wound_medicine":1}) and p.hurt_until==9,"no early effect")
	s.opened = true
	s.next_day()
	check(p.hurt_until==7 and s.activities.busy(p,7) and p.favor==35,"arrival")
	check(j.save() and j.resume(),"save aid")
	s = j.state
	p = s.people.baek
	s.opened = true
	s.activities.close_day(s)
	check(not s.activities.busy(p,8) and p.has("aid_thanks") and p.favor==35,"early return")
	check(s.journal.ledger(s).baek.lines.filter(func(l):return l.source=="치료").size()==2,"journal")
	while not s.invasion_reached():
		s.opened = true
		s.next_day()
	s.people.hwa.stock.clear()
	s.start_defense()
	check(j.save(),"store result")
	var r = j._profile().history.back().report
	check(r.health.size()==2 and r.health[0].support.method=="delivery","archived health")
	s.defense.rules.medical[0]=999
	check(r.criteria.medical[0]==6,"frozen criteria")
	var screen := preload("res://scripts/archive_screen.gd").new()
	screen.endings = s.defense.endings
	check(screen.timeline(r).any(func(t):return "아물었다" in t),"review")
	screen.free()
	for delayed in [true,false]:
		s.new_run(4,null,10)
		s.world.events.clear()
		s.guild.buy(s,"person","baek")
		p = s.people.baek
		s.activities.joint.injure(p,1,"부상")
		p.hurt_until = 5
		s.inventory.wound_medicine = 1
		if delayed:
			s.world.schedule(s,"road",2)
			s.delivery.rules.road = {"normal":0,"delay":100,"loss":0,"extra_days":1}
		s.delivery.dispatch(s,"baek","urgent",{"wound_medicine":1})
		if not delayed:
			s.activities.joint.recover(p)
		s.opened = true
		s.next_day()
		if delayed:
			check(p.hurt_until==5,"delay")
			s.opened = true
			s.next_day()
			check(p.aid.day==3 and p.hurt_until==3,"actual date")
		else:
			check(p.stock.wound_medicine==1 and not p.has("aid") and s.journal.announcements.is_empty(),"already healed")

func readiness() -> void:
	s.new_run(7,null,10)
	s.people.hwa.stock = {"century_herb":9,"rations":17}
	s.people.hwa.rank = "신의"
	for stage in ["unknown","guild","met","outdated"]:
		if stage=="guild":
			s.guild.buy(s,"person","hwa")
		if stage=="met":
			s.queue=["hwa"]
			s._receive()
		if stage=="outdated":
			s.people.hwa.stock.clear()
			s.people.hwa.rank = "명의"
			s.day += 1
		var before := var_to_bytes(s.journal.entries)
		var panel = preload("res://scripts/defense_detail.gd").new()
		root.add_child(panel)
		panel.build(s)
		var captions := ""
		for label in panel.find_children("*","Label",true,false):
			captions += label.text
		check(before==var_to_bytes(s.journal.entries),"read only")
		if stage in ["unknown","guild"]:
			check(not "백년영초 9개" in captions and not "17개" in captions,"private stock")
		else:
			check("백년영초 9개" in captions and "17개 (제1일)" in captions and "신의 (제1일)" in captions,"confirmed snapshot")
		panel.free()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	readiness()
	direct()
	shipping()
	s.new_run(3,null,10)
	s.day = int(s.config.invasion_day)-1
	for p in s.people.values():
		p.stock.clear()
	s.people.hwa.stock.century_herb=5
	s.inventory.rations=20
	s.people.baek.stock.rations=2
	s.opened=true
	s.next_day()
	var r = s.start_defense()
	check(r.roster.hwa.value==20 and r.roster.hwa.capacity==4 and r.medicine==4,"capacity")
	check(r.provisions==2 and r.supply_grade==0,"warehouse excluded")
	for old in [false,true]:
		var panel = preload("res://scripts/defense_detail.gd").new()
		root.add_child(panel)
		if old:
			r.erase("criteria")
		panel.build(null,r)
		check(panel.find_children("*","ProgressBar",true,false).size()==(0 if old else 2),"legacy view")
		panel.free()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Recovery checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
