extends SceneTree
func _init():
	var c=preload("res://combat.gd").new()
	var repo=preload("res://repository.gd").new()
	repo.root="user://checks-"+str(OS.get_process_id())+"/"
	c.create(0,4211)
	c.run(33)
	for i in 5: assert(repo.write(0,c.s,1000))
	assert(repo.generations(0).size()==4)
	var f=FileAccess.open(repo.root+repo.generations(0)[0],FileAccess.WRITE)
	f.store_string("incomplete")
	f.close()
	var prev=repo.read_slot(0)
	assert(prev.tick==33 and repo.warning!="")
	print(repo.warning)
	for seconds in [-30,60,3600,28800,86400,172800]:
		var t=Time.get_ticks_msec()
		var task=preload("res://offline.gd").new()
		task.begin(prev,1000+seconds)
		while not task.batch(10000): pass
		var r=task.model.s
		assert(r.tick==33+10*clampi(seconds,0,86400))
		if seconds<=3600:
			c.s=prev.duplicate(true)
			c.run(10*max(0,seconds))
			assert(c.s.heroes==r.heroes and c.s.items==r.items and c.s.combat==r.combat)
		print("absent ",seconds," ms ",Time.get_ticks_msec()-t," xp ",r.heroes[0].earned," items ",r.items.size())
		assert(repo.write(1,r,1000+seconds))
		task.begin(repo.read_slot(1),1000+seconds)
		assert(task.total==0)
	prev.paused=true
	var task=preload("res://offline.gd").new()
	task.begin(prev,10000)
	assert(task.total==0)
	print("PASS")
	quit()
