#!/usr/bin/env bash
# Pull the app's and the widget's event logs off the phone and print them merged, in time order.
set -uo pipefail
OUT="$(mktemp -d)"
for id in com.skylerschoos.stasis.launcherspike com.skylerschoos.stasis.launcherspike.widget; do
  xcrun devicectl device copy from --device "${UDID:-00008140-00011CEC0CD1801C}" \
    --domain-type appDataContainer --domain-identifier "$id" \
    --source Documents/spike-log.jsonl --destination "$OUT/$id.jsonl" >/dev/null 2>&1 \
    || echo "(no log from $id)"
done
/usr/bin/python3 - "$OUT" <<'PY'
import json, sys, glob, datetime
rows = [json.loads(l) for f in glob.glob(sys.argv[1] + "/*.jsonl") for l in open(f) if l.strip()]
for r in sorted(rows, key=lambda r: r["t"]):
    t = datetime.datetime.fromtimestamp(r["t"]).strftime("%H:%M:%S.%f")[:-3]
    print(f'{t}  {r["process"]:<14} {r["event"]:<16} {r["detail"]}')
PY
