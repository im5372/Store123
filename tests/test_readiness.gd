extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var s = preload("res://scripts/shop_state.gd").new()
	s.new_run(2)
	s.people.jang.rank = "초절정"
	s.people.hwa.rank = "신의"
	s.people.hwa.stock = {"century_herb":5,"rations":8}
	for id in ["","jang","hwa","baek"]:
		if id:
			s.current = s.people[id]
			s.journal.meet(s)
		var panel = preload("res://scripts/defense_detail.gd").new()
		root.add_child(panel)
		panel.build(s)
		await process_frame
		var view = panel.body.get_child(0)
		assert(view.medicine==(-1 if id in ["","jang"] else 16))
		assert(view.matches[1].size()==(0 if not id else 1))
		assert(view.matches[2].size()==(0 if not id else 1))
		assert(view.food==-1 if not id else view.food>=0)
		panel.free()
	print("Readiness checks: 16, failures: 0")
	quit()
