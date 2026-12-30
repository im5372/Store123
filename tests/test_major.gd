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
var folder := "user://major-%d" % Time.get_ticks_usec()

func slot() -> Journey:
	var j := Journey.new()
	j.directory = folder
	return j

func _initialize() -> void:
	call_deferred("run")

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

func spec(title: String,segment := 1) -> Dictionary:
	return {"title":title,"segments":[segment],"offset":2,"duration":1,"weight":1}

func draw() -> void:
	s.new_run(12,null,10)
	var m = s.world.major
	m.definitions.tournament.enabled = false
	m.choose(s)
	check(m.selected=={2:"invasion"},"empty pool")
	m.definitions.test = spec("단독")
	m.definitions.test.dates = [2,3,5]
	m.choose(s)
	check(m.selected[1]=="test" and m.records.test.day in [2,3,5],"one eligible")
	m.definitions.heavy = spec("가중")
	m.definitions.heavy.weight = 9
	m.definitions.invalid = spec("지원 안 됨")
	m.definitions.invalid.market = {"unknown":2}
	m.definitions.invalid.fixed = true
	var hits := 0
	var dates := {}
	for n in 500:
		m.choose(s,n)
		hits += int(m.selected[1]=="heavy")
		if m.selected[1]=="test":
			dates[m.records.test.day] = true
	check(hits>410 and hits<490 and dates.size()==3,"weighted sample and date range")
	m.definitions.test.fixed = true
	m.choose(s)
	check(m.selected[1]=="test","fixed priority")
	m.definitions.test.conditions = {"baek":"available"}
	s.activities.joint.injure(s.people.baek,1,"부상")
	m.choose(s)
	check(m.selected[1]=="heavy","not available")
	s.people.baek.alive = false
	m.definitions.heavy.conditions = {"baek":"alive"}
	m.choose(s)
	check(m.selected=={2:"invasion"},"not alive")
	s.config.invasion_day = 30
	m.choose(s)
	var route = read_route()
	check(route.sections.size()==6 and route.sections[2].theme=="정사충돌" and m.records.invasion.day==30,"30 days")

func linked() -> void:
	s.new_run(2,null,10)
	s.config.invasion_day = 30
	var m = s.world.major
	m.definitions.child = spec("후속",2)
	m.definitions.child.results = {"tournament":"입상"}
	m.definitions.other = spec("다른 결과",3)
	m.definitions.other.results = {"tournament":"우승"}
	m.definitions.orphan = spec("선행 없음",4)
	m.definitions.orphan.requires = ["unknown"]
	m.choose(s)
	check(m.selected=={1:"tournament",6:"invasion"},"deferred")
	s.day = 5
	m.morning(s)
	m.finish(s,"tournament","입상")
	m.finish(s,"tournament","우승")
	check(m.selected=={1:"tournament",2:"child",6:"invasion"},"actual outcome only")
	check(m.records.child.parents==["tournament"] and m.records.tournament.children==["child"],"linked once")
	m.definitions.child.conditions={"jang":"alive"}
	m.choose(s)
	m.morning(s)
	m.finish(s,"tournament","입상")
	s.people.jang.alive=false
	s.day=7
	m.morning(s)
	check(m.records.child.status=="취소" and not m.records.child.applied and read_route().sections[1].status=="취소","start revalidation")

func conflicts() -> void:
	s.new_run(7,null,10)
	s.config.invasion_day = 30
	s.world.events.clear()
	var m = s.world.major
	for i in [2,3]:
		var d = spec("겹침",i)
		d.duration = 2
		d.world_event = "road"
		m.definitions[str(i)] = d
	m.definitions.after = spec("조건부",4)
	m.definitions["2"].next = ["after"]
	m.choose(s)
	check(m.selected.has(2) and not m.selected.has(3) and not m.selected.has(4),"no duplicate road or early follow-up")
	s.day = 7
	m.morning(s)
	s.day = 8
	m.close_day(s)
	check(m.selected[4]=="after" and m.records.after.parents==["2"],"outgoing link")
	s.new_run(3,null,10)
	m=s.world.major
	m.definitions.tournament.enabled = false
	m.definitions.secret = spec("미공개 시험")
	m.definitions.secret.disclosure = "hidden"
	m.choose(s)
	play_to(6)
	check(s.activities.tournament.is_empty() and m.records.secret.status=="완료" and not str(read_route().days).contains("미공개 시험"),"no phantom tournament or disclosure")

func paid() -> void:
	var j := slot()
	check(j.start(3,"none",null,10),"new")
	s = j.state
	var m = s.world.major
	s.world.events.clear()
	m.definitions.tournament.enabled=false
	m.definitions.fixture=spec("시험 일정")
	m.definitions.fixture.merge({"disclosure":"guild","description":"시험 설명","icon":"res://secret.png","world_event":"herbs","duration":3},true)
	m.choose(s)
	s.guild.offer_day=0
	s.guild.refresh(s)
	var r = read_route()
	check(r.sections[0].status=="미확인" and not str(r.sections).contains("secret") and not r.days.has(2),"hidden")
	check(s.guild.buy(s,"world","major/tournament").is_empty(),"not selected")
	var receipt = s.guild.buy(s,"world","major/fixture")
	check(receipt.title=="시험 일정" and receipt.first==2 and receipt.last==4,"purchase from plan")
	r = read_route()
	check(r.days[2].size()==1 and r.days[2][0].origin=="개방" and r.sections[0].status=="예정","single disclosure")
	check(s.guild.buy(s,"world","major/fixture").is_empty(),"no second fee")
	var view := preload("res://scripts/route_view.gd").new()
	root.add_child(view)
	view.build(s)
	check("시험 일정" in view.cards[0].text,"dynamic card")
	view.free()
	check(j.save() and j.resume(),"restore schedule")
	s = j.state
	m = s.world.major
	check(m.records.fixture.day==2 and m.records.fixture.public,"no reroll")
	play_to(2)
	check(s.world.events.herbs.special_stock==1 and m.records.fixture.actual==2,"world activation")
	s.world.events.herbs.special_stock=0
	s.world.morning(s)
	check(j.save() and j.resume(),"active resume")
	s=j.state
	s.world.morning(s)
	check(s.world.events.herbs.special_stock==0 and s.world.events.herbs.history.size()==1,"no duplicate")
	play_to(5)
	check(s.world.major.records.fixture.status=="완료" and s.guild.records.back().status=="완료","finished")

func archive() -> void:
	var j := slot()
	check(j.start(8,"none",null,10),"ten days")
	s=j.state
	play_to(10)
	check(s.invasion_reached() and s.world.major.records.invasion.actual==10,"invasion day")
	var report = s.start_defense()
	check(report.major_events.tournament.actual==5 and report.major_events.tournament.result==s.activities.tournament.result,"real tournament")
	check(report.major_events.invasion.result==("승리" if report.won else "패배"),"defense result")
	check(j.save(),"store history")
	s.world.major.definitions.invasion.title="수정됨"
	var past = j._profile().history.back().report
	check(past.major_events.invasion.title=="마교 침공","immutable")
	var viewer := preload("res://scripts/archive_screen.gd").new()
	viewer.endings=s.defense.endings
	check(viewer.timeline(past).any(func(line):return "마교 침공 · "+past.major_events.invasion.result in line),"timeline")
	viewer.free()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	draw()
	linked()
	conflicts()
	paid()
	archive()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Major checks: %d, failures: %d"%[checks,failures])
	quit(int(failures>0))
