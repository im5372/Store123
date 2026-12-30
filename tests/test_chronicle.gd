extends SceneTree

const Journey = preload("res://scripts/journey.gd")
const Book = preload("res://scripts/chronicle.gd")
var checks := 0
var failures := 0

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func prose(s,d: int) -> String:
	return " ".join(Book.page(s,d).map(func(row):return row.text))

func play(seed_value: int,action: String) -> void:
	var j := Journey.new()
	j.directory = "user://book-%d"%Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(j.directory)
	check(j.start(seed_value,"none",null,15),"new")
	var s := j.state
	check(prose(s,1)=="" and Book.page(s,2).is_empty(),"no private cast or future days")
	var event: String = s.world.major.records[s.world.major.selected[2]].title
	check(not event in prose(s,1),"hidden title")
	if action=="":
		s.guild.buy(s,"person","hayeon")
		check("개방에서 하연의 근황" in prose(s,1) and s.journal.entries.is_empty(),"secondhand only")
	var supplied := false
	for d in range(1,16):
		s.open_shop()
		while not s.current.is_empty():
			if s.story.special.waiting(s):
				s.story.special.answer(s,s.visit.options.front().id)
			if s.current.id=="baek" and action!="" and not supplied:
				check(s.trade(action,"iron_sword")=="","weapon")
				supplied = true
				var live := prose(s,d)
				check(("선물했다" if action=="gift" else "사 갔다") in live,"actual action")
				print(action," ",live)
				check(j.save() and j.resume(),"live resume")
				s=j.state
				check(live==prose(s,d),"same conversation")
			s.finish_visit()
		var old := prose(s,d)
		Book.seal(s)
		check(s.journal.chapters.has(d) and old==prose(s,d),"stable chapter")
		if d in [5,10]:
			var m: Dictionary = s.world.major.records[s.world.major.selected[d/5]]
			check(m.title in old,"major")
			if d==5 and action!="":
				print(action," ",old)
				check(("내가 선물한 철검" if action=="gift" else "내게서 사 간 철검") in old,"confirmed use")
			check(j.save() and j.resume(),"resume")
			s=j.state
			check(old==prose(s,d),"frozen")
		if action=="":
			check("무림대회" not in old,"no contest")
		s.next_day()
		if d==2:
			var legacy := j.snapshot()
			legacy.systems.journal.erase("chapters")
			legacy.systems.journal.erase("read_pages")
			var copy := Journey.new()
			check(copy._restore(legacy) and prose(copy.state,2)==old,"legacy")
	var result := s.start_defense()
	var reader := preload("res://scripts/chronicle_view.gd").new()
	reader.past(result)
	check("마교 침공" in reader.body.text and reader.following.disabled,"past finale")
	reader.select(1)
	check(reader.body.text.contains("오늘 처음") and reader.previous.disabled,"past opening")
	reader.free()
	check(result.chapters.size()==15 and "마교 침공" in prose(s,15),"final chapter")
	check(j.save() and j._profile().history.back().report.chapters==s.journal.chapters,"archive")
	for file in DirAccess.get_files_at(j.directory):
		DirAccess.remove_absolute(j.directory.path_join(file))
	DirAccess.remove_absolute(j.directory)

func after_hours() -> void:
	var s := Journey.Shop.new()
	s.new_run(3,null,15)
	s.open_shop()
	while not s.current.is_empty():
		s.finish_visit()
	var before := prose(s,1)
	check(not s.guild.buy(s,"person","baek").is_empty(),"rumor")
	check(s.delivery.dispatch(s,"baek","urgent",{"rations":1}),"dispatch")
	var closed := prose(s,1)
	check(closed.begins_with(before) and "천하표국" in closed and "무사히 닿았다" not in closed,"append only")
	Book.postscript(s)
	s.next_day()
	check(prose(s,1)==closed and "무사히 닿았다" in prose(s,2),"arrival only on receipt")

func _initialize() -> void:
	after_hours()
	play(8,"sale")
	play(8,"gift")
	play(3,"")
	print("Chronicle checks: %d, failures: %d"%[checks,failures])
	quit(int(failures>0))
