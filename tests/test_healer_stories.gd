extends SceneTree

var j := preload("res://scripts/journey.gd").new()
var checks := 0
var failures := 0
var s

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func meet() -> void:
	s.queue=["hwa"]
	s._receive()

func fresh() -> void:
	check(j.start(3,"none",null,10),"new run")
	s=j.state
	s.people.hwa.stock.clear()
	s.people.jang.injured=true
	meet()
	check(s.visit.scene=="infirmary" and s.visit.options.is_empty(),"preparation without injury or choice")
	check(s.story.special.pending(s).is_empty(),"no fictitious treatment")

func _initialize() -> void:
	j.directory="user://heal-stories-%d"%Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(j.directory)
	fresh()
	s.inventory.wound_medicine=2
	check(s.trade("gift","wound_medicine",2)=="","medicine received")
	s.day=2
	meet()
	check(s.visit.scene=="supplies" and "금창약" in s.story.episodes.supplies.text,"real supply")
	var joint = s.activities.joint
	joint.rules.care.chance=100
	joint.process_day(s)
	check(joint.pending.id=="old_care" and s.story.special.pending(s).is_empty(),"no premature report")
	s.day=3
	joint.process_day(s)
	var key: String = s.people.hwa.history.back().key
	s.day=4
	s.world.morning(s)
	s.people.hwa.available=s.config.invasion_day
	s.story.notify("hwa","other","growth",{"rank":s.people.hwa.rank})
	s.queue=["baek"]
	s.story.special.fill_vacancy(s,1)
	check(s.queue==["baek"],"no displacement")
	s.story.special.fill_vacancy(s,2)
	s.story.special.fill_vacancy(s,3)
	check(s.queue==["baek","hwa"],"one early return")
	meet()
	check(s.visit.scene=="treatment:"+key and s.story.delivered.has("hwa"+key),"old care delivered")
	check(s.story.episodes[s.visit.scene].variant==s.people.hwa.history.back().result,"matches result")
	check(j.save() and j.resume(),"resume")
	s=j.state
	check(s.story.special.pending(s).is_empty(),"no replay")
	fresh()
	s.day=5
	s.people.hwa.stock.hemostatic_powder=1
	s.activities.rules.events.gather.chance=0
	s.activities.rules.events.study.chance=100
	s.activities._start(s.people.hwa,5)
	s.day=6
	s.activities._finish(s,s.people.hwa)
	s.day=7
	meet()
	check(s.visit.scene=="research" and "지혈산" in s.story.episodes.research.text,"research using actual material")
	s.day=s.config.invasion_day-1
	s.people.hwa.stock.wound_medicine=1
	s.activities.joint.injure(s.people.baek,s.day-1,"중상")
	s.activities.joint.rules.care.chance=100
	s.activities.joint.process_day(s)
	s.story.special.close(s)
	s.story.special.close(s)
	check(s.activities.reports.filter(func(m):return "화진의 서신" in m).size()==1,"one final letter")
	check(s.people.hwa.history.back().letter and s.story.special.pending(s,true).is_empty(),"marked")
	for file in DirAccess.get_files_at(j.directory):
		DirAccess.remove_absolute(j.directory.path_join(file))
	DirAccess.remove_absolute(j.directory)
	print("Healer checks: %d, failures: %d"%[checks,failures])
	quit(int(failures>0))
