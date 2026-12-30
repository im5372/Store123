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
var folder := "user://special-%d" % Time.get_ticks_usec()

func slot() -> Journey:
	var j := Journey.new()
	j.directory = folder
	return j

func _initialize() -> void:
	call_deferred("run")

func press(parent: Node, caption: String) -> void:
	for b in parent.find_children("*","Button",true,false):
		if b.text==caption:
			b.pressed.emit()
			return
	check(false,"missing "+caption)

const Route = preload("res://scripts/route_data.gd")

func read_route() -> Route:
	var route := Route.new()
	route.build(s)
	return route

func play_to(target: int) -> void:
	while s.day<target:
		s.open_shop()
		while not s.current.is_empty():
			s.finish_visit()
		s.next_day()

func stock() -> void:
	for kind in ["medicine","arms"]:
		var added := {}
		for seed_value in range(1,13):
			s.new_run(seed_value,null,10)
			var plain := preload("res://scripts/shop_state.gd").new()
			plain.new_run(seed_value,null,10)
			var book = s.specials
			check(book.reserve(s,2,kind),"book market")
			plain.opened = true
			s.opened = true
			plain.next_day()
			s.next_day()
			var e = book.at(2)
			check(e.status=="개최 중" and e.executed and e.stock.size()<=2,"market execution")
			check(plain.rng.state==s.rng.state and plain.world.quotes==s.world.quotes,"rng and price")
			var expected = plain.supplier_stock.duplicate()
			for id in e.stock:
				added[id] = true
				check(s.catalog[id].supplier_eligible and not plain.new_today.has(id),"eligible distinct")
				check(s.catalog[id].category in book.rules.events[kind].categories,"category")
				expected[id] = expected.get(id,0)+e.stock[id]
			book.morning(s)
			check(s.supplier_stock==expected and s.silver==plain.silver,"no duplicate or free purchase")
		check(added.size()>=2 and not added.has("century_herb") and not added.has("clear_sword"),"pool")

func invite(injured: bool) -> void:
	s.new_run(3,null,10)
	var book = s.specials
	check(not book.reserve(s,2,"invite","jang"),"unknown")
	s.open_shop()
	var p = s.current
	p.available = 2
	var favor = p.favor
	check(book.reserve(s,2,"invite",p.id),"met")
	while not s.current.is_empty():
		s.finish_visit()
	p.activity = {}
	if injured:
		s.activities.joint.injure(p,1,"중상")
	check(s.next_day(),"advance")
	if injured:
		check(book.records[0].status=="취소됨" and book.records[0].reason!="","cancel")
		check(book.remaining(3)==1 and book.reserve(s,3,"arms"),"refund")
		return
	s.open_shop()
	var hits := 0
	while not s.current.is_empty():
		if s.current.id==p.id:
			hits += 1
			check("인연 초청" in s.visit.purposes and favor==p.favor,"no free favor")
		s.finish_visit()
	check(hits==1 and book.at(2).executed and book.at(2).status=="완료","one actual visit")
	check(not book.reserve(s,4,"medicine"),"spent with no trade")

func screens(j: Journey) -> void:
	var ui := preload("res://scenes/main.tscn").instantiate()
	ui.journey = j
	root.add_child(ui)
	await process_frame
	press(ui.lobby,"강호여정도")
	var v = ui.route_view
	check(v.booking.disabled and v.restriction.visible,"today blocked")
	v.jump(5)
	press(v,"특별 일정 등록")
	var editor = v.get_child(-1)
	press(editor,"인연 초청")
	check(editor.save.disabled,"no strangers")
	press(editor,"약재 장날")
	press(editor,"일정 등록")
	await process_frame
	check(ui.lobby.schedule.any(func(line):return "약재 장날" in line),"lobby schedule")
	check(v.data.days[5].any(func(row):return row.title=="무림대회"),"public event retained")
	var resumed := slot()
	check(resumed.resume() and resumed.state.specials.at(5).kind=="medicine","autosave")
	press(v,"점주수첩")
	var notes = ui.get_child(-1)
	check(notes.list.get_child(0).text.contains("약재 장날") and s.notebook.plans.is_empty(),"separate notebook")
	press(notes,"돌아가기")
	await process_frame
	press(v,"예약 변경 및 취소")
	editor = v.get_child(-1)
	press(editor,"병장기 장날")
	press(editor,"예약 변경")
	await process_frame
	check(s.specials.at(5).kind=="arms","edit")
	press(v,"예약 변경 및 취소")
	press(v.get_child(-1),"예약 취소")
	await process_frame
	check(s.specials.at(5).is_empty() and s.day==1 and s.silver==300,"free cancel")
	ui.queue_free()
	await process_frame

func real_visit() -> void:
	s.new_run(3,null,10)
	s.open_shop()
	var p = s.current
	var d: int = p.available
	check(s.specials.reserve(s,d,"invite",p.id),"natural date")
	play_to(d)
	s.open_shop()
	while not s.current.is_empty():
		s.finish_visit()
	var result = s.specials.records[0]
	check(result.executed or result.reason!="","invited or actual conflict")
	check(p.visits.filter(func(v):return v.day==d).size()<=1,"unique")

func invitation_resume(j: Journey) -> void:
	check(j.start(3,"none",null,10),"start invitation")
	s = j.state
	s.open_shop()
	var p = s.current
	p.available = 2
	check(s.specials.reserve(s,2,"invite",p.id),"book for resume")
	while not s.current.is_empty():
		s.finish_visit()
	check(s.next_day() and j.save(),"save before open")
	j = slot()
	check(j.resume(),"load before open")
	s = j.state
	s.open_shop()
	check(j.save(),"save while serving")
	j = slot()
	check(j.resume(),"load while serving")
	s = j.state
	s.open_shop()
	while not s.current.is_empty():
		s.finish_visit()
	check(s.people[p.id].visits.filter(func(v):return v.day==2).size()==1,"no repeat after resume")
	check(s.specials.at(2).executed and s.specials.remaining(3)==0,"used once on resume")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	real_visit()
	stock()
	invite(false)
	invite(true)
	var j := slot()
	invitation_resume(j)
	j = slot()
	check(j.start(3,"none",null,10),"new run")
	s = j.state
	var old := j.snapshot().duplicate(true)
	old.systems.erase("specials")
	var prev := slot()
	check(prev._restore(old) and prev.state.specials.records.is_empty(),"legacy")
	var book = s.specials
	check(not book.reserve(s,1,"arms") and not book.reserve(s,10,"arms"),"today and invasion")
	check(book.reserve(s,5,"medicine") and not book.reserve(s,2,"arms"),"one per segment")
	check(book.reserve(s,4,"arms","",5) and book.at(5).is_empty(),"move")
	check(book.reserve(s,6,"medicine") and not book.reserve(s,7,"arms","",4),"no overbook")
	check(book.cancel(s,4) and book.reserve(s,2,"arms"),"cancel and reuse")
	check(j.save(),"save")
	j = slot()
	check(j.resume() and j.state.specials.records==book.records,"resume booking")
	s = j.state
	play_to(2)
	check(not s.specials.cancel(s,2),"locked")
	var inventory = s.supplier_stock.duplicate()
	check(j.save(),"save after market")
	j = slot()
	check(j.resume(),"resume market")
	s = j.state
	s.specials.morning(s)
	check(s.supplier_stock==inventory and s.specials.remaining(3)==0,"no replay")
	check(read_route().days[2].any(func(r):return r.origin=="특별 일정"),"calendar")
	play_to(10)
	var report = s.start_defense()
	var viewer = preload("res://scripts/archive_screen.gd").new()
	viewer.endings = s.defense.endings
	check(viewer.timeline(report).filter(func(line):return "특별 일정" in line).size()==2,"timeline")
	viewer.free()
	check(j.save() and j._profile().history.back().report.special_schedules==s.specials.records,"archive")
	check(j.start(3,"none",null,10) and j.state.specials.records.is_empty(),"reset")
	s = j.state
	await screens(j)
	s.config.invasion_day = 30
	for d in [2,6,11,16,21,26]:
		check(s.specials.reserve(s,d,"arms"),"expanded segment")
	check(not s.specials.reserve(s,30,"arms"),"final lock")
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Special checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
