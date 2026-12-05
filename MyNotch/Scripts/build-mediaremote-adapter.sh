#!/bin/zsh
# Compile MediaRemoteAdapter.framework (ungive/mediaremote-adapter, BSD-3-Clause)
# sans CMake, et le copie avec le script Perl dans les ressources de l'app.
#
# Le binaire est livré compressé (DEFLATE brut) : Xcode lie automatiquement à l'app tout
# fichier Mach-O présent dans le dossier synchronisé MyApp/ (sans l'embarquer → plantage).
# Au lancement, MediaRemoteAdapterSource le décompresse et reconstruit le .framework
# dans ~/Library/Application Support/MyNotch.
set -euo pipefail
ROOT="${0:A:h:h}"
SRC="$ROOT/Vendor/mediaremote-adapter"
OUT="$ROOT/MyApp/Resources/MediaRemoteAdapter"
BIN="$(mktemp -d)/MediaRemoteAdapter"

rm -rf "$OUT"
mkdir -p "$OUT"

clang -dynamiclib -fobjc-arc -fvisibility=default \
  -arch arm64 -arch x86_64 -mmacosx-version-min=13.0 \
  -I "$SRC/include" -I "$SRC/src" \
  -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
  -install_name @rpath/MediaRemoteAdapter.framework/MediaRemoteAdapter \
  "$SRC"/src/adapter/{env,get,globals,keys,now_playing,repeat,seek,send,shuffle,speed,stream,commands,test}.m \
  "$SRC"/src/private/MediaRemote.m \
  "$SRC"/src/utility/{Debounce,helpers}.m \
  -o "$BIN"

cp "$SRC/bin/mediaremote-adapter.pl" "$OUT/mediaremote-adapter.pl"
cp "$SRC/LICENSE" "$OUT/LICENSE-mediaremote-adapter.txt"
codesign --force --sign - "$BIN"
/usr/bin/python3 -c 'import sys,zlib; c=zlib.compressobj(9, zlib.DEFLATED, -15); d=open(sys.argv[1],"rb").read(); open(sys.argv[2],"wb").write(c.compress(d)+c.flush())' \
  "$BIN" "$OUT/MediaRemoteAdapter.deflate"
rm -rf "${BIN:h}"
echo "OK -> $OUT"
