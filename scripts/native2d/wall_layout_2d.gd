extends RefCounted
## Pure visual topology; never modifies navigation or collision.
const WEST := 1
const EAST := 2
const NORTH := 4
const SOUTH := 8
const CONTACT_EPS := 0.15


static func connection_mask(horizontal: Rect2, vertical: Rect2) -> int:
	# Adjacent footprints must touch along an edge, not merely a corner
	# or lie somewhere nearby. The long axes remain in world coordinates.
	var overlap_x: float = minf(horizontal.end.x, vertical.end.x) - maxf(horizontal.position.x, vertical.position.x)
	var overlap_y: float = minf(horizontal.end.y, vertical.end.y) - maxf(horizontal.position.y, vertical.position.y)
	var touches_x: bool = overlap_y > CONTACT_EPS and (absf(horizontal.end.x - vertical.position.x) <= CONTACT_EPS or absf(vertical.end.x - horizontal.position.x) <= CONTACT_EPS)
	var touches_y: bool = overlap_x > CONTACT_EPS and (absf(horizontal.end.y - vertical.position.y) <= CONTACT_EPS or absf(vertical.end.y - horizontal.position.y) <= CONTACT_EPS)
	if not touches_x and not touches_y:
		return 0
	var at := Vector2(vertical.get_center().x, horizontal.get_center().y)
	var mask: int = 0
	if horizontal.position.x < at.x - 0.55:
		mask |= WEST
	if horizontal.end.x > at.x + 0.55:
		mask |= EAST
	if vertical.position.y < at.y - 0.55:
		mask |= NORTH
	if vertical.end.y > at.y + 0.55:
		mask |= SOUTH
	return mask if (mask & (WEST | EAST)) != 0 and (mask & (NORTH | SOUTH)) != 0 else 0


static func junction_piece(mask: int) -> Dictionary:
	var arms: int = 0
	for bit in [WEST, EAST, NORTH, SOUTH]:
		if (mask & int(bit)) != 0:
			arms += 1
	if arms == 4:
		return {"piece": "cruzamento", "flip": false}
	if arms == 3:
		return {"piece": "conexao_t_01" if (mask & SOUTH) != 0 else "conexao_t_02", "flip": (mask & WEST) == 0}
	if arms == 2 and (mask & (WEST | EAST)) != 0 and (mask & (NORTH | SOUTH)) != 0:
		return {"piece": "canto_01" if (mask & NORTH) != 0 else "canto_02", "flip": (mask & EAST) != 0}
	return {}


static func damage_stage(hp: int, max_hp: int, constructing: bool = false) -> int:
	if constructing:
		return 0
	if hp <= 0:
		return 3
	var ratio: float = float(hp) / float(maxi(1, max_hp))
	if ratio <= 1.0 / 3.0:
		return 2
	if ratio <= 2.0 / 3.0:
		return 1
	return 0
