#!/usr/bin/env bash
# Prépare le site après l'export web : tools/site.sh build/web
# Chaque gros fichier reçoit une copie nommée d'après son contenu, que la page demande.
# Le nom d'origine reste, pour qui aurait encore la page de la version d'avant.
set -e
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$1"
rm -f index.????????????.js index.????????????.pck index.????????????.wasm
names=""
for kind in js pck wasm; do
	name="index.$(sha256sum "index.$kind" | cut -c1-12).$kind"
	cp "index.$kind" "$name"
	names="$names\"index.$kind\":\"$name\","
	[ "$kind" = js ] && sed -i "s|src=\"index.js\"|src=\"$name\"|" index.html
done
sed -i "s|const FILES = {};|const FILES = {${names%,}};|" index.html
grep -q 'const FILES = {"index.js"' index.html
grep -q 'src="index\.[0-9a-f]\{12\}\.js"' index.html
cp "$root/web/service.js" index.service.worker.js
