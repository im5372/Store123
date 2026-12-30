extends SceneTree
const Journey = preload("res://scripts/journey.gd")
const Discovery = preload("res://scripts/discovery.gd")
const Viewer = preload("res://scripts/archive_screen.gd")
var j := Journey.new()
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func meet(id: String) -> Dictionary:
	var s := j.state
	s.queue = [id]
	s._receive()
	return s.people[id]

func give(p: Dictionary,item: String,method := "gift") -> void:
	var s := j.state
	s.receive_item(p,item,method,s.pending_request(p,item),s.economy.equipment(p),{"bonus":false})

func exercise() -> void:
	check(j.start(3,"none",null,10),"new run")
	var s := j.state
	var b := meet("baek")
	b.stock = {"iron_sword":1}
	s.inventory.rations = 1
	check(s.trade("gift","rations")=="" and j.save() and j._profile().item_discoveries.is_empty(),"handoff only")
	s.inventory.steel_sword = 1
	check(s.trade("gift","steel_sword")=="" and j.save(),"equip")
	var original := s.run_id
	check(j.item_notices.size()==1 and j.item_notices.front().kind=="replace","first notice")
	j.item_notices.clear()
	check(j.save() and j.resume() and j.item_notices.is_empty(),"no repeat")
	s = j.state
	b = s.people.baek
	s.activities.daily(s,b)
	s.day+=1
	s.activities.daily(s,b)
	s.day = s.activities.contest_day
	s.activities.morning(s)
	s.activities._contest(s,b)
	check(j.save() and j.item_notices.size()==2,"training and tournament")
	var index: Dictionary = j._profile().item_discoveries
	check(index.size()==3 and index["baek/steel_sword/daily"].count==2,"same item multiple uses")
	check(j.start(5,"none",null,10) and j._profile().history.is_empty(),"abandon")
	b = meet("baek")
	b.stock = {"iron_sword":1}
	give(b,"steel_sword","sale")
	check(j.save() and j.item_notices.is_empty(),"no second notice")
	var d: Dictionary = j._profile().item_discoveries["baek/steel_sword/replace"]
	check(d.count==2 and d.run==original and d.method=="gift","persistent first evidence")

func joint_cases() -> void:
	for interrupted in [false,true]:
		check(j.start(3,"none",null,10),"mentor run")
		var s := j.state
		var teacher := meet("jang")
		teacher.stock.clear()
		s.people.hwa.stock.clear()
		s.day=6
		give(teacher,"basic_sword_manual","swap")
		var joint = s.activities.joint
		joint.rules.mentor.chance=100
		joint.process_day(s)
		check(j.save() and j.item_notices.is_empty(),"not at lesson start")
		s.day=7
		joint.pending.success=100
		if interrupted:
			joint.injure(s.people.baek,7,"중상")
		joint.process_day(s)
		check(j.save() and j.item_notices.size()==int(not interrupted),"actual lesson only")
		if not interrupted:
			check(j.item_notices.front().method=="swap","swap source")
	check(j.start(3,"none",null,10),"treatment run")
	var s := j.state
	var b := meet("baek")
	s.activities.joint.injure(b,1,"중상")
	give(b,"wound_medicine","delivery")
	check(j.save() and j.item_notices.front().activity_id=="aid","treatment")
	var h: Dictionary = s.people.hwa
	h.stock.clear()
	give(h,"hemostatic_powder","delivery")
	s.activities.daily(s,h)
	check(j.save() and not j._profile().item_discoveries.values().any(func(d):return d.owner=="hwa"),"unmet stays private")

func paths() -> void:
	for method in ["sale","swap","delivery"]:
		check(j.start(3,"none",null,10),"route run")
		var s := j.state
		s.world.events.clear()
		var b := meet("baek")
		b.stock={"iron_sword":1}
		b.silver=500
		s.inventory.steel_sword=1
		if method=="delivery":
			check(s.delivery.dispatch(s,"baek","urgent",{"steel_sword":1}),"scheduled")
			s.day+=1
			s.delivery.morning(s)
		else:
			if method=="swap":
				s.visit.offer={"give":"steel_sword","take":"iron_sword"}
			check(s.trade(method,"steel_sword")=="",method)
		var e: Dictionary = b.item_effects.back()
		check(e.method==method and e.receipt!="" and e.public_use.kind=="replace","receipt "+method)
		check(j.save() and j.item_notices.is_empty(),"already known "+method)

func viewer_test() -> void:
	check(j.start(3,"none",null,10),"last run")
	var s := j.state
	var b := meet("baek")
	b.stock.clear()
	s.inventory.clear_sword=1
	check(s.trade("gift","clear_sword")=="" and j.save(),"archive trade")
	var ui := preload("res://scenes/main.tscn").instantiate()
	ui.journey = j
	root.add_child(ui)
	await process_frame
	check("•" in ui.menu_button.text and j.item_notices.is_empty(),"notice displayed")
	ui._lobby_book("baek")
	await process_frame
	check(ui.records.get_global_rect().end.x<=1280,"journal bounds")
	var archive := Viewer.new()
	ui.add_child(archive)
	archive.setup(ui)
	archive.open(archive.discoveries.bind("baek",true))
	var viewer = ui.get_child(-1)
	await process_frame
	await process_frame
	check(viewer.page.get_global_rect().end.x<=1280 and viewer.page.get_global_rect().end.y<=720,"discovery bounds")
	var labels := ""
	for label in viewer.page.find_children("*","Label",true,false):
		labels+=label.text
	check("이번 여정" in labels and "이전 여정" in labels and "장무진" not in labels,"separate knowledge")
	viewer.open(viewer.person.bind("baek"))
	await process_frame
	check(viewer.page.get_global_rect().end.y<=720,"ending tab bounds")
	viewer.discoveries("baek")
	await process_frame
	check(viewer.page.get_global_rect().end.y<=720,"archive tab bounds")
	viewer.back()
	viewer.open(viewer.example.bind(viewer.profile.item_discoveries["baek/steel_sword/replace"]))
	await process_frame
	check(viewer.page.get_global_rect().end.y<=720,"example bounds")
	viewer.back()
	viewer.back()
	check(ui.shop_margin.visible and ui.reading,"journal return")
	s.current={}
	s.queue=[]
	s.opened=true
	s.day=int(s.config.invasion_day)-1
	s.next_day()
	s.start_defense()
	check(j.save() and j._profile().history.size()==1,"completion")
	var profile := j._profile()
	var report: Dictionary = profile.history.front().report
	var past := Viewer.new()
	past.setup(ui)
	var lines := past.timeline(report)
	check(lines.any(func(line):return "청명검" in line and "새 장비" in line),"historic usage")
	past.free()
	profile.erase("item_discoveries")
	for e in report.roster.baek.item_effects:
		e.erase("public_use")
		e.erase("evaluated")
	Discovery.migrate(profile,s.catalog)
	check(profile.item_discoveries.has("baek/clear_sword/equip"),"legacy evidence")
	report.journal.clear()
	for e in report.roster.baek.item_effects:
		e.erase("public_use")
		e.erase("evaluated")
	Discovery.migrate(profile,s.catalog)
	check(profile.item_discoveries.is_empty(),"insufficient evidence")
	ui.free()

func run() -> void:
	j.directory = "user://discovery-%d"%Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(j.directory)
	exercise()
	joint_cases()
	paths()
	await viewer_test()
	for file in DirAccess.get_files_at(j.directory):
		DirAccess.remove_absolute(j.directory.path_join(file))
	DirAccess.remove_absolute(j.directory)
	print("Discovery checks: %d, failures: %d"%[checks,failures])
	quit(int(failures>0))
