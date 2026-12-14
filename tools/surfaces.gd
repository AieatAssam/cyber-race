extends SceneTree
## Bake seamless tangent slopes, micro-height and ambient occlusion into RGBA.
## Run once with godot --headless --script tools/surfaces.gd.
const N=256
func _initialize():
	for kind in ["asphalt","concrete","panel","carbon","glass","cladding"]:
		var noise=FastNoiseLite.new()
		noise.seed=kind.hash()
		noise.frequency=.09 if kind!="glass" else .035
		var field=noise.get_seamless_image(N,N)
		var img=Image.create(N,N,false,Image.FORMAT_RGBA8)
		for y in N:
			for x in N:
				var v=field.get_pixel(x,y).r
				match kind:
					"carbon": v=.5+.32*sin(x*PI/4.)*sin(y*PI/4.)+.12*v
					"panel": v=.64*v+.25*float(x%128>2 and y%64>1)
					"concrete": v=pow(v,.75)
					"cladding": v=v*.56+.36*float(x%32>1)
					"glass": v=.38+.22*v+.09*sin(x*TAU/32.+v)
					"asphalt": v=v*.62+.38*field.get_pixel((x*7)%N,(y*7)%N).r
				field.set_pixel(x,y,Color(v,v,v))
		for y in N:
			for x in N:
				var h=field.get_pixel(x,y).r
				var dx=h-field.get_pixel((x+1)%N,y).r
				var dy=h-field.get_pixel(x,(y+1)%N).r
				img.set_pixel(x,y,Color(.5+dx,.5+dy,h,1.-maxf(0.,.53-h)*.8))
		assert(img.save_png("res://surfaces/"+kind+".png")==OK)
	quit()
