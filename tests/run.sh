#!/usr/bin/env bash
# Lance toutes les suites en parallèle (Linux, CI). Code de sortie 1 en cas d'échec.
#   tests/run.sh chemin/vers/godot
#   RELAY=ws://127.0.0.1:8787  utilise un relais déjà lancé (relay/worker.js dans la CI)
godot="${1:-godot}"
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$(mktemp -d)"
suites=(maze puzzles story chalet descent prison cell glide swaps sleds touch pads escape crash aim catch screen controls doors view hotbar bags music steady loot fight life chat voice details menus look creative portals vehicles walls passers clouds hours lift map route strides seats halves volumes skis zoom gates slide shake vanish gravity survival sniper nature jar matter petals punch letters falls blood ranks hero planet screamer crowd hops peek back locker dark ball noel cars moves pod beams folk atelier wing villa den tour)
nets=(accounts host join online_host online_join wifi_1 wifi_2 wifi_3 relais_1 relais_2 relais_3 far_1 far_2)
declare -A pids

if [ -z "$RELAY" ]; then
	RELAY=ws://127.0.0.1:8788
	"$godot" --headless --path "$root" --script res://tests/relay.gd -- --port=8788 >"$out/relay.log" 2>&1 &
	trap "kill $! 2>/dev/null" EXIT
fi

# Pas trop à la fois : certaines vérifications comptent en vraies millisecondes.
most=$(($(nproc) * 5))
for name in "${suites[@]}"; do
	while [ "$(jobs -rp | wc -l)" -ge "$most" ]; do sleep 0.2; done
	timeout 240 "$godot" --headless --fixed-fps 60 --path "$root" res://tests/tests.tscn -- "--suite=$name" >"$out/$name.log" 2>&1 &
	pids[$name]=$!
done
# Les parties en réseau se jouent en temps réel : elles attendent que les autres
# suites aient libéré le processeur.
wait "${pids[@]}"
# Plusieurs processus reliés par le réseau local ou le relais.
for name in "${nets[@]}"; do
	timeout 240 "$godot" --headless --path "$root" res://tests/tests.tscn -- "--net=$name" "--relay=$RELAY" >"$out/$name.log" 2>&1 &
	pids[$name]=$!
done

failed=0
for name in "${suites[@]}" "${nets[@]}"; do
	wait "${pids[$name]}"
	code=$?
	count=$(grep -c '^  ok' "$out/$name.log")
	# Aucune vérification exécutée compte aussi comme un échec.
	if [ "$code" -ne 0 ] || [ "$count" -eq 0 ] || grep -q 'ERROR' "$out/$name.log"; then
		failed=1
		echo "ECHEC  $name (code $code, $count ok)"
		cat "$out/$name.log"
	else
		echo "OK     $name ($count ok)"
	fi
done
exit $failed
