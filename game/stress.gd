extends SceneTree
func _init():
	var c=preload("res://combat.gd").new()
	c.create(0)
	var repo=preload("res://repository.gd").new()
	repo.root="user://loadtest-"+str(OS.get_process_id())+"/"
	var start=Time.get_ticks_msec()
	for j in 100000: c.item(0,j%7,1,j%4)
	c.s.ore[0]=1000000
	var generated=Time.get_ticks_msec()
	assert(repo.write(0,c.s,121))
	var saved=Time.get_ticks_msec()
	c.s.gold+=20
	assert(repo.write(0,c.s,131))
	print('second save ms ',Time.get_ticks_msec()-saved)
	c.s={}
	var r=repo.read_slot(0)
	assert(r.items.size()==100003 and r.ore[0]==1000000)
	print("100k generation ms ",generated-start," verify+save ",saved-generated," load ",Time.get_ticks_msec()-saved," peak MiB ",OS.get_static_memory_peak_usage()/1048576.)
	quit()
