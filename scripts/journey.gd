extends RefCounted
## One active run. Static catalog and rule tables come from the current game files.
const Shop = preload("res://scripts/shop_state.gd")
const Discovery = preload("res://scripts/discovery.gd")
var item_notices := []
const VERSION := 1
const FIELDS := {
	"shop":["run_id","medical_contribution","day","silver","warehouse_level","inventory",
		"unit_costs","supplier_trades","supplier_stock","new_today","interest_id","interest_checked_day","people","priority",
		"queue","current","opened","total","visit","rng"],
	"activities":["rng","contest_rng","tournament","last_day","last_morning","broken_day","reports","reported"],
	"joint":["rng","pending","taught"],
	"story":["episodes","rng","chain","chains","spoken","requests","delivered","inbox","last_choice"],
	"care":["plans","supplied"],
	"major":["selected","notes","records","pending"],
	"world":["events","alerts","rng","market_day","rates","quotes"],
	"delivery":["orders"],
	"notebook":["plans","serial"],
	"specials":["records"],
	"guild":["records","offers","offer_day"],
	"journal":["entries","announcements","chapters","read_pages"],
	"defense":["preparation","result","rng"]
}
var state: Shop
var generation := 0
var ui := {}
var directory := "user://"
var error := ""
var legacy := preload("res://scripts/legacy.gd").new()
var perk := "none"
var unlocks := []
var discoveries := []
var pending_record := false
const MAX_BYTES := 134217728
var recovered := false

func systems(s: Shop) -> Dictionary:
	return {"shop":s,"activities":s.activities,"joint":s.activities.joint,"story":s.story,
		"care":s.story.care,"specials":s.specials,"notebook":s.notebook,"delivery":s.delivery,"guild":s.guild,"major":s.world.major,"world":s.world,"journal":s.journal,"defense":s.defense}

func snapshot() -> Dictionary:
	var parts := systems(state)
	var data := {}
	for name in FIELDS:
		var fields := {}
		for field in FIELDS[name]:
			var value = parts[name][field]
			fields[field] = [value.seed,value.state] if value is RandomNumberGenerator else value
		data[name] = fields
	return {"generation":generation,"perk":perk,"ui":ui,"systems":data}

# Godot serializes containers by value. Store each shared container only once,
# then refer back to its index. Identical but independent inventories stay distinct.
func _pack(value, seen: Dictionary):
	if not (value is Dictionary or value is Array):
		return value
	var bucket: Array = seen.get_or_add(hash(value),[])
	for entry in bucket:
		if is_same(entry.value,value):
			return Vector2i(entry.index,0)
	bucket.append({"index":seen.count,"value":value})
	seen.count += 1
	if value is Array:
		var list := []
		for item in value:
			list.append(_pack(item,seen))
		return list
	var map := {}
	for key in value:
		map[key] = _pack(value[key],seen)
	return map

func _unpack(value, seen: Array):
	if value is Vector2i:
		return seen[value.x] if value.x >= 0 and value.x < seen.size() else null
	if value is Array or value is Dictionary:
		seen.append(value)
		for key in (value.size() if value is Array else value.keys()):
			value[key] = _unpack(value[key],seen)
	return value

func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish()

func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path,FileAccess.READ)
	if f == null or f.get_length() < 40 or f.get_length() > MAX_BYTES:
		return {}
	var digest := f.get_buffer(32)
	var bytes := f.get_buffer(f.get_length()-32)
	if _digest(bytes) != digest:
		return {}
	var data = bytes_to_var(bytes)
	if not data is Dictionary or data.get("version") != VERSION or not data.get("data") is Dictionary:
		return {}
	return data.data

func _replace(path: String,bytes: PackedByteArray) -> bool:
	var tmp := path+".tmp"
	var file := FileAccess.open(tmp,FileAccess.WRITE)
	if not file:
		return false
	file.store_buffer(bytes)
	file.flush()
	var good := file.get_error() == OK
	file.close()
	if not good or FileAccess.get_file_as_bytes(tmp) != bytes:
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),ProjectSettings.globalize_path(path)) == OK

func _write(file: String,data: Dictionary) -> bool:
	var body := var_to_bytes({"version":VERSION,"data":data})
	var bytes := _digest(body)
	bytes.append_array(body)
	var path := directory.path_join(file)
	if bytes.size() > MAX_BYTES or not _replace(path,bytes):
		error = "저장하지 못했습니다. 저장 공간을 확인해 주세요."
		return false
	# Mirror the exact committed slot, including the completed status.
	if not _replace(path+".bak",bytes):
		error = "백업을 저장하지 못했습니다."
	return true

func _profile() -> Dictionary:
	for suffix in ["",".bak"]:
		var profile := _read(directory.path_join("profile.dat"+suffix))
		if profile.get("generation") is int and profile.generation >= 0 and profile.get("history") is Array and profile.get("chronicles") is Dictionary:
			var upgrading: bool = profile.get("legacy_version",0) < 1
			legacy.migrate(profile)
			if not profile.has("item_discoveries"):
				Discovery.migrate(profile,Shop.new().catalog)
				upgrading = true
			if upgrading and not _write("profile.dat",profile):
				return {}
			return profile
	for suffix in ["",".bak"]:
		if FileAccess.file_exists(directory.path_join("profile.dat"+suffix)):
			error = "영구 기록을 읽지 못했습니다. 파일을 확인해 주세요."
			return {}
	var defaults := {"item_discoveries":{},"generation":0,"chronicles":{},"history":[],"backgrounds":["basic"],"titles":[],"perks":[]}
	legacy.migrate(defaults)
	return defaults

func select(group: String,id: String) -> bool:
	var profile := _profile()
	if profile.is_empty() or group not in ["titles","backgrounds"] or not legacy.rules[group].has(id) or id not in profile[group]:
		return false
	if group == "backgrounds" and not legacy.visuals.available(id):
		return false
	profile["title" if group == "titles" else "background"] = id
	error = ""
	return _write("profile.dat",profile)

func start(seed_value: int,choice := "none",with_soyeon = null,days := 0) -> bool:
	var profile := _profile()
	if pending_record or profile.is_empty() or choice not in profile.perks or not legacy.rules.perks.has(choice):
		return false
	var fresh := Shop.new()
	fresh.new_run(seed_value,with_soyeon,days)
	legacy.apply(fresh,choice)
	var previous := [state,generation,ui,perk]
	perk = choice
	state = fresh
	generation = maxi(generation,profile.generation)+1
	ui = {}
	if not save():
		state = previous[0]
		generation = previous[1]
		ui = previous[2]
		perk = previous[3]
		return false
	item_notices.clear()
	unlocks.clear()
	discoveries.clear()
	profile.generation = generation
	_write("profile.dat",profile)
	recovered = false
	return true

func save() -> bool:
	error = ""
	if state == null:
		return false
	var data := _pack(snapshot(),{"count":0}) as Dictionary
	if not _write("active_run.dat",data):
		return false
	if not _collect_items():
		return false
	return state.defense.result.is_empty() or _record(state.defense.result,snapshot().systems.shop)

func _collect_items() -> bool:
	if not state.people.values().any(func(p): return p.item_effects.any(func(e): return e.has("public_use"))):
		return true
	var profile := _profile()
	if profile.is_empty():
		return false
	var notices := []
	if Discovery.collect(profile,state.people,state.run_id,generation,notices):
		if not _write("profile.dat",profile):
			return false
		item_notices.append_array(notices)
	return true

# History and its discovery index are committed together. The completed slot
# (or last_defense with a matching preparation) is the replay log on restart.
func _record(report: Dictionary, shop: Dictionary) -> bool:
	pending_record = true
	var profile := _profile()
	if profile.is_empty() or report.get("run_id","") != shop.get("run_id") or not report.has("ending"):
		error = "여정 기록을 확인할 수 없습니다."
		return false
	for row in profile.history:
		if row.run_id == report.run_id:
			pending_record = false
			return true
	Discovery.collect(profile,report.roster,report.run_id,generation,[])
	var ids := [report.ending]
	for person in report.roster.values():
		if person.ending not in ["herb_open","blade_open"]:
			ids.append(person.ending)
	var found := []
	for id in ids:
		if not profile.chronicles.has(id):
			found.append(id)
			profile.chronicles[id] = {"generation":generation,"first_run":report.run_id,"count":0}
		profile.chronicles[id].count += 1
	var visits := {}
	for id in shop.people:
		visits[id] = shop.people[id].visits.duplicate(true)
	var capacity := int(Shop.new().config.warehouse_capacities[shop.warehouse_level])
	profile.history.append({"generation":generation,"perk":perk,"run_id":report.run_id,"silver":shop.silver,
		"capacity":capacity,"report":report.duplicate(true),"visits":visits})
	var awarded := legacy.award(profile,profile.history.back())
	profile.generation = maxi(profile.generation,generation)
	if not _write("profile.dat",profile):
		return false
	unlocks = awarded
	discoveries = found
	pending_record = false
	return true

func _restore(data: Dictionary) -> bool:
	if not data.get("systems") is Dictionary or not data.get("ui") is Dictionary:
		return false
	for key in ["page","selected","message"]:
		if not data.ui.get(key,"") is String:
			return false
	for key in ["reading","shopping"]:
		if not data.ui.get(key,false) is bool:
			return false
	var s := Shop.new()
	s.activities = Shop.Activities.new()
	s.activities.economy = s.economy
	s.story = Shop.Story.new()
	s.world = Shop.World.new()
	s.journal = Shop.Journal.new()
	s.activities.effects.bind_public_records(s)
	s.defense = Shop.Defense.new()
	if not data.systems.get("shop") is Dictionary or not data.systems.shop.get("people") is Dictionary:
		return false
	var calendar = data.systems.get("major",{})
	if not calendar is Dictionary or not calendar.get("records",{}) is Dictionary:
		return false
	var final_event = calendar.get("records",{}).get("invasion",{})
	if not final_event is Dictionary or final_event.get("day",10) not in [10,15,20,30]:
		return false
	s.config.invasion_day = int(final_event.get("day",10))
	s.configure_cast(data.systems.shop.people.has("soyeon"),data.systems.shop.people.has("hayeon"))
	var migrate: bool = data.systems.get("journal") is Dictionary and not data.systems.journal.has("announcements")
	data.systems.get_or_add("delivery",{"orders":[]})
	data.systems.get_or_add("notebook",{"plans":[],"serial":0})
	data.systems.get_or_add("specials",{"records":[]})
	data.systems.get_or_add("guild",{"records":[],"offers":[],"offer_day":0})
	var parts := systems(s)
	for name in FIELDS:
		if name=="major":
			var prior = data.systems.get_or_add("major",{"selected":{},"notes":[]})
			if not prior is Dictionary:
				return false
			prior.get_or_add("records",{})
			prior.get_or_add("pending",{})
		var fields = data.systems.get(name)
		if not fields is Dictionary:
			return false
		# Older slots predate both the market and the independent supplier ledger.
		if name=="shop":
			fields.get_or_add("supplier_trades",[])
			fields.get_or_add("unit_costs",{})
		elif name=="world" and not fields.has("market_day") and not fields.has("rates"):
			s.world.set_market(s)
			fields.market_day = s.world.market_day
			fields.rates = s.world.rates
		if name=="story":
			fields.get_or_add("episodes",{})
		if name=="journal":
			fields.get_or_add("announcements",[])
			fields.get_or_add("chapters",{})
			fields.get_or_add("read_pages",{})
		if name=="world":
			fields.get_or_add("quotes",{})
		for field in FIELDS[name]:
			var value = fields.get(field)
			var dest = parts[name][field]
			if dest is RandomNumberGenerator:
				if not value is Array or value.size()!=2 or not value[0] is int or not value[1] is int:
					return false
				dest.seed = value[0]
				dest.state = value[1]
			elif typeof(dest) != typeof(value):
				return false
			elif dest is Array and dest.is_typed():
				dest.assign(value)
			else:
				parts[name][field] = value
	for i in s.specials.records.size():
		var e = s.specials.records[i]
		if not e is Dictionary or e.get("id")!=i+1 or not s.specials.rules.events.has(e.get("kind")):
			return false
		if not e.get("day") is int or e.day<2 or e.day>=s.config.invasion_day or e.get("segment")!=floori(float(e.day-1)/s.specials.SPAN):
			return false
		if not e.has_all(["target","title","stock","result","status","reason","executed","cancelled","booked"]):
			return false
		if e.target!="" and not s.people.has(e.target):
			return false
	for p in s.notebook.plans:
		if not p is Dictionary or not s.notebook.valid(s,p) or not p.get("id") is String:
			return false
		if not p.get("progress") is int or not p.get("done") is bool or not p.get("completed_day") is int:
			return false
	for segment in s.world.major.selected:
		if not segment is int or not s.world.major.selected[segment] is String:
			return false
	if s.world.major.records.is_empty():
		s.world.major.migrate(s)
	if not s.world.major.valid_save(s):
		return false
	s.world.major.draw_seed = s.rng.seed
	s.world.major.season.bind_story(s)
	var contest: Dictionary = s.world.major.records.get("tournament",{})
	s.activities.contest_day = 0 if contest.get("status")=="취소" else contest.get("day",0)
	if s.world.market_day!=s.day:
		return false
	for id in s.catalog:
		if not s.world.rates.has(id) and s.catalog[id].get("catalog_revision",1)==2:
			s.world.rates[id] = s.world._rate(s,id,s.day)
		if not s.world.rates.get(id) is int or s.world.rates[id]<=0:
			return false
	for day in s.world.quotes:
		if not day is int or day<1 or day>s.day or not s.world.quotes[day] is Dictionary:
			return false
		for row in s.world.quotes[day].values():
			for kind in ["buy","merchant","visitor"]:
				if not row is Dictionary or not row.get(kind) is int or row[kind]<0:
					return false
	s.world.record_prices(s)
	if s.run_id.is_empty() or s.day < 1 or s.day > s.config.invasion_day or s.silver < 0:
		return false
	if s.warehouse_level < 0 or s.warehouse_level >= s.config.warehouse_capacities.size():
		return false
	if data.ui.get("selected","") != "" and not s.catalog.has(data.ui.selected):
		return false
	for id in s.profiles:
		if not s.people.get(id) is Dictionary or s.people[id].get("id") != id:
			return false
		var person: Dictionary = s.people[id]
		s.activities.initialize_growth(person)
		s.economy.initialize(person)
		if s.journal.entries.has(id) and not s.journal.entries[id].has("progress"):
			s.journal.entries[id].progress = person.progress
		if not person.get("visits") is Array or not person.get("requests") is Array or not person.get("stock") is Dictionary:
			return false
	for request in s.people.jang.requests:
		if request.get("options",{}).has("saber"):
			request.options.get_or_add("steel_saber",1)
	for item in s.inventory:
		if not s.catalog.has(item) or typeof(s.inventory[item]) not in [TYPE_INT,TYPE_FLOAT] or s.inventory[item] < 0:
			return false
	for item in s.unit_costs:
		var costs = s.unit_costs[item]
		if not costs is Array or costs.size()!=s.inventory.get(item,-1):
			return false
		for cost in costs:
			if cost!=null and (not cost is int or cost<=0):
				return false
	for id in s.queue:
		if not s.profiles.has(id):
			return false
	if not s.current.is_empty():
		if not is_same(s.current,s.people.get(s.current.get("id"))) or s.current.visits.is_empty() or not is_same(s.visit,s.current.visits.back()):
			return false
	if s.invasion_reached() != (not s.defense.preparation.is_empty()):
		return false
	if not s.defense.result.is_empty():
		return false
	if migrate:
		s.journal.migrate_notices(s)
	if s.guild.offer_day==0:
		s.guild.refresh(s)
	Discovery.restore_evidence(s.people,s.journal.entries,s.catalog)
	for d in range(1,s.day+int(s.opened and s.current.is_empty())):
		if not s.journal.chapters.has(d):
			s.journal.chapters[d] = Shop.Chronicle.page(s,d)
	state = s
	ui = data.ui
	generation = data.generation
	return true

func resume() -> bool:
	item_notices.clear()
	state = null
	error = ""
	recovered = false
	var profile := _profile()
	if profile.is_empty():
		return false
	generation = profile.generation
	var path := directory.path_join("active_run.dat")
	for suffix in ["",".bak"]:
		var saved := _read(path+suffix)
		if saved.is_empty():
			continue
		var data: Dictionary = _unpack(saved,[])
		if not data.get("generation") is int or data.generation < maxi(1,generation) or not data.get("systems") is Dictionary:
			continue
		if not data.systems.get("defense") is Dictionary or not data.systems.defense.get("result") is Dictionary:
			continue
		perk = data.get("perk","none")
		if not data.systems.defense.result.is_empty():
			generation = data.generation
			_record(data.systems.defense.result,data.systems.shop)
			return false
		if _restore(data):
			# A crash between the two commits must not reopen a resolved battle.
			var last := Shop.Defense.new()
			if state.invasion_reached() and last.load_result(directory.path_join("last_defense.dat")) and last.result.get("run_id") == state.run_id:
				_record(last.result,data.systems.shop)
				state = null
				return false
			recovered = suffix != ""
			if generation > profile.generation:
				profile.generation = generation
				_write("profile.dat",profile)
			return _collect_items()
	if FileAccess.file_exists(path):
		error = "저장된 여정을 읽을 수 없습니다."
	return false
