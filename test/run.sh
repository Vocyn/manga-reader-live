#!/bin/bash
# Tries the app in the iPhone simulator, only with pages drawn for the test. No real site is opened here.
set -uo pipefail
APP="$1"; OUT="$2"; PART="${3:-pages ui a b hands}";                 # parts can run at the same time on different Macs
 ID=com.vocyn.mangalive; mkdir -p "$OUT"; FAIL=0; T="$(cd "$(dirname "$0")" && pwd)"
DEV=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[x['udid'] for r in sorted(d) if 'iOS' in r for x in d[r] if x['name'].startswith('iPhone') and 'Pro' in x['name'] and 'Max' not in x['name']]
print(c[-1])")
SEED='{"sites":[{"id":"a","name":"Moonlit Ramen","url":"http://127.0.0.1:8000/site/a.html"},{"id":"b","name":"Paper Dragons","url":"http://localhost:8000/site/b.html"}]}'
xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV" -b >/dev/null; xcrun simctl install "$DEV" "$APP" || exit 1
DATA=$(xcrun simctl get_app_container "$DEV" $ID data); D="$DATA/Documents"; mkdir -p "$D"; cp -R "$T/pages" "$D/pages"
until_() { local n=0; while ! eval "$1" && [ $n -lt "$2" ]; do sleep 1; n=$((n+1)); done; echo "waited $n s"; }
for P in 8000 8001 8002; do (cd "$T" && python3 -m http.server $P --bind 127.0.0.1 >/dev/null 2>&1 &); done
for P in 8000 8001 8002; do until_ "curl -sf -m 2 -o /dev/null http://127.0.0.1:$P/site/a.html" 40; done
# a picture as soon as the screen is no longer black: a simulator that has just started needs its time for the first web view
there() { local n=0; while :; do sleep 2; n=$((n+2)); xcrun simctl io "$DEV" screenshot "$1" 2>/dev/null; [ "$(stat -f %z "$1")" -gt 90000 ] || [ $n -ge 90 ] && break; done; sleep 1; xcrun simctl io "$DEV" screenshot "$1" 2>/dev/null; echo "$(basename "$1") after $n s, $(stat -f %z "$1") bytes"; }
xcrun simctl launch "$DEV" $ID -seed "$SEED"; there "$OUT/start.png"; xcrun simctl terminate "$DEV" $ID
if [[ " $PART " == *" pages "* ]]; then
echo "== the same as on the PC?"
xcrun simctl launch "$DEV" $ID -check; until_ 'test -s "$D/got.json"' 60; sleep 1; cp "$D/got.json" "$OUT/" && python3 "$T/compare.py" pages "$OUT/got.json" || FAIL=1
xcrun simctl launch "$DEV" $ID -settings; there "$OUT/settings.png"; xcrun simctl terminate "$DEV" $ID
fi
if [[ " $PART " == *" ui "* ]]; then
  echo "== the app's own screens"; rm -f "$D/log.txt"
  xcrun simctl launch "$DEV" $ID -ui "http://127.0.0.1:8000/site/a.html" -speed 0.5
  N=0; for L in "empty shelf" "site kept" "website in the hole" "say 1" "settings know" "it knows"; do N=$((N+1)); until_ 'grep -qE "$L| error|^ *[0-9.]+ end" "$D/log.txt"' 40; xcrun simctl io "$DEV" screenshot "$OUT/ui-$N.png" 2>/dev/null; done
  until_ 'grep -qE "^ *[0-9.]+ (end|error)" "$D/log.txt"' 40; cp "$D/log.txt" "$OUT/log-ui.txt"; grep -E " (ui|error|end)" "$OUT/log-ui.txt"
  [ "$(grep -c ' ui ok ' "$OUT/log-ui.txt")" -ge 13 ] && ! grep -qE " ui BAD|error" "$OUT/log-ui.txt" || FAIL=1
  xcrun simctl terminate "$DEV" $ID
fi
for S in a b hands; do [[ " $PART " == *" $S "* ]] || continue
  echo "== test site $S"; rm -f "$D/log.txt"
  xcrun simctl launch "$DEV" $ID -site "http://127.0.0.1:8000/site/${S/hands/a}.html" -speed 0.62 $([ $S = b ] && echo -boxes) $([ $S = hands ] && echo -hands)
  for N in 1 2 3 4 5; do sleep 5; xcrun simctl io "$DEV" screenshot "$OUT/site-$S-$N.png" 2>/dev/null; done
  until_ 'grep -qE "^ *[0-9.]+ (end|error)" "$D/log.txt"' 170; xcrun simctl io "$DEV" screenshot "$OUT/site-$S-end.png" 2>/dev/null
  mkdir -p "$OUT/seen-$S"; cp "$D"/shot-*.png "$OUT/seen-$S/"; cp "$D/log.txt" "$OUT/log-$S.txt"; grep -vE " (say|word) " "$OUT/log-$S.txt"; python3 "$T/compare.py" site "$OUT/log-$S.txt" $S || FAIL=1
  xcrun simctl terminate "$DEV" $ID
done
exit $FAIL
