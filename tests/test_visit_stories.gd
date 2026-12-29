extends SceneTree

const Journey = preload("res://scripts/journey.gd")
var j := Journey.new()
var checks := 0
var failures := 0
var s

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func meet(id: String) -> void:
	s.queue=[id]
	s._receive()

func setup() -> void:
	check(j.start(3,"none",false),"fresh")
	s=j.state
	s.world.events.clear()
	s.people.baek.stock.clear()
	s.people.jang.stock.clear()
	s.people.hwa.stock.clear()
	s.people.jang.injured=false
	meet("jang")
	check(not s.story.special.waiting(s),"ordinary")
	meet("baek")
	s.inventory.steel_sword=1
	check(s.trade("gift","steel_sword")=="","real gift")
	s.day=4
	meet("baek")
	check(s.story.episodes.challenge.variant=="supported","actual equip")
	s.current={}
	s.visit={}
	s.day=5
	s.world.morning(s)
	s.activities.morning(s)
	s.activities._contest(s,s.people.baek)
	s.world.major.close_day(s)
	s.day=6
	s.world.morning(s)
	s.people.baek.available=6
	s.people.jang.available=7
	s.people.hwa.available=7
	s.open_shop()
	check(s.current.id=="baek" and s.visit.options.size()==3 and s.queue.count("baek")==0,"special visitor")
	check(s.story.episodes.direction.variant==s.activities.tournament.result,"actual result")

func branches() -> void:
	setup()
	check(j.save() and j.resume(),"pending resume")
	s=j.state
	check(s.story.special.waiting(s) and not s.story.special.answer(s,"bad"),"invalid option")
	check(s.story.special.answer(s,"teacher") and not s.story.special.answer(s,"own"),"one answer")
	check(j.save() and j.resume(),"chosen resume")
	s=j.state
	check(s.story.episodes.direction.choice=="teacher" and not s.story.special.waiting(s),"choice persisted")
	s.day=7
	meet("jang")
	check(s.story.waiting() and s.story.episodes.lesson.variant=="book","book required")
	check(s.story.chain.result=="" and not s.activities.joint.taught,"no instant success")
	s.inventory.basic_sword_manual=1
	check(s.trade("gift","basic_sword_manual")=="","supply")
	s.activities.joint.process_day(s)
	check(s.activities.joint.pending.id=="mentor","lesson starts")
	s.day=8
	s.activities.rules.growth_limit=100
	s.activities.joint.pending.growth=200
	s.activities.joint.pending.success=100
	s.activities.joint.process_day(s)
	check(s.story.chain.result=="성공" and s.people.jang.stock.basic_sword_manual==1,"actual success")
	s.story.special.close(s)
	s.current={}
	s.day=9
	s.next_day()
	var finale: Dictionary = s.start_defense()
	check(finale.roster.baek.has("story_note") and finale.episodes.direction.outcome=="성공","real teaching and breakthrough")
	check(finale.roster.baek.ending==s.defense.personal("baek",finale.roster.baek,finale),"existing ending")
	setup()
	s.story.special.answer(s,"basics")
	s.people.baek.stock.small_elixir=1
	s.activities.joint.rules.mentor.chance=0
	s.finish_visit()
	check(s.people.baek.stock.small_elixir==1 and s.story.episodes.direction.activity=="daily","free practice")
	s.day=8
	meet("baek")
	check(s.visit.scene=="practice","practice sequel")
	setup()
	s.story.special.answer(s,"own")
	s.activities.joint.rules.mentor.chance=0
	s.activities.rules.events.escort.chance=0
	s.finish_visit()
	s.day=8
	meet("baek")
	check(s.visit.scene=="journey","own path")
	setup()
	s.story.special.answer(s,"teacher")
	s.activities.joint.injure(s.people.baek,6,"중상")
	s.day=7
	meet("jang")
	check(s.story.episodes.lesson.variant=="blocked" and s.story.chain.is_empty(),"injured student")
	setup()
	s.visit.defer=false
	s.finish_visit()
	check(s.current.id=="baek","mandatory")
	s.visit.defer=true
	s.finish_visit()
	check(s.story.episodes.direction.status=="보류","defer")
	s.day=9
	s.activities.joint.injure(s.people.baek,9,"중상")
	check(not s.story.special.eligible(s,"direction"),"no forcing")
	s.story.special.close(s)
	check(s.story.episodes.direction.status=="미응답","expired")

func treatment() -> void:
	setup()
	check(not s.story.special.eligible(s,"healer"),"no phantom case")
	var b: Dictionary=s.people.baek
	b.activity={"id":"escort"}
	s.activities.joint.injure(b,6,"중상")
	b.activity={}
	s.day=7
	check(s.story.special.patient(s,5).line=="short","missing medicine")
	s.people.hwa.stock.wound_medicine=1
	check(s.story.special.patient(s,5).line=="ready","not yet treated")
	s.activities.joint.rules.care.chance=100
	s.activities.joint._start(s)
	s.activities.rules.growth_limit=100
	s.activities.joint.pending.growth=200
	s.activities.joint.pending.success=100
	s.activities.joint.process_day(s)
	s.day=8
	meet("hwa")
	check(s.story.episodes.healer.variant=="성공" and s.people.hwa.stock.wound_medicine==0,"real treatment")
	check(not s.story.special.valid({"scene":"unknown"}),"invalid data")
	var spec: Dictionary = s.story.special.specs.challenge.duplicate(true)
	spec.effect="unknown"
	check(not s.story.special.valid(spec),"unknown effect")
	check(j.start(4,"none",false),"unarmed journey")
	s=j.state
	s.people.baek.stock.clear()
	s.day=5
	s.world.morning(s)
	s.activities.morning(s)
	s.activities._contest(s,s.people.baek)
	s.world.major.close_day(s)
	s.day=6
	meet("baek")
	check(s.story.episodes.direction.variant=="불참" and not s.story.special.waiting(s),"absence is not defeat")

func view() -> void:
	setup()
	var ui := preload("res://scenes/main.tscn").instantiate()
	ui.journey=j
	root.add_child(ui)
	ui._operate()
	await process_frame
	await process_frame
	var buttons = ui.guest.find_children("*","Button",true,false)
	var option: Button
	for button in buttons:
		check(button.get_global_rect().end.y<=720 and button.get_global_rect().end.x<=1280,"button bounds")
		if "기본기" in button.text:
			option=button
	check(option!=null and ui.guest_panel.get_global_rect().end.y<=720,"choices")
	option.pressed.emit()
	await process_frame
	check(not s.story.special.waiting(s) and s.current.id=="baek" and ui.guest_panel.get_global_rect().end.y<=720,"return")
	ui.free()
	while not s.invasion_reached():
		if not s.opened:
			s.open_shop()
		while not s.current.is_empty():
			s.finish_visit()
		s.next_day()
	var report: Dictionary=s.start_defense()
	check(s.day==10 and report.episodes.direction.choice=="basics" and j.save(),"finale")
	var stored: Dictionary=j._profile().history.back().report
	check(stored.journal.baek.lines.any(func(line):return line.source=="이야기" and "기본기" in line.text),"history")

func run() -> void:
	j.directory="user://visit-story-%d"%Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(j.directory)
	branches()
	treatment()
	await view()
	for file in DirAccess.get_files_at(j.directory):
		DirAccess.remove_absolute(j.directory.path_join(file))
	DirAccess.remove_absolute(j.directory)
	print("Branch checks: %d, failures: %d"%[checks,failures])
	quit(int(failures>0))
