#!/bin/sh
# Builds the browser demo into build/web. The result can be hosted in any
# folder, and loads nothing from other sites.
set -e
cd "$(dirname "$0")/.."
flutter build web -t lib/main_demo.dart --no-web-resources-cdn --no-wasm-dry-run
cd build/web
# Without a base address, files load from wherever index.html is.
sed -i.bak '/<base href=/d' index.html
rm -rf index.html.bak canvaskit/webparagraph canvaskit/skwasm* canvaskit/wimp*
find . -name '*.symbols' -delete
