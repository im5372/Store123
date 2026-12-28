extends RefCounted
## Index into the owner's run-local log. Shared actions retain one owner even
## when the patient or student is the recipient of the effect.
func record(p: Dictionary,item: String,source: Dictionary,day: int,event: Dictionary,
		phase: String,effect: String,consumed: bool) -> Dictionary:
	var entry := {"owner":p.id,"user":p.id,"target":event.get("target",p.id),"item":item,
		"method":source.get("method",""),"delivered":source.get("day"),"day":day,
		"activity":event.id,"key":event.get("key","%d-%s"%[event.get("start",day),event.id]),
		"phase":phase,"effect":effect,"consumed":consumed,"replaced":false,"result":""}
	event.get_or_add("effect_indices",[]).append(p.item_effects.size())
	p.item_effects.append(entry)
	return entry

func finish(p: Dictionary,event: Dictionary,day: int,result: String) -> void:
	for index in event.get("effect_indices",[]):
		var entry: Dictionary = p.item_effects[index]
		if entry.has("finished"):
			continue
		entry.finished = day
		entry.result = result
		if event.has("training"):
			var t: Dictionary = event.training
			entry.growth = {"actor":t.actor,"before":t.before,"after":t.after,"from":t.from,"to":t.to}

func consume_or_use(p: Dictionary,event: Dictionary,item: String,count: int,day: int,effect: String,consume: bool) -> void:
	var lots: Array = p.sources.get(item,[])
	var phase := "bond" if event.has("target") else "activity"
	event.get_or_add("used",{})[item] = count
	for n in count:
		var source := {}
		# Do not credit a later duplicate for pre-existing equipment.
		if consume and not lots.is_empty():
			source = lots.pop_front()
		elif not consume and p.stock.get(item,0) == lots.size() and n < lots.size():
			source = lots[n]
		if not source.is_empty():
			event.get_or_add("supporters",[]).append(source)
		record(p,item,source,day,event,phase,effect,consume)
	if consume:
		p.stock[item] -= count
		if item == "century_herb":
			p.herb_loot = mini(p.herb_loot,p.stock[item])
