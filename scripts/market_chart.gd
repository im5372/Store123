extends Control

const GREEN := Color("#24695f")
const FORECAST := Color("#53559d")
const BROWN := Color("#765a40")
const GOLD := Color("#ac6027")
var actual := {}
# Reserved for explicitly disclosed quotes. Never read the world's future schedule.
var forecast := {}
var today := 1
var average
var points := {}
var hovered := -1

func plot(history: Dictionary, day: int, cost, disclosed: Dictionary = {}) -> void:
	actual = history
	forecast = disclosed
	today = day
	average = cost
	hovered = -1
	points.clear()
	queue_redraw()

func _ready() -> void:
	mouse_exited.connect(_focus.bind(-1))
	resized.connect(queue_redraw)

func _focus(day: int) -> void:
	if hovered != day:
		hovered = day
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventScreenDrag:
		var nearest := -1
		var distance := 28.0
		for day in points:
			var d: float = points[day].distance_to(event.position)
			if d<distance:
				nearest = day
				distance = d
		_focus(nearest)

func _text(pos: Vector2, value: String, color: Color, width: float) -> void:
	draw_string(get_theme_default_font(),pos,value,HORIZONTAL_ALIGNMENT_CENTER,width,16,color)

func _draw() -> void:
	points.clear()
	if actual.is_empty():
		return
	var values := actual.duplicate()
	for day in forecast:
		if day>today:
			values[day] = forecast[day]
	var days := values.keys()
	days.sort()
	var prices := values.values()
	if average!=null:
		prices.append(average)
	var first := int(days.front())
	var span := int(days.back())-first
	var step := maxf(1,ceilf((prices.max()-prices.min())/3.0))
	var low := maxf(0,floorf((prices.min()+prices.max())/2.0)-2*step)
	var area := Rect2(62,40,size.x-100,size.y-80)
	for i in 5:
		var y := area.end.y-area.size.y*i/4
		draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color("#dccbab"),1)
		_text(Vector2(0,y+5),str(int(low+i*step)),BROWN,50)
	_text(Vector2(0,18),"은자",BROWN,50)
	if average!=null:
		var y: float = area.end.y-area.size.y*(average-low)/(4*step)
		draw_dashed_line(Vector2(area.position.x,y),Vector2(area.end.x,y),GOLD,2,7)
	var day_spacing := area.size.x/maxi(1,span)
	var last_tick := -100.0
	var prev := -1
	for day in days:
		var x: float = area.position.x+area.size.x*((day-first)/float(span) if span else 0.5)
		var y: float = area.end.y-area.size.y*(values[day]-low)/(4*step)
		var point := Vector2(x,y)
		points[day] = point
		if day==today:
			draw_line(Vector2(x,area.position.y),Vector2(x,area.end.y),GREEN.lightened(0.5),2)
		if day==today or (x-last_tick>58 and absf(today-day)*day_spacing>58):
			_text(Vector2(x-34,size.y-10),str(day)+"일",GREEN if day==today else BROWN,68)
			last_tick = x
		if prev==day-1:
			if day>today:
				draw_dashed_line(points[prev],point,FORECAST,2,6)
			else:
				draw_line(points[prev],point,GREEN,3,true)
		prev = day
	for day in days:
		var color := GOLD if day==today else (GREEN if day<today else FORECAST)
		draw_circle(points[day],9 if day==today or day==hovered else 6,color,true,-1,true)
		draw_circle(points[day],3,Color.WHITE)
	if points.has(hovered):
		var p: Vector2 = points[hovered]
		var box := Rect2(clampf(p.x-85,0,size.x-170),p.y-38,170,30)
		draw_rect(box,GREEN)
		_text(box.position+Vector2(0,21),"%d일 · %s%d은자" % [hovered,"예상 " if hovered>today else "",values[hovered]],Color.WHITE,170)
