extends SceneTree

# Run with -- --soyeon. Support each visit with one ration and alternate
# between apprenticeship and independence by seed, if the question occurs.
func _initialize() -> void:
	var s := preload("res://scripts/shop_state.gd").new()
	var counts := {}
	for seed_value in 100:
		s.new_run(seed_value)
		if not s.people.has("soyeon"):
			push_error("소연 개발 모드가 필요합니다. -- --soyeon")
			quit(1)
			return
		while not s.invasion_reached():
			s.open_shop()
			while not s.current.is_empty():
				if s.story.special.waiting(s):
					s.story.special.answer(s,s.visit.options[seed_value%2].id)
				if s.current.id=="soyeon":
					s.inventory.rations=2
					s.trade("gift","rations")
				s.finish_visit()
			s.next_day()
		var report := s.start_defense()
		for key in [report.roster.soyeon.ending,s.story.episodes.future.get("choice","none")]:
			counts[key]=counts.get(key,0)+1
	print(counts)
	quit()
