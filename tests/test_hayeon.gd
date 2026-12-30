extends SceneTree
var j := preload("res://scripts/journey.gd").new()
var checks := 0
var failures := 0

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func trades() -> void:
	check(j.start(0,"none",null,10),"five")
	var s = j.state
	var h: Dictionary = s.people.hayeon
	check(s.people.size()==5 and h.rank=="이류" and h.silver==150 and h.favor==20,"initial")
	check(h.equipment.weapon=="iron_sword" and h.equipment.armor=="cotton_armor","loadout")
	s.opened=true
	s.queue=["hayeon"]
	s._receive()
	check("하연" in s.visit.lines[0] and not s.story.special.waiting(s),"first introduction")
	var price: int=s.visitor_price("steel_sword")
	s.inventory.steel_sword=1
	check(s.trade("sale","steel_sword")=="" and h.silver==150-price and h.equipment.weapon=="steel_sword" and h.progress==8,"sale")
	check(s.trade("gift","basic_sword_manual")=="" and h.favor>20 and s.activities.practice(h).points==16,"gift")
	check(j.save() and j.resume(),"live save")
	s=j.state
	h=s.people.hayeon
	check(is_same(h,s.current) and h.equipment.weapon=="steel_sword" and s.visit.trades.size()==2,"live visitor")
	s.inventory.small_elixir=1
	check(s.trade("gift","small_elixir")=="","elixir")
	s.activities._start(h,6)
	check(h.activity.id=="retreat" and h.stock.small_elixir==0,"actual use")
	h.activity.success=100
	h.activity.growth=200
	s.activities.rules.growth_limit=100
	s.day=h.activity.end
	s.activities._finish(s,h)
	check(h.rank=="일류","growth")
	s.activities.joint.injure(h,s.day,"중상")
	check(s.activities.qualify(h,s.day).reason=="부상","injury blocks contest")
	s.people.hwa.stock.wound_medicine=1
	check(s.activities.joint._patient_plan(s,h).target=="hayeon","patient")

func journey() -> void:
	check(j.start(0,"none",null,10),"new default")
	var s = j.state
	var answered := false
	while not s.invasion_reached():
		if s.day==s.activities.contest_day:
			check(j.save() and j.resume(),"contest morning")
			s=j.state
			check(s.people.hayeon.activity.id=="tournament","contest reserved")
		s.open_shop()
		while not s.current.is_empty():
			if s.story.special.waiting(s):
				if s.current.id=="hayeon":
					check(j.save() and j.resume(),"choice pending")
					s=j.state
					check(s.visit.scene=="rival" and s.visit.options.size()==2,"two routes")
					var before: float=s.current.progress
					answered=s.story.special.answer(s,"together")
					check(s.current.progress==before and j.save() and j.resume(),"no instant reward")
					s=j.state
					check(not s.story.special.answer(s,"alone"),"no duplicate answer")
				else:
					s.story.special.answer(s,s.visit.options.front().id)
			s.finish_visit()
		s.next_day()
	check(answered and not s.people.soyeon.visits.is_empty(),"real visits")
	var h: Dictionary=s.people.hayeon
	check(h.history.filter(func(e):return e.id=="tournament").size()==1 and h.contest.result!="불참" and s.activities.tournament.result!="불참","two competitors")
	check(h.history.filter(func(e):return e.id=="together").size()==1 and s.people.baek.history.any(func(e):return e.id=="together"),"shared practice")
	check(s.people.jang.history.any(func(e):return e.id=="guidance")==h.history.any(func(e):return e.id=="guidance"),"lesson records")
	var r: Dictionary=s.start_defense()
	check(r.roster.hayeon.role=="전투" and not r.roster.soyeon.participates,"defense roles")
	check(r.roster.hayeon.ending=="sword_friend" and r.roster.soyeon.ending.begins_with("herb_"),"personal results")
	check(j.save() and j._profile().history.back().report.episodes.rival.choice=="together","archived")
	for legacy in [false,true]:
		check(j.start(1,"none",legacy) and j.resume() and j.state.people.size()==(4 if legacy else 3),"legacy cast")
		check(not j.state.people.has("hayeon") and j._profile().history.back().report.roster.has("hayeon"),"history retained")

func blocked() -> void:
	check(j.start(7,"none",null,10),"fixture")
	var s=j.state
	s.day=6
	var h: Dictionary=s.people.hayeon
	s.activities.tournament={"result":"불참"}
	h.contest={"result":"입상"}
	check(s.swordsman.comparison(s)=="","no false rivalry")
	s.people.baek.stock.iron_sword=1
	s.story.episodes.rival={"choice":"together"}
	s.swordsman.evening(s,["baek"])
	check(h.history.is_empty(),"mentor priority")
	s.story.episodes.rival.choice="alone"
	s.swordsman.evening(s,["baek"])
	check(h.history.size()==1 and h.history.front().id=="alone","solo independent")
	s.story.chain={"participants":["jang","baek"],"state":"물품 준비 중","asked":false,"deadline":9,"needs_book":true}
	s.activities.joint.rules.care.chance=0
	s.activities.joint.rules.mentor.chance=0
	s.people.jang.stock.erase("basic_sword_manual")
	var reserved: Array=s.activities.joint.process_day(s)
	reserved.append("hayeon")
	check(not s.story.chain.participants.has("hayeon"),"daily reservations are independent")

func _initialize() -> void:
	j.directory="user://hayeon-%d"%Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(j.directory)
	trades()
	journey()
	blocked()
	for file in DirAccess.get_files_at(j.directory):
		DirAccess.remove_absolute(j.directory.path_join(file))
	DirAccess.remove_absolute(j.directory)
	print("Hayeon checks: %d, failures: %d"%[checks,failures])
	quit(int(failures>0))
