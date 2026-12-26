class_name Parcels
extends Node
## Gros envoi d'un joueur à un autre, comme le fichier d'un /screamer. Le relais
## renvoie un joueur dont un message dépasse 32 Ko : l'envoi part donc en morceaux,
## et chacun n'est suivi d'un autre que si les précédents sont bien arrivés.
##
## Le destinataire ne prend rien qu'il n'attende : l'hôte, qui a vérifié que
## l'expéditeur est admin, doit d'abord l'annoncer (voir expect).

signal arrived(sender: int, bytes: PackedByteArray)

const PIECE := 16000
const AHEAD := 5 ## Morceaux en route en même temps.
const MOST := 4_000_000 ## Octets d'un envoi.
const PATIENCE := 20000 ## Millisecondes sans réponse avant d'abandonner.
const CHOICE := 600_000 ## Temps laissé à l'expéditeur pour choisir son fichier.

var _expected: Dictionary[int, int] = {} ## Expéditeur -> jusqu'à quand on l'écoute.
var _coming: Dictionary[int, Dictionary] = {} ## Expéditeur -> {id, total, pieces}
var _number := 0 ## Envoi en cours.
var _to := 0
var _landed := 0 ## Morceaux dont le destinataire a accusé réception.


## L'hôte vient d'autoriser ce joueur à m'envoyer un fichier.
func expect(sender: int) -> void:
	_expected[sender] = Time.get_ticks_msec() + CHOICE


func forget() -> void:
	_expected.clear()
	_coming.clear()
	_number += 1


## Vrai quand tout est arrivé. progress.call(part) suit l'envoi, de 0 à 1.
func send(peer: int, bytes: PackedByteArray, progress := Callable()) -> bool:
	if bytes.is_empty() or bytes.size() > MOST:
		return false
	if peer == Net.me():
		arrived.emit(peer, bytes)
		return true
	_number += 1
	_to = peer
	_landed = 0
	var id := _number
	var count := ceili(bytes.size() / float(PIECE))
	var sent := 0
	var seen := 0
	var heard := Time.get_ticks_msec()
	while _landed < count:
		var wire := Net._wire_of(peer)
		if id != _number or not Net.online or wire not in multiplayer.get_peers() or Time.get_ticks_msec() - heard > PATIENCE:
			return false
		if _landed > seen:
			seen = _landed
			heard = Time.get_ticks_msec()
			if progress.is_valid():
				progress.call(float(seen) / count)
		while sent < count and sent < _landed + AHEAD and not Net.crowded():
			_piece.rpc_id(wire, id, bytes.size(), sent, bytes.slice(sent * PIECE, (sent + 1) * PIECE))
			sent += 1
		await get_tree().process_frame
	return true


## Sur un canal à part : les messages du jeu n'attendent pas derrière un fichier.
@rpc("any_peer", "call_remote", "reliable", 2)
func _piece(id: int, total: int, index: int, bytes: PackedByteArray) -> void:
	var sender := Net._sender()
	if Time.get_ticks_msec() > _expected.get(sender, 0) or total < 1 or total > MOST:
		return
	if index == 0:
		_coming[sender] = {"id": id, "total": total, "pieces": []}
	var parcel: Dictionary = _coming.get(sender, {})
	if parcel.is_empty() or parcel.id != id or parcel.pieces.size() != index or bytes.size() != mini(PIECE, parcel.total - index * PIECE):
		return
	parcel.pieces.append(bytes)
	_got.rpc_id(multiplayer.get_remote_sender_id(), id, index + 1)
	if (index + 1) * PIECE < parcel.total:
		return
	_coming.erase(sender)
	_expected.erase(sender)
	var whole := PackedByteArray()
	for piece: PackedByteArray in parcel.pieces:
		whole.append_array(piece)
	arrived.emit(sender, whole)


@rpc("any_peer", "call_remote", "reliable", 2)
func _got(id: int, count: int) -> void:
	if id == _number and Net._sender() == _to:
		_landed = maxi(_landed, count)
