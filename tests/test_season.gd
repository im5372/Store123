extends SceneTree

const Journey = preload("res://scripts/journey.gd")
const Route = preload("res://scripts/route_data.gd")
var checks := 0
var failures := 0

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func play(seed_value: int,index: int) -> void:
	var j := Journey.new()
	j.directory = "user://season-%d-%d"%[Time.get_ticks_usec(),index]
	DirAccess.make_dir_recursive_absolute(j.directory)
	check(j.start(seed_value,"none",null,15),"start")
	var s := j.state
	var m = s.world.major
	var chosen: Dictionary = m.selected.duplicate()
	var second: String = chosen[2]
	var route := Route.new()
	route.build(s)
	check(route.sections.size()==3 and route.sections[0].title=="미공개" and route.sections[1].title=="미공개","hidden")
	check(j.save() and j.resume(),"save unknowns")
	s = j.state
	m = s.world.major
	check(m.selected==chosen and not m.records[chosen[1]].public and not m.records[second].public,"no disclosure on reload")
	if index%3==0:
		var first := s.guild.buy(s,"world","major/"+chosen[1])
		check(first.get("title")==m.records[chosen[1]].title and first.first==5 and not m.records[second].public,"only purchased event")
	if index%2==0:
		var receipt := s.guild.buy(s,"world","major/"+second)
		check(receipt.get("title")==m.records[second].title and receipt.first==10,"guild")
		route.build(s)
		check(route.sections[1].title==receipt.title,"disclosure")
	for d in range(1,16):
		check(s.day==d and not s.invasion_reached(),"commercial day %d"%d)
		if d==2:
			check(m.records[chosen[1]].public,"first announcement")
		if d==7:
			check(m.records[second].public,"official announcement")
		if d in [5,10,15]:
			var before: Dictionary = m.records.duplicate(true)
			check(j.save() and j.resume(),"resume")
			s = j.state
			m = s.world.major
			check(m.records==before and m.selected==chosen,"stable selection")
			if d==15:
				check(m.records.invasion.actual==0,"before final trade")
		s.open_shop()
		while not s.current.is_empty():
			if d==1 and m.records[chosen[1]].title in " ".join(s.visit_speech()):
				check(m.records[chosen[1]].public,"revealed through visit")
			if chosen[1]!="tournament":
				check("무림대회" not in str(s.visit.lines)+s.visit.get("ask","")+s.story.episodes.get(s.visit.get("scene",""),{}).get("text",""),"no contest")
			s.finish_visit()
		if d in [5,10]:
			var e: Dictionary = m.records[chosen[1 if d==5 else 2]]
			check(e.actual==d and e.finished==d and e.status=="완료","completed")
			if e.id=="tournament":
				for actor in ["baek","hayeon"]:
					var outcome: Dictionary = s.activities.tournament if actor=="baek" else s.people.hayeon.contest
					check((actor in e.participants)==(outcome.result!="불참"),"actual participants")
			else:
				var sample: Array = {"forge":["iron_sword",1.2],"plum":["rations",1.1],"alliance":["basic_sword_manual",1.1],"bandits":["cotton_armor",1.15],"scarcity":["wound_medicine",1.3]}[e.id]
				var item: String = sample[0]
				check(s.world.major.season.factor(s,item,d)==sample[1],"event premium")
				check(s.world.major.season.factor(s,item,d+1)==1.0,"one day only")
				check(s.world.quotes[d][item].visitor==s.visitor_price(item),"actual price")
			var frozen := e.duplicate(true)
			s.activities.close_day(s)
			check(e==frozen,"single execution")
		if d in [4,9]:
			var forecast := s.guild.buy(s,"market","iron_sword" if d==4 else "wound_medicine")
			check(forecast.has("quotes"),"market")
			if not forecast.is_empty():
				var price: Dictionary = forecast.quotes[d+1].duplicate()
				check(s.next_day() and price==s.world.quotes[d+1][forecast.target],"forecast")
				continue
		check(s.next_day(),"advance")
	check(s.day==15 and s.invasion_reached() and m.records.invasion.actual==15,"final day")
	check(j.save() and j.resume(),"defense restored")
	var r := j.state.start_defense()
	check(r.day==15 and r.major_events.invasion.status=="완료" and j.save(),"archive")
	check(j.start(seed_value,"none",null,10) and j.resume() and j.state.config.invasion_day==10 and j.state.activities.contest_day==5,"classic slot")
	for file in DirAccess.get_files_at(j.directory):
		DirAccess.remove_absolute(j.directory.path_join(file))
	DirAccess.remove_absolute(j.directory)

func _initialize() -> void:
	var pairs := {}
	var s := preload("res://scripts/shop_state.gd").new()
	s.new_run(1)
	if "--classic" not in OS.get_cmdline_user_args():
		check(s.config.invasion_day==15 and s.people.size()==5,"default")
	for n in 100:
		s.new_run(n,null,15)
		var ids := str(s.world.major.selected)
		if not pairs.has(ids):
			pairs[ids] = n
			play(n,pairs.size())
		if pairs.size()==9:
			break
	check(pairs.size()==9,"all pairs")
	print("Season checks: %d, failures: %d"%[checks,failures])
	quit(int(failures>0))
