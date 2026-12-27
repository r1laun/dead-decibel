extends Control
## Screen-printed field manual. Shared by the pocket guide and onboarding.
const INK := Color("e7dfbf")
const SIGNAL := Color("ff8055")
const LAMP := Color("cbe396")
const PAPER := Color("161e1b")
var page := 0:
	set(v):
		page = v
		queue_redraw()

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size.y = 134

func _line(points: Array, color := INK, weight := 2.0) -> void:
	var pen := PackedVector2Array()
	for i in range(0, points.size(), 2):
		pen.append(Vector2(points[i], points[i+1]))
	draw_polyline(pen, color, weight, true)

func _box(x: float, y: float, w: float, h: float, col := INK) -> void:
	draw_rect(Rect2(x,y,w,h), PAPER)
	draw_rect(Rect2(x,y,w,h), col, false, 2.0)

func _ring(x: float, y: float, radius: float, col := INK) -> void:
	draw_circle(Vector2(x,y), radius, PAPER)
	draw_circle(Vector2(x,y), radius, col, false, 2.0, true)

func _helmet(x: int, y: int) -> void:
	_box(x-22,y-17,44,34)
	_box(x-17,y-10,35,12,LAMP)
	_line([x-15,y+9,x-5,y+9])
	_ring(x-21,y+1,6)
	_line([x-10,y-17,x-10,y-26,x-4,y-31])
	for i in 3:
		_line([x+4+i*4,y+6,x+4+i*4,y+11],INK,1.0)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size), PAPER)
	var scale_factor := minf(size.x / 360.0, size.y / 150.0)
	draw_set_transform(size/2.0 - Vector2(180,75)*scale_factor, 0, Vector2.ONE * scale_factor)
	for i in 22:
		_line([22+i*14,129,36+i*14,115],Color(INK,.13),1.0)
	_line([16,125,342,125],Color(INK,.48),1.0)
	match page:
		0: # Headset and boom mic
			for r in [53,59]:
				draw_arc(Vector2(174,75),r,PI,TAU,48,INK,2.5,true)
			_helmet(174,72)
			for x in [114,214]:
				_box(x,61,20,39,LAMP)
				for i in 4:
					_line([x+5,70+i*6,x+15,70+i*6],LAMP,1.0)
			_line([225,100,214,111,186,111],SIGNAL,3.5)
			_box(175,107,16,8,SIGNAL)
			for i in 3:
				draw_arc(Vector2(235,80),13+i*8,-.75,.75,14,LAMP,2.0,true)
		1: # Kneeling chassis, bent leg and muted step
			_helmet(139,42)
			_line([120,62,97,88,121,99,152,63,120,62])
			_line([108,88,75,117,116,117,119,124,62,124,62,113,97,79])
			_line([120,99,162,87,175,115,196,120,196,124,162,124,151,101,125,111,108,106])
			_ring(159,94,8)
			_line([133,69,157,78,181,60],INK,7)
			_ring(154,76,6)
			_line([76,27,76,67,65,56,76,67,87,56],LAMP,3)
			_box(232,67,11,26)
			_line([243,68,258,55,258,104,243,92])
			for i in 3:
				draw_arc(Vector2(257,80),11+i*8,-.75,.75,14,INK,2,true)
			_line([224,113,289,47],SIGNAL,4)
		2: # Flashlight, light cone and open drawer
			draw_colored_polygon(PackedVector2Array([Vector2(132,65),Vector2(278,16),Vector2(278,119),Vector2(132,90)]),Color(LAMP,.16))
			_box(45,67,65,19)
			for i in 7:
				_line([53+i*6,70,49+i*6,83],INK,1.3)
			_line([108,68,123,58,134,58,134,95,122,95,108,86,108,68])
			_line([148,65,212,42],LAMP)
			_line([148,87,193,98],LAMP)
			_box(226,46,78,77)
			_box(231,51,68,28)
			_line([255,65,274,65])
			_line([226,83,209,95,286,95,304,83])
			_box(209,95,77,28)
			_line([239,109,256,109])
			_line([215,13,215,45,206,36,215,45,224,36],SIGNAL,3)
		3: # Cooling impeller and vented locker
			_ring(102,72,46)
			for i in 5:
				var dir := Vector2.RIGHT.rotated(i*TAU/5)
				var center := Vector2(102,72)
				draw_line(center,center+dir*28,INK,6,true)
				draw_circle(center+dir*27,10,INK)
			_ring(102,72,9)
			_line([59,112,145,30],SIGNAL,4)
			_line([162,76,206,76,195,65,206,76,195,87],LAMP,3)
			_box(228,19,63,105)
			_box(234,25,51,93)
			for i in 4:
				_line([245,36+i*6,275,36+i*6])
			_line([244,76,244,88],LAMP,4)
		4: # Four independent circuits wired to the airlock
			for i in 4:
				var y := 30+i*28
				_line([90,y,131+i*9,y,131+i*9,71,197,71],LAMP,1.6)
				_ring(81,y,10,LAMP)
				_line([77,y,81,y+4,87,y-5],LAMP)
			_box(195,15,98,109)
			_box(202,22,84,102)
			_line([245,22,245,54,233,69,245,84,245,124])
			_ring(245,69,18,SIGNAL)
			_line([234,69,255,69,246,60,255,69,246,78],SIGNAL,3)
