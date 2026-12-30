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
var folder := "user://route-%d" % Time.get_ticks_usec()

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

func facts() -> void:
	s.new_run(3,null,10)
	var r := read_route()
	check(r.days.keys()==[5,10] and r.days[5][0].title=="무림대회" and r.days[10][0].title=="마교 침공","public only")
	s.config.invasion_day = 36
	s.activities.rules.tournament.day = 13
	s.world.major.definitions.tournament.segments = [3]
	s.world.major.choose(s)
	r = read_route()
	check(r.duration==36 and r.days.keys()==[13,36],"configured duration")
	s.config.invasion_day = 10
	s.new_run(3,null,10)
	s.story.notify("hwa","hidden","shortage",{},"shortage")
	s.people.baek.history.append({"text":"비밀"})
	check(read_route().rumors.is_empty() and not str(read_route().days).contains("비밀"),"hidden")
	s.new_run(3,null,10)
	play_to(4)
	r = read_route()
	check(r.rumors.has("shortage") and r.rumors.shortage.day==3 and r.rumors.shortage.name=="화진","heard")
	check(r.rumors.shortage.status=="날짜 미상" and not "일" in r.rumors.shortage.text.replace("일이",""),"no exact hint")
	check(r.days[5].size()==1 and not r.days.has(7),"no private schedule")
	check(r.days[1].any(func(row): return row.title=="첫 만남"),"first meeting")
	play_to(6)
	r = read_route()
	check(r.rumors.shortage.status=="진행 중" and r.days[5].filter(func(row): return row.get("id")=="shortage").size()==1,"public change once")
	check(r.days[5].any(func(row): return row.get("id")=="tournament"),"actual tournament")
	play_to(8)
	check(read_route().rumors.shortage.status=="종료","resolved rumor")
	for id in ["baek","jang"]:
		s.journal._log(s.journal.entries[id],8,"소식","무공 지도 완료","training")
	s.journal._log(s.journal.entries.baek,8,"소식","경지 상승","training")
	var results: Array = read_route().days[8].filter(func(row): return row.get("id")=="training")
	check(results.size()==2 and results.any(func(row): return row.people.size()==2),"shared and separate")

func segments(j: Journey) -> void:
	var major = s.world.major
	var streams = [s.rng.state,s.world.rng.state,s.activities.rng.state]
	s.config.invasion_day = 30
	for id in ["trial_a","trial_b"]:
		major.definitions[id] = {"title":"비공개 행사","segments":[2],"offset":4,"duration":4,"description":"시험용","disclosure":"hidden","illustration":""}
	var seen := {}
	for n in 20:
		major.choose(s,n)
		seen[major.selected[2]] = true
	check(seen.size()==2 and major.selected[6]=="invasion","candidate selection and fixed last")
	var r := read_route()
	check(r.sections.size()==6 and r.sections[1].title=="미공개" and not "비공개 행사" in str(r.days),"private")
	major.reveal(major.selected[2])
	r = read_route()
	check(r.days.has(9) and r.days.has(12) and r.sections[2].title=="비공개 행사","cross segment")
	check(streams==[s.rng.state,s.world.rng.state,s.activities.rng.state],"isolated")
	s.config.invasion_day = 10
	major.definitions.trial_a.segments = [1]
	major.definitions.tournament.segments = []
	major.choose(s,8)
	major.notes.append({"kind":"personal","first":4,"title":"점주 메모"})
	check(j.save(),"save selection")
	var copy := slot()
	check(copy.resume() and copy.state.world.major.selected=={1:"trial_a",2:"invasion"},"no reroll")
	check(copy.state.world.major.notes==major.notes and read_route().days[4].any(func(row):return row.origin=="점주수첩"),"notebook data")
	check(j.start(3,"none",null,10),"fresh journey")
	s = j.state
	check(s.world.major.notes.is_empty() and s.world.major.selected[1]=="tournament","fresh schedule")

func run() -> void:
	facts()
	DirAccess.make_dir_recursive_absolute(folder)
	var j := slot()
	check(j.start(3,"none",null,10),"start")
	s = j.state
	segments(j)
	play_to(8)
	var data := read_route()
	check(j.save(),"save")
	j = slot()
	check(j.resume(),"restore")
	s = j.state
	check(read_route().days==data.days and read_route().rumors==data.rumors,"same public data")
	var ui := preload("res://scenes/main.tscn").instantiate()
	ui.journey = j
	root.add_child(ui)
	await process_frame
	for mode in ["lobby","morning","guest","shopping"]:
		if mode=="morning":
			ui.lobby.enter.pressed.emit()
		elif mode=="guest":
			ui._advance()
		elif mode=="shopping":
			ui._toggle()
		var before := var_to_bytes(j.snapshot())
		press(ui.lobby if mode=="lobby" else ui.menu,"강호여정도")
		var view = ui.route_view
		for i in 4:
			await process_frame
		check(view.selected==8 and view.markers[8].today and view.segment==1 and view.markers.has(10),"auto focus "+mode)
		press(view,"이전 구간")
		check(view.segment==0 and view.markers.has(1),"previous")
		press(view,"다음 구간")
		check(view.segment==1 and view.markers.has(10),"next")
		view.markers[10].pressed.emit()
		check(view.selected==10 and s.day==8,"inspect")
		press(view,"시세첩")
		press(ui.get_child(-1),"돌아가기")
		await process_frame
		check(view.visible and view.selected==10,"market back")
		press(view,"강호인연록")
		ui.book_button.pressed.emit()
		check(view.visible and view.selected==10,"journal back")
		press(view,"오늘로 이동")
		check(view.selected==8,"home")
		press(view,"돌아가기")
		await process_frame
		check(before==var_to_bytes(j.snapshot()) and (ui.lobby.visible if mode=="lobby" else ui.shop_margin.visible),"unchanged "+mode)
	ui.queue_free()
	await process_frame
	var old := j.snapshot()
	old.systems.erase("major")
	old.systems.journal.erase("announcements")
	for line in s.journal.entries.hwa.lines:
		if line.source=="풍문":
			line.source = "예정"
			line.start = 5
			line.end = 7
			line.text = "제5일부터 7일까지"
	check(j._write("active_run.dat",j._pack(old,{"count":0})),"old slot")
	j = slot()
	check(j.resume(),"migrate")
	s = j.state
	check(s.world.major.selected=={1:"tournament",2:"invasion"},"legacy schedule")
	check(not "7일까지" in str(read_route().rumors),"hide legacy dates")
	check(j.start(2,"none",null,10) and j.state.journal.announcements.is_empty() and j.state.journal.entries.is_empty(),"new journey")
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Route checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
