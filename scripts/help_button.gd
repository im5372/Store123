extends Button
## A normal tap activates the item. Holding opens help instead.
signal activated
var held := false
var timer: Timer

func configure(help: String, show_help: Callable) -> void:
	tooltip_text = help
	timer = Timer.new()
	timer.wait_time = 0.55
	timer.one_shot = true
	add_child(timer)
	timer.timeout.connect(func():
		held = true
		# The popup will receive the release. Clear the button press before focus moves.
		disabled = true
		disabled = false
		show_help.call(help))
	button_down.connect(func():
		held = false
		timer.start())
	button_up.connect(timer.stop)
	pressed.connect(func():
		if not held:
			activated.emit())
