extends RefCounted
## Scheduled facts exist independently of visits. Dates include both endpoints.
var major := preload("res://scripts/major_events.gd").new()
var definitions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_events.json"))
var market: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/market.json"))
var market_day := 0
var rates := {}
var quotes := {}  # day -> item ID -> actual prices
var events := {}
var alerts: Array[String] = []
var rng := RandomNumberGenerator.new()

func setup(s) -> void:
	rng.seed = hash([s.rng.seed,"world"])
	for id in definitions:
		var spec: Dictionary = definitions[id]
		if rng.randi_range(1,100) <= spec.chance:
			schedule(s,id,rng.randi_range(spec.window[0],spec.window[1]))
	major.choose(s)

func schedule(s,id: String,start: int) -> void:
	var e: Dictionary = definitions[id].duplicate(true)
	e.merge({"id":id,"created":s.day,"start":start,"end":start + int(e.duration) - 1,
		"status":"예정","occurred":false,"resolved":false,"result":"","heard":0,
		"disclosure":rng.randi_range(1,100),"history":[]})
	events[id] = e

func _remove_notice(s,e: Dictionary) -> void:
	var box: Array = s.story.inbox[e.speaker]
	for note in box.duplicate():
		if note.event == e.id:
			box.erase(note)

func _change(s,e: Dictionary,status: String,message: String) -> void:
	_remove_notice(s,e)
	e.status = status
	e.result = message
	e.resolved = status in ["종료","취소"]
	e.history.append({"day":s.day,"status":status,"text":message})
	if e.category == "경제":
		alerts.append(message)
		s.journal.announce(s.day,e.id,status,message)
	if e.heard:
		s.journal._log(s.journal.entries[e.speaker],s.day,status,message,e.id)

func cancel(s,id: String,reason: String) -> void:
	if events.has(id) and not events[id].resolved:
		_change(s,events[id],"취소",reason)
		record_prices(s)
		s.guild.refresh(s)

# One independent draw per item. Neither catalog order nor opening a menu
# can advance any of the gameplay streams.
func set_market(s) -> void:
	if market_day == s.day:
		return
	market_day = s.day
	rates = {}
	for id in s.catalog:
		rates[id] = _rate(s,id,market_day)

func _rate(s,id: String,day: int) -> int:
	var stream := RandomNumberGenerator.new()
	var choices: Array = market.daily_percent
	stream.seed = hash([s.rng.seed,"market",day,id])
	return int(choices[stream.randi_range(0,choices.size()-1)])

func morning(s) -> void:
	set_market(s)
	alerts.clear()
	major.morning(s)
	for e in events.values():
		if e.resolved:
			continue
		if s.day > e.end:
			_change(s,e,"종료",e.end_text)
		elif s.day >= e.start:
			if not e.occurred:
				e.occurred = true
				if e.id == "herbs":
					e.special_stock = 1
				_change(s,e,"진행 중",e.start_text)
		elif s.day >= e.start - e.lead and not e.heard:
			var tier: int = s.tier(s.people[e.speaker].favor)
			if e.disclosure <= s.story.words.relations[tier].information:
				s.story.notify(e.speaker,e.id,e.id,{},e.id)

	record_prices(s)
	s.guild.refresh(s)

func record_prices(s) -> void:
	var today := {}
	for id in s.catalog:
		today[id] = {"buy":price(s,id),"merchant":resale(s,id),"visitor":s.visitor_price(id)}
	quotes[s.day] = today

func heard(s,id: String,record: Dictionary) -> void:
	var e: Dictionary = events[id]
	e.heard = s.day
	record.source = "풍문"
	record.merge({"speaker":e.speaker,"people":e.people,"items":e.items,
		"status":"풍문","category":e.category})

func active(id: String,day: int) -> bool:
	var e: Dictionary = events.get(id,{})
	return not e.is_empty() and e.status == "진행 중" and day >= e.start and day <= e.end

func special_stock(item: String,day: int) -> int:
	if item == "century_herb" and active("herbs",day):
		return events.herbs.get("special_stock",0)
	return 0

func shortage_applies(s,item: String) -> bool:
	return active("shortage",s.day) and item in events.shortage.items

func historical_average(item: String,today: int,kind := "buy") -> Variant:
	var sum := 0
	var days := 0
	for date in quotes:
		if date<today and quotes[date].get(item,{}).has(kind):
			sum += quotes[date][item][kind]
			days += 1
	return float(sum)/days if days else null

func price(s,item: String) -> int:
	return adjusted(s,item,int(s.catalog[item].buy_price))

func adjusted(s,item: String,base: int) -> int:
	return _price(base,rates[item],shortage_applies(s,item),major.season.factor(s,item,s.day))

func _price(base: int,rate: int,shortage: bool,factor := 1.0) -> int:
	var multiplier := float(events.shortage.effect.purchase_multiplier) if shortage else 1.0
	return maxi(1,roundi(base * rate * multiplier * factor / 100.0))

func predict(s,id: String,day: int) -> Dictionary:
	var event: Dictionary = events.get("shortage",{})
	var shortage: bool = not event.is_empty() and not event.resolved and event.start<=day and day<=event.end and id in event.items
	var rate := _rate(s,id,day)
	var factor := major.season.factor(s,id,day)
	var cost := _price(s.catalog[id].buy_price,rate,shortage,factor)
	return {"buy":cost,"merchant":resale_from(cost),"visitor":_price(s.catalog[id].sell_price,rate,shortage,factor)}

func resale(s,item: String) -> int:
	var cost := price(s,item)
	return resale_from(cost)

func resale_from(cost: int) -> int:
	return mini(cost-1,floori(cost * market.resale_percent / 100.0))

func activity_result(s,id: String,p: Dictionary,text: String) -> void:
	var e: Dictionary = events[id]
	e.history.append({"day":s.day,"actor":p.id,"text":text})
	if e.heard and s.journal.entries.has(p.id):
		s.journal._log(s.journal.entries[p.id],s.day,"결과",text,id)
