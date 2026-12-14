extends RefCounted
## Original placeholder pixel art. No licensed textures are copied into this script.
## Rasterize once per mount profile / team / weapon / hero combination.
## All animation and image data is presentation-only.
const WIDTH := 96
const HEIGHT := 88
const FEET := 77
const PIXEL_SIZE := 0.039
const OUTLINE := Color("#29252f")
const TEAM := {1: Color("#4079c2"), 2: Color("#b74943")}
const MOUNTS := {
	&"tusker_rider": "boar",
	&"stagrider": "stag",
	&"pale_charger": "spectral",
	&"wolfback": "wolf",
	&"ridgeback": "wolf",
	&"alpha_pack_rider": "wolf",
	&"steam_walker": "mechanical",
	&"brassguard": "mechanical",
}
const ANIM_COUNTS := {&"idle": 2, &"walk": 6, &"attack": 4}
static var _cache: Dictionary = {}


static func profile_for(id: StringName) -> String:
	return String(MOUNTS.get(id, "horse"))


static func make(id: StringName, team: int, ranged: bool, hero: bool = false) -> AnimatedSprite3D:
	if not TEAM.has(team):
		return null
	var frames: SpriteFrames = frames_for(id, team, ranged, hero)
	var sprite := AnimatedSprite3D.new()
	sprite.name = "TinySwordsVisual"
	sprite.sprite_frames = frames
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.shaded = false
	sprite.pixel_size = PIXEL_SIZE * (1.12 if hero else 1.0)
	sprite.offset.y = FEET - HEIGHT * 0.5
	sprite.position.y = 0.08
	sprite.set_meta("tiny_role", "mounted_archer" if ranged else "mounted")
	sprite.set_meta("mount_profile", profile_for(id))
	if hero:
		var emblem := Label3D.new()
		emblem.text = "★"
		emblem.name = "HeroMarker"
		emblem.font_size = 32
		emblem.pixel_size = 0.018
		emblem.outline_size = 6
		emblem.modulate = Color("#ffdb75")
		emblem.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		emblem.position.y = 2.95
		sprite.add_child(emblem)
	sprite.play(&"idle")
	return sprite


static func frames_for(id: StringName, team: int, ranged: bool, hero: bool) -> SpriteFrames:
	var profile: String = profile_for(id)
	var key: String = "%s/%d/%s/%s" % [profile, team, str(ranged), str(hero)]
	if _cache.has(key):
		return _cache[key] as SpriteFrames
	var result := SpriteFrames.new()
	result.remove_animation(&"default")
	for animation in ANIM_COUNTS:
		result.add_animation(animation)
		result.set_animation_loop(animation, animation != &"attack")
		result.set_animation_speed(animation, 5.0 if animation == &"idle" else 10.0)
		for frame in range(int(ANIM_COUNTS[animation])):
			var img: Image = render_frame(profile, team, ranged, hero, animation, frame)
			result.add_frame(animation, ImageTexture.create_from_image(img))
	_cache[key] = result
	return result


static func portrait(id: StringName, team: int, ranged: bool, hero: bool) -> Texture2D:
	if not TEAM.has(team):
		return null
	return frames_for(id, team, ranged, hero).get_frame_texture(&"idle", 0)


static func render_frame(profile: String, team: int, ranged: bool, hero: bool, animation: StringName, frame: int) -> Image:
	var img: Image = Image.create_empty(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var accent: Color = TEAM.get(team, Color("#96969b"))
	var stride: int = roundi(sin(float(frame) * TAU / 6.0) * 7.0) if animation == &"walk" else 0
	var bob: int = -2 if animation == &"walk" and frame % 3 == 1 else 0
	var arm: int = [0, -3, 5, 2][clampi(frame, 0, 3)] if animation == &"attack" else 0
	var coat := Color("#92715a")
	match profile:
		"boar": coat = Color("#896050")
		"stag": coat = Color("#c28e58")
		"wolf": coat = Color("#858992")
		"spectral": coat = Color("#8cbdbd")
		"mechanical": coat = Color("#ba8a4c")
	var dark: Color = coat.darkened(0.32)
	var shade: Color = coat.darkened(0.16)
	var light: Color = coat.lightened(0.25)
	# Rear legs first; the opposite phase reads clearly when moving.
	_leg(img, 33, 56 + bob, 4, -stride, dark, true)
	_leg(img, 63, 55 + bob, 4, stride, dark, true)
	# Distinct tail silhouettes.
	if profile == "wolf":
		_poly(img, [26,49,17,41,7,40,11,50,23,57,29,55], OUTLINE)
		_poly(img, [24,50,17,44,11,43,15,49,24,54], shade)
	elif profile != "mechanical":
		_poly(img, [29,45,19,44,11,50,8,62,14,64,20,53,29,53], OUTLINE)
		_poly(img, [26,47,19,47,14,52,11,60,14,61,19,51,26,51], dark)
	# Mount torso with a stepped outline and solid shading.
	var body_top: int = 41 + bob
	_poly(img, [23,body_top+4,30,body_top,57,body_top,71,body_top+6,72,body_top+19,65,body_top+25,32,body_top+25,21,body_top+16], OUTLINE)
	_poly(img, [26,body_top+5,32,body_top+3,57,body_top+3,68,body_top+8,69,body_top+17,63,body_top+22,33,body_top+22,24,body_top+14], coat)
	_rect(img, 32, body_top + 16, 30, 6, shade)
	_rect(img, 31, body_top + 5, 21, 3, light)
	match profile:
		"mechanical":
			_rect(img, 31, body_top+5, 30, 15, OUTLINE)
			_rect(img, 33, body_top+7, 26, 11, Color("#d8ae66"))
			_rect(img, 39, body_top+9, 14, 7, Color("#605961"))
			_rect(img, 55, body_top-7, 7, 9, OUTLINE)
			_rect(img, 57, body_top-6, 3, 7, shade)
			_poly(img, [66,body_top+4,79,body_top+1,84,body_top+6,84,body_top+15,68,body_top+15], OUTLINE)
			_rect(img, 70,body_top+5,11,7,light)
			_rect(img, 77,body_top+6,3,3,accent.lightened(0.4))
		"boar", "wolf":
			var top: int = body_top + (2 if profile == "boar" else -2)
			_poly(img, [62,top+7,67,top-2,71,top-8,76,top-1,81,top+5,89,top+9,89,top+16,76,top+19,66,top+15], OUTLINE)
			_poly(img, [66,top+8,70,top+1,72,top-4,75,top+2,80,top+8,86,top+10,86,top+14,76,top+16,69,top+13], coat)
			_rect(img, 78,top+7,3,3,OUTLINE)
			_rect(img, 86,top+10,3,4,dark)
			if profile == "boar":
				_poly(img, [81,top+15,90,top+14,86,top+21,80,top+19], Color("#f0dec1"))
			else:
				_rect(img, 79,top+14,4,2,Color("#ebe5d3"))
		_:
			# Equine and deer necks, ears, and face.
			_poly(img, [59,body_top+9,64,body_top-16,70,body_top-22,70,body_top-28,75,body_top-25,77,body_top-19,82,body_top-16,89,body_top-8,86,body_top-1,75,body_top-2,70,body_top+12], OUTLINE)
			_poly(img, [63,body_top+6,67,body_top-15,72,body_top-20,73,body_top-24,75,body_top-18,80,body_top-14,85,body_top-8,84,body_top-4,73,body_top-5,68,body_top+8], coat)
			_poly(img, [66,body_top-15,72,body_top-19,69,body_top-5,66,body_top+4,63,body_top+4], dark)
			_rect(img, 77, body_top-14, 3, 3, OUTLINE)
			_rect(img, 82, body_top-7, 3, 2, shade)
			if profile == "stag":
				_rect(img, 70, body_top-36, 3, 11, OUTLINE)
				_rect(img, 65, body_top-37, 7, 3, OUTLINE)
				_rect(img, 64, body_top-42, 3, 7, OUTLINE)
				_rect(img, 76, body_top-38, 3, 13, OUTLINE)
				_rect(img, 77, body_top-40, 6, 3, OUTLINE)
			elif profile == "spectral":
				_rect(img, 77, body_top-14, 3, 3, Color("#d9fff1"))
	# Two front legs above the body.
	_leg(img, 38, 59 + bob, 5, stride, coat, false)
	_leg(img, 67, 57 + bob, 5, -stride, coat, false)
	# Saddle blanket, rider silhouette and helm, in clear team colors.
	_rect(img, 39,body_top+1,20,12,OUTLINE)
	_rect(img, 41,body_top+3,16,7,accent.darkened(0.16))
	_rect(img, 41,body_top+10,16,2,Color("#e7bc65"))
	var y: int = 22 + bob
	_poly(img, [38,y+5,48,y+5,56,y+11,56,y+26,51,y+32,45,y+31,43,y+22,36,y+18], OUTLINE)
	_poly(img, [40,y+7,48,y+7,53,y+12,53,y+24,49,y+29,46,y+28,45,y+20,39,y+17], accent)
	_rect(img, 41,y+10,9,3,accent.lightened(0.35))
	_rect(img, 45,y+23,9,7,Color("#54445a"))
	_rect(img, 50,y+29,5,3,OUTLINE)
	_rect(img, 40,y-9,15,17,OUTLINE)
	_rect(img, 42,y-7,11,6,accent.lightened(0.15))
	_rect(img, 43,y-1,10,6,Color("#e8bf96"))
	_rect(img, 50,y+1,3,2,OUTLINE)
	_rect(img, 41,y-2,13,3,Color("#c8c6bc"))
	if hero:
		_rect(img, 42,y-12,3,5,Color("#efc85d"))
		_rect(img, 47,y-13,3,6,Color("#efc85d"))
		_rect(img, 52,y-12,3,5,Color("#efc85d"))
	else:
		_rect(img, 44,y-12,4,4,accent)
	_rect(img, 52,y+10+arm,10,5,OUTLINE)
	_rect(img, 54,y+11+arm,7,3,Color("#d8ad85"))
	if ranged:
		_poly(img,[65,y+1,70,y+7,72,y+15,70,y+22,65,y+28,63,y+25,67,y+19,68,y+12,63,y+4],OUTLINE)
		_rect(img, 65,y+5,2,20,Color("#d3b483"))
		if animation == &"attack":
			_rect(img, 58,y+13+arm,24,2,Color("#cdbd9d"))
			_poly(img,[82,y+11+arm,88,y+14+arm,82,y+17+arm],Color("#e1e7e8"))
	else:
		var tip: int = 91 if animation == &"attack" and frame == 2 else 88
		var wy: int = y + 13 + arm
		_poly(img,[44,wy+5,46,wy+8,tip-6,wy-4,tip,wy-8,tip-8,wy-9],OUTLINE)
		_poly(img,[47,wy+5,tip-7,wy-6,tip-2,wy-8,tip-7,wy-9],Color("#e0dfd4"))
	return img


static func _leg(img: Image, x: int, y: int, w: int, stride: int, color: Color, rear: bool) -> void:
	var foot: int = x + stride
	_poly(img,[x-w,y,x+w,y,x+w-1,y+7,foot+3,FEET-4,foot+5,FEET,foot-4,FEET,foot-4,FEET-5,x-w,y+6],OUTLINE)
	_poly(img,[x-w+2,y+1,x+w-2,y+1,x+w-3,y+6,foot+1,FEET-5,foot-2,FEET-5,x-w+2,y+6],color.darkened(0.13) if rear else color)


static func _rect(img: Image, x: int, y: int, w: int, h: int, tint: Color) -> void:
	var rect := Rect2i(x,y,w,h).intersection(Rect2i(0,0,WIDTH,HEIGHT))
	if rect.has_area():
		img.fill_rect(rect,tint)


static func _poly(img: Image, xy: Array, tint: Color) -> void:
	# Scanline fill at pixel centers. No antialiasing or renderer dependency.
	var ymin: int = HEIGHT
	var ymax: int = 0
	for i in range(1,xy.size(),2):
		ymin = mini(ymin,int(xy[i]))
		ymax = maxi(ymax,int(xy[i]))
	for y in range(maxi(0,ymin),mini(HEIGHT,ymax)):
		var hits: Array[float] = []
		var scan: float = float(y) + 0.5
		for i in range(0,xy.size(),2):
			var j: int = (i+2) % xy.size()
			var ay: float = float(xy[i+1])
			var by: float = float(xy[j+1])
			if (ay <= scan and by > scan) or (by <= scan and ay > scan):
				var ax: float = float(xy[i])
				var bx: float = float(xy[j])
				hits.append(ax+(scan-ay)*(bx-ax)/(by-ay))
		hits.sort()
		for i in range(0,hits.size()-1,2):
			var left: int = ceili(hits[i]-0.5)
			var right: int = ceili(hits[i+1]-0.5)
			_rect(img,left,y,right-left,1,tint)
