#!/usr/bin/env bash
# Lance toutes les suites en parallèle (Linux, CI). Code de sortie 1 en cas d'échec.
#   tests/run.sh chemin/vers/godot
godot="${1:-godot}"
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$(mktemp -d)"
suites=(maze story chalet descent touch crash aim catch screen)
nets=(host join)
declare -A pids

for name in "${suites[@]}"; do
	timeout 240 "$godot" --headless --fixed-fps 60 --path "$root" res://tests/tests.tscn -- "--suite=$name" >"$out/$name.log" 2>&1 &
	pids[$name]=$!
done
# Une vraie partie à deux : deux processus reliés par le réseau local.
for name in "${nets[@]}"; do
	timeout 240 "$godot" --headless --path "$root" res://tests/tests.tscn -- "--net=$name" >"$out/$name.log" 2>&1 &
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
