extends RefCounted
## Segment numbers are one-based. Save IDs only; never roll on a read.
const SPAN := 5
var definitions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/major_events.json"))
var selected := {}
var notes := []
const NOTE_TYPES := ["personal","invitation","market_day","investigation","shipment"]

func choose(seed_value: int,duration: int,legacy := false) -> void:
	selected.clear()
	notes.clear()
	var count := ceili(float(duration)/SPAN)
	for segment in range(1,count):
		var candidates := []
		for id in definitions:
			if id!="invasion" and definitions[id].segments.any(func(n):return int(n)==segment) and (not legacy or id=="tournament"):
				candidates.append(id)
		if candidates.is_empty():
			continue
		var stream := RandomNumberGenerator.new()
		stream.seed = hash([seed_value,"major",segment])
		selected[segment] = candidates[stream.randi_range(0,candidates.size()-1)]
	selected[count] = "invasion"

func public_events(s) -> Array:
	var result := []
	for segment in selected:
		var id: String = selected[segment]
		var spec: Dictionary = definitions.get(id,{})
		if spec.get("disclosure","")!="public":
			continue
		var first: int
		match spec.get("date_source",""):
			"invasion": first = s.config.invasion_day
			"tournament": first = s.activities.rules.tournament.day
			_: first = (segment-1)*SPAN+int(spec.get("offset",1))
		result.append({"day":first,"last":mini(s.config.invasion_day,first+int(spec.duration)-1),
			"title":spec.title,"description":spec.description,"illustration":spec.illustration,"id":id})
	result.sort_custom(func(a,b):return a.day<b.day)
	return result
