extends SceneTree
func _initialize() -> void:
	var s := preload("res://scripts/shop_state.gd").new()
	for support in [false,true]:
		var counts := {"promises":0,"gifts":0,"starts":0,"completed":0,"thanks":0,"reward":0}
		for n in range(1000):
			s.new_run(n)
			while not s.invasion_reached():
				s.open_shop()
				while not s.current.is_empty():
					if support and s.current.id == "jang" and s.needs().has("basic_sword_manual"):
						if s.trade("gift","basic_sword_manual") == "":
							counts.gifts += 1
					s.finish_visit()
				s.next_day()
			if s.story.chain.get("thanked",false):
				counts.thanks += 1
			for step in s.story.chain.get("steps",[]):
				if step.get("type","") == "reward":
					counts.reward += 1
			if s.activities.joint.taught:
				counts.starts += 1
			if s.people.jang.get("promise", "") != "":
				counts.promises += 1
			for event in s.people.jang.history:
				if event.id == "mentor":
					counts.completed += 1
		print("Support ",support," ",counts)
	quit()
