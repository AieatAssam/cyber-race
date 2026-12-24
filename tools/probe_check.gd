extends SceneTree
# godot --headless -s tools/probe_check.gd
var bad=0
func same(got,want,what):
	if got!=want: bad+=1; printerr("FAIL ",what," got ",got," want ",want)
func _init():
	var con=load("res://console.gd")
	for c in [["Adreno (TM) 750",12,1],["Adreno (TM) 660",8,5],["Adreno (TM) 830",4,5],["Samsung Xclipse 950",0,1],["Mali-G720-Immortalis MC12",12,1],["Mali-G57 MC2",8,5],["Samsung Xclipse 940",8,1],["",8,5]]:
		same(con.device_preset(c[0],c[1]),c[2],c)
	# Name, chip, memory, screen. Newest last within each family: a faster chip on the same screen must never start lower.
	for d in [["iPhone XS","A12",3.7,2436*1125],["iPhone 11","A13",3.7,1792*828],["iPhone 12","A14",3.7,2532*1170],["iPhone 13, 14","A15",5.6,2532*1170],["iPhone 15","A16",5.6,2556*1179],["iPhone 14 Pro Max","A16",5.6,2796*1290],["iPhone 15 Pro","A17 Pro",7.5,2556*1179],["iPhone 16","A18",7.5,2556*1179],["iPhone 16 Pro","A18 Pro",7.5,2622*1206],["iPhone 17","A19",7.5,2622*1206],["iPhone 17 Pro Max","A19 Pro",11.5,2868*1320],["a later iPhone","A23 Pro",11.5,2868*1320],
		["iPad 9","A13",2.8,2160*1620],["iPad 10","A14",3.7,2360*1640],["iPad Pro 2018","A12X",3.7,2732*2048],["iPad mini 7","A17 Pro",7.5,2266*1488],["iPad Air M1","M1",7.5,2360*1640],["iPad Pro 12.9 M1","M1",7.5,2732*2048],["iPad Pro 12.9 M2","M2",7.5,2732*2048],["iPad Air 13 M3","M3",7.5,2732*2048],["iPad Pro 13 M4","M4",7.5,2752*2064],["iPad Pro 13 M5","M5",11.5,2752*2064],["a later iPad","M9",15.,2752*2064],["unknown","",5.6,2556*1179]]:
		var p=con.device_profile("Apple %s GPU"%d[1] if d[1] else "",d[2],d[3])
		print("%-20s %-8s %s  %d%%  %d FPS  %s"%[d[0],d[1],"Medium" if p.Preset==1 else "Mobile",[45,55,62,75,86,100][p.Resolution],[0,30,60][p["FPS limit"]],"reflections" if p.get("SSR") else "road detail" if p.get("Detail") else ""])
		for k in p: same(k in con.TUNED+["FPS limit"],true,"%s sets %s"%[d[0],k])
	for screen in [2556*1179,2752*2064]:
		for family in [["A12","A13","A14","A15","A16","A17 Pro","A18","A19","A20","A25"],["M1","M2","M3","M4","M5","M8"]]:
			var last=-1
			for chip in family:
				var p=con.device_profile("Apple %s GPU"%chip,8,screen)
				var rank=p["FPS limit"]*100+(30 if p.Preset==1 else p.get("SSR",0)*20+p.get("Detail",0)*10)+p.Resolution
				same(rank>=last,true,"%s starts below an older chip"%chip)
				last=rank
	# An update retunes untouched graphics and leaves a player's own choices alone.
	var old={"FPS limit":2}
	for a in con.TUNED: old[a]=1
	same(con.retuned(old,old).size(),con.TUNED.size()+1,"untouched")
	var mine=old.duplicate(); mine.Bloom=0
	same(con.retuned(mine,old),["FPS limit"],"changed bloom")
	mine=old.duplicate(); mine["FPS limit"]=4
	same(con.retuned(mine,old).size(),con.TUNED.size(),"changed frame rate only")
	same(con.retuned(old,{}),[],"no record")
	print("probe ok" if not bad else "probe FAILED")
	quit(int(bad>0))
