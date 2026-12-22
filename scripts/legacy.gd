extends RefCounted
## Only completed history rows are eligible. Never inspect the live shop.
var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/legacy.json"))
var visuals := preload("res://scripts/visuals.gd").new()
const LABELS := {"backgrounds":"만물상 풍경","titles":"별호","perks":"가업"}

func _init() -> void:
	for id in rules.backgrounds:
		rules.backgrounds[id].name = visuals.config.backgrounds[id].name

func qualifies(row: Dictionary, req: Dictionary) -> bool:
	var r: Dictionary = row.report
	var actors: Dictionary = r.get("roster",{})
	if req.has("ending"):
		return r.get("ending") == req.ending or actors.values().any(func(p): return p.get("ending") == req.ending)
	if req.has("favor"):
		return actors.values().filter(func(p): return p.get("favor",-1) >= req.favor).size() >= req.people
	if req.has("mentor"):
		for event in actors.get("jang",{}).get("history",[]):
			if event.id == "mentor" and event.get("student_advanced",false):
				return true
		return false
	if req.has("medical"):
		return r.get("medical_grade",-1) >= req.medical
	if req.has("won"):
		return r.get("won",false)
	for key in ["silver","capacity"]:
		if req.has(key):
			return row.get(key,-1) >= req[key]
	return req.get("complete",false)

func award(profile: Dictionary,row: Dictionary) -> Array:
	var found := []
	for group in rules:
		for id in rules[group]:
			var item: Dictionary = rules[group][id]
			var key: String = group+"/"+id
			if item.has("requires") and not profile.first_unlock.has(key) and qualifies(row,item.requires):
				profile.first_unlock[key] = row.run_id
				if id not in profile[group]:
					profile[group].append(id)
					found.append(LABELS[group]+"    ·    "+item.name)
	return found

func migrate(profile: Dictionary) -> void:
	profile.merge({"first_unlock":{},"background":"basic","title":"novice"})
	for group in rules:
		var owned: Array = profile.get_or_add(group,[])
		for id in rules[group]:
			if not rules[group][id].has("requires") and id not in owned:
				owned.append(id)
	if profile.get("legacy_version",0) < 1:
		for row in profile.history:
			award(profile,row)
		profile.legacy_version = 1
	if profile.title not in profile.titles or not rules.titles.has(profile.title):
		profile.title = "novice"
	if profile.background not in profile.backgrounds or not rules.backgrounds.has(profile.background):
		profile.background = "basic"

func apply(shop, id: String) -> void:
	var effect: Dictionary = rules.perks[id].effect
	shop.silver += int(effect.get("silver",0))
	if effect.has("capacity"):
		var level: int = shop.config.warehouse_capacities.find(effect.capacity)
		if level >= 0:
			shop.warehouse_level = level
	for item in effect.get("items",{}):
		shop.inventory[item] = shop.inventory.get(item,0) + int(effect.items[item])
