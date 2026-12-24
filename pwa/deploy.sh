#!/bin/sh
set -eu
# Ejecutar desde pwa con una conexión SSH autorizada. No modifica las API.
: "${CHEF_HOST:?Falta el destino SSH}"
: "${CHEF_WEBROOT:?Falta la carpeta relativa del sitio}"
case "$CHEF_WEBROOT" in *[!a-zA-Z0-9_/-]*|/*) exit 2;; esac
npm run build
npm test
COPYFILE_DISABLE=1 tar -C dist -cf - assets ocr icon.png chef-192.png chef-512.png manifest.webmanifest version.json index.html sw.js -C "$PWD/../hosting/public" index.php |
ssh -o BatchMode=yes ${CHEF_SOCKET:+-S "$CHEF_SOCKET"} "$CHEF_HOST" "set -e; cd '$CHEF_WEBROOT'; test -f family.php; test -f prices.php; stage=release-\$\$; mkdir \$stage; tar -C \$stage -xf -; mkdir -p assets ocr; cp \$stage/assets/* assets/; cp \$stage/ocr/* ocr/; cp \$stage/*.png \$stage/manifest.webmanifest .; mv \$stage/version.json .; mv \$stage/index.html .; mv \$stage/index.php .; mv \$stage/sw.js .; mv \$stage ~/chef/\$stage"
