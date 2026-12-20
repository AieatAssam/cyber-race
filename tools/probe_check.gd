extends SceneTree
# godot --headless -s tools/probe_check.gd
func _init():
	var f=load("res://console.gd").device_preset
	for c in [["Apple M4 GPU",8,2],["Apple A17 Pro GPU",8,1],["Apple A15 GPU",6,5],["Adreno (TM) 750",12,1],["Adreno (TM) 660",8,5],["Adreno (TM) 830",4,5],["Samsung Xclipse 950",0,1],["Mali-G720-Immortalis MC12",12,1],["Mali-G57 MC2",8,5],["Samsung Xclipse 940",8,1],["",8,5]]:
		assert(f.call(c[0],c[1])==c[2],str(c))
		if f.call(c[0],c[1])!=c[2]: printerr("FAIL ",c); quit(1); return
	print("probe ok")
	quit()
