extends RefCounted

enum Phase { NONE, ACTOR, DESTINATION, RESELECT, MENU, TARGET, CONFIRM, END_TURN }


static func phase(step: Dictionary, selected: String, action: String, target: String, menu_open: bool) -> Phase:
	if step.is_empty():
		return Phase.NONE
	if not action.is_empty() and (selected != step.actor or action != step.action):
		return Phase.NONE
	if step.action == "endturn":
		return Phase.END_TURN
	if selected != step.actor:
		return Phase.ACTOR
	if step.action == "move":
		return Phase.NONE if menu_open else Phase.DESTINATION
	if action.is_empty():
		return Phase.MENU if menu_open else Phase.RESELECT
	if target.is_empty():
		return Phase.TARGET
	return Phase.CONFIRM if target == step.target else Phase.NONE
