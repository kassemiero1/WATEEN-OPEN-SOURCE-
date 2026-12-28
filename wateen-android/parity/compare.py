"""Compares swift.json and kotlin.json. Whole-number results must be equal; the rest within 0.000001."""
import json, re, sys

swift, kotlin = (json.load(open(f"{sys.argv[1]}/{n}.json")) for n in ("swift", "kotlin"))
# Shown scores, stages, times and counts: no difference at all.
EXACT = re.compile(r"\.(stage|minutes|stress|moving|start|end|inBed|outOfBed|asleep|latency|wakeups|sleep|recovery|steps|motion|strain(Of)?|kcal|label|day|phase|next)(\.|$)|^(history|band|offload|send|alarm|alert|file|food|search|hijri|fast|energy|water)")
bad = []
for k in sorted(set(swift) | set(kotlin)):
    if (k in swift) != (k in kotlin):
        bad.append(f"{k}: only in {'Swift' if k in swift else 'Kotlin'}"); continue
    a, b = swift[k], kotlin[k]
    if a is None or b is None:
        if a is not b: bad.append(f"{k}: Swift {a}, Kotlin {b}")
    elif abs(a - b) > (1e-9 if EXACT.search(k) and "average" not in k and "progress" not in k else 1e-6):
        bad.append(f"{k}: Swift {a}, Kotlin {b}")
print(f"{len(swift)} Swift and {len(kotlin)} Kotlin results compared, {len(bad)} different")
for b in bad[:40]: print("  " + b)
if len(swift) < 5000: bad.append("too few results")
if bad: print("::error title=Swift and Kotlin differ::" + "%0A".join(bad[:25]))
else: print(f"::notice title=Swift and Kotlin match::{len(swift)} results in {sys.argv[2]}")
sys.exit(bool(bad))
