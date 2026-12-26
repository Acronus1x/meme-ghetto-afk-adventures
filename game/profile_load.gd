extends RefCounted

# Only the worker touches the detached repository and combat state until join().
var worker=Thread.new()
var guard=Mutex.new()
var progress=0.
var message="Читаем профиль и склад…"
var result

func start(root,slot):
	var action=prepare.bind(root,slot)
	if worker.start(action)!=OK: result=action.call()

func update(text,fraction):
	guard.lock()
	message=text
	progress=fraction
	guard.unlock()

func status():
	guard.lock()
	var value=[message,progress]
	guard.unlock()
	return value

func join():
	if worker.is_started(): result=worker.wait_to_finish()
	return result

func prepare(root,slot):
	var repo=preload("res://repository.gd").new()
	repo.root=root
	var state=repo.read_slot(slot)
	if not state: return {"error":repo.warning}
	var offline=preload("res://offline.gd").new()
	offline.begin(state,int(Time.get_unix_time_from_system()),true)
	while not offline.batch():
		update("Рассчитываем бои и добычу…",float(offline.done)/offline.total)
	update("Сохраняем отряд…",1.)
	var model=offline.model
	for hero in model.s.heroes.values(): model.refresh(hero)
	model.s.filter=0
	var saved=repo.write(slot,model.s,int(Time.get_unix_time_from_system()))
	return {"model":model,"saved":saved,"notice":repo.warning}
