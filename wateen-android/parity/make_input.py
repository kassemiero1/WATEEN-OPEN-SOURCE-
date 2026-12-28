"""Made-up band data for the Swift/Kotlin comparison. Nobody's real readings.

10 days covering: usual nights, a short one, one with the band off, one from
live heart rate only, one without beats, one with an hour of the band's "up"
flag, lying awake in the morning, naps, workouts, and New York's clock change.
"""
import json, math, random, struct, sys, zlib

R = random.Random(20261222)
DAYS = 10
T0 = 1792886400            # 25 Oct 2026 00:00 UTC
WAKE, STILL, SLEEP, UP = 0, 1, 2, 3


def beats(bpm, seconds, t, hrv, breath):
    """R-R intervals with breathing's rhythm in them."""
    out, s = [], 0.0
    while s < seconds:
        rr = 60000 / bpm + hrv * math.sin(2 * math.pi * breath * (t + s) / 60) + R.gauss(0, hrv * 0.5)
        if R.random() < 0.004: rr *= R.choice([0.6, 1.5])      # missed and extra beats
        out.append(round(rr, 1)); s += rr / 1000
    return out


epochs = []
for d in range(DAYS):
    onset = 22.3 + R.uniform(-1, 1.6)
    hours = {2: 4.2, 7: 5.6}.get(d, R.uniform(6.4, 8.6))
    wake = onset + hours
    base, hrv, breath = 52 + R.uniform(-3, 4), R.uniform(28, 55), R.uniform(13.5, 16.5)
    nap = {1: (15.0, 1.4), 4: (16.2, 0.9), 8: (14.5, 2.2)}.get(d)
    gym = {0: (18.0, 0.8, 145), 3: (17.5, 1.1, 128), 5: (19.0, 0.4, 160), 6: (20.5, 0.6, 118), 9: (17.0, 0.7, 150)}.get(d)
    for k in range(2880):                                  # noon to noon
        h = 12 + k / 120
        t = T0 + d * 86400 + int(h * 3600)
        if d == 3 and 26.0 < h < 27.2: continue            # band off in the night
        if d == 6 and 15 < h < 17: continue
        e = {"t": t, "bpm": 72 + 9 * math.sin(h) + R.gauss(0, 5), "rr": [], "movement": abs(R.gauss(0.09, 0.05)),
             "steps": max(0, int(R.gauss(4, 12))), "temp": 32.5 + R.gauss(0, 0.3), "motion": R.choice([WAKE, WAKE, UP, STILL])}
        asleep = onset <= h < wake or (nap and nap[0] <= h < sum(nap))
        if asleep:
            cycle = math.sin(2 * math.pi * (h - onset) / 1.55)
            rem = cycle > 0.55 and h - onset > 1.2
            awake = R.random() < 0.012
            e["bpm"] = base + 3 * cycle + (R.gauss(4, 3.2) if rem else R.gauss(0, 0.8)) + (16 if awake else 0)
            e["movement"] = 0.12 if awake else abs(R.gauss(0.006, 0.003))
            e["motion"] = UP if awake else R.choice([SLEEP, SLEEP, STILL])
            e["steps"] = 0
            e["temp"] = 34.4 + 0.05 * d + R.gauss(0, 0.1)
            e["rr"] = beats(e["bpm"], 30, t, hrv * (0.7 if rem else 1.1 - 0.3 * cycle), breath)
            if d == 8 and 25 < h < 26: e["motion"] = UP    # the band's "up" flag in real sleep
        elif wake <= h < wake + 0.9 and d in (1, 7):       # lying awake, then a few still minutes
            late = h > wake + 0.75
            e.update(bpm=base + (1 if late else 15) + R.gauss(0, 1), movement=0.01, steps=0, motion=STILL if late else WAKE)
        elif gym and gym[0] <= h < gym[0] + gym[1]:
            e.update(bpm=gym[2] + 14 * math.sin(h * 40) + R.gauss(0, 4), steps=int(R.gauss(60, 20)), movement=0.6)
        elif 12 < h < 21 and k % 6 < 4:
            e["rr"] = beats(e["bpm"], 30, t, hrv * 0.5, breath)
        if d == 4: e["motion"] = e["movement"] = None; e["temp"] = None; e["steps"] = 0   # live heart rate only
        if d == 7: e["rr"] = []
        if R.random() < 0.01: e["bpm"] = None
        e["peak"] = None if e["bpm"] is None or d == 9 else e["bpm"] + R.uniform(0, 6)
        epochs.append(e)

# One second at a time: a counter that wraps, a band restart, and a gap.
records, steps, t = [], 65300, T0
for s in range(5400):
    if 2000 < s < 2600: continue
    if s == 4000: steps = 12
    if s % 7 == 0: steps = (steps + R.randint(0, 22)) % 65536
    records.append({"t": t + s + R.choice([0, 0.25]), "bpm": None if s % 97 == 0 else 80 + R.randint(-9, 30),
                    "rr": [R.randint(500, 900) for _ in range(R.randint(0, 2))], "steps": None if s % 11 == 3 else steps,
                    "temp": 31 + R.random() if s % 5 == 0 else None, "motion": R.choices([0, 1, 2, 3], [9, 3, 1, 1])[0] if s % 3 else None,
                    "accel": R.random() / 5})

# Swift picks at random when two flags tie in a block (docs/android/PLAN.md), so there are no ties here.
for b in range(T0 // 30, T0 // 30 + 181):
    block = [r for r in records if r["t"] // 30 == b and r["motion"] is not None]
    top = sorted((sum(r["motion"] == m for r in block) for m in range(4)), reverse=True)
    if top[0] and top[0] == top[1]: block[0]["motion"] = None
    top = sorted((sum(r["motion"] == m for r in block) for m in range(4)), reverse=True)
    assert not top[0] or top[0] > top[1]

# 200 days for Wateen Age, with gaps; two hours of rest around a coffee; journal answers.
life = []
for d in range(200):
    bed = T0 - (200 - d) * 86400 + 20 * 3600 + R.randint(-4000, 4000)
    maybe = lambda v: None if R.random() < 0.12 else v
    life.append({"day": T0 - (199 - d) * 86400, "sleepHours": maybe(R.uniform(5, 9)), "sleepOnset": bed, "wake": maybe(bed + R.randint(20000, 31000)),
                 "restingHR": maybe(R.uniform(50, 62)), "steps": maybe(R.uniform(2500, 13000)), "zoneLowMin": maybe(R.choice([0, 0, 25, 50])),
                 "zoneHighMin": maybe(R.choice([0, 0, 0, 12])), "strengthMin": maybe(R.choice([0, 0, 45])), "maxHR": maybe(R.uniform(120, 184))})
rest = [{"t": T0 + s, "bpm": 62 + (6 if 5400 < s < 7000 else 0) + R.randint(-2, 2), "rr": [R.randint(900, 1000)], "steps": None, "temp": None,
         "motion": 1 if s % 50 else 0, "accel": None} for s in range(9600)]

CSV = {
    "x/physiological_cycles.csv": """\ufeffCycle start time,Cycle end time,Recovery score %,Resting heart rate (bpm),Heart rate variability (ms),Skin temp (celsius),Blood oxygen %,Day Strain,Energy burned (cal),Max HR (bpm),Average HR (bpm),Sleep onset,Wake onset,Sleep performance %,Respiratory rate (rpm),Asleep duration (min),In bed duration (min),Light sleep duration (min),Deep (SWS) duration (min),REM duration (min),Awake duration (min),Sleep need (min),Sleep debt (min),Sleep efficiency %,Sleep consistency %
2026-10-24 23:10:05,2026-10-25 23:40:00,61,54,48,33.4,96.2,11.3,2310,161,71,2026-10-24 23:10:05,2026-10-25 07:02:00,81,14.8,421,472,210,90,121,51,488,30,89,74
2026-10-25 23:40:00,,,,,,,8.1,,,,,,,,,,,,,,,,,
""",
    "x/sleeps.csv": """Cycle start time,Cycle end time,Sleep onset,Wake onset,Sleep performance %,Respiratory rate (rpm),Asleep duration (min),In bed duration (min),Light sleep duration (min),Deep (SWS) duration (min),REM duration (min),Awake duration (min),Sleep need (min),Sleep debt (min),Sleep efficiency %,Sleep consistency %,Nap\r
2026-10-25 23:40:00,,2026-10-25 23:40:00,2026-10-26 06:30,70,15.1,360,410,190,70,100,50,480,41,88,70,false\r
2026-10-25 23:40:00,,2026-10-26T14:00:00,2026-10-26 14:50:00,,,41,50,30,0,11,9,,,,,true\r
""",
    "x/workouts.csv": """Workout start time,Workout end time,Duration (min),Activity name,Activity Strain,Energy burned (cal),Max HR (bpm),Average HR (bpm),HR Zone 1 %,HR Zone 2 %,HR Zone 3 %,HR Zone 4 %,HR Zone 5 %
2026-10-25 17:00:00,2026-10-25 18:05:00,65,"Lifting, ""heavy""\nlegs",9.8,420,160,118,20,30,25,,5
2026-10-26T17:00:00+0300,2026-10-26 23:30:00,,,4,,,,,,,,
""",
    "x/journal_entries.csv": "Cycle start time,Question text,Answered yes\n2026-10-25 23:40:00,Late meal,true\n",
}

whoop = []
for d in range(24):
    asleep, need = R.uniform(280, 520), R.uniform(460, 560)
    whoop.append({"cycleStart": T0 + d * 86400 + 80000, "recovery": R.uniform(20, 95), "restingHR": R.uniform(50, 60), "hrv": R.uniform(35, 80),
                  "strain": R.uniform(5, 17), "sleepOnset": T0 + d * 86400 + 80600, "wakeOnset": T0 + d * 86400 + 80600 + asleep * 63,
                  "asleepMin": asleep, "sleepNeedMin": need, "sleepDebtMin": R.uniform(0, 90), "efficiency": R.uniform(80, 97),
                  "respiratoryRate": None if d == 9 else R.uniform(13, 17), "sleepPerformance": min(100, asleep / need * 95), "sleepConsistency": R.uniform(40, 90)})
strain = [{"load": x, "whoop": 2.6 + 6.0 * math.log(1 + 0.027 * x) + R.gauss(0, 0.3)} for x in [3, 8, 14, 22, 40, 75, 120, 180, 240, 330]]


def crc16(b):
    c = 0xFFFF
    for x in b:
        c ^= x
        for _ in range(8): c = (c >> 1) ^ 0xA001 if c & 1 else c >> 1
    return c


def frame(kind, seq, body):
    """A band message with valid checksums; the content is random."""
    inner = bytes([kind, seq]) + body
    inner += bytes(-len(inner) % 4)
    head = b"\xaa\x01" + (len(inner) + 4).to_bytes(2, "little") + b"\x00\x01"
    return head + crc16(head).to_bytes(2, "little") + inner + zlib.crc32(inner).to_bytes(4, "little")


def second(t):
    b = bytearray(R.randbytes(120))                        # b[0] is byte 10 of the message
    b[5:9] = t.to_bytes(4, "little"); b[12] = R.choice([0, 20, 55, 72, 140, 240]); b[13] = R.randint(0, 6)
    b[31:35] = struct.pack("<f", R.choice([0.01, -0.4, 30.0, float("nan"), R.random()])); b[63:65] = R.randint(300, 5000).to_bytes(2, "little")
    return bytes(b)


stream = b"\x00\x17"                                      # stray bytes first
for i in range(60):
    if i % 20 == 0: stream += frame(49, i, bytes([1]) + bytes(24))
    f = frame(47, 18 if i % 9 else 24, second(T0 + i - (i % 13 == 0)))
    if i % 17 == 5: f = f[:40] + bytes([f[40] ^ 1]) + f[41:]  # damaged on the way
    stream += f
    if i % 20 == 19: stream += frame(49, i, bytes([2]) + R.randbytes(24))
    if i % 10 == 3: stream += frame(40, i, (T0 + i).to_bytes(4, "little") + bytes([0, 0, 66, 2]) + R.randbytes(4) + bytes(4))
    if i % 10 == 6: stream += frame(48, i, bytes([R.choice([3, 17])]) + R.randbytes(30))
    if i % 10 == 8: stream += frame(50, i, b"double TAP id=" + b"abcdefghijklmnopqrstuv\x01 done\n")
stream += frame(49, 1, bytes([3]) + bytes(24)) + frame(36, 5, bytes([145, 1, 1, 1, 0x20, 3]) + R.randbytes(120))
chunks, i = [], 0
while i < len(stream):
    n = R.randint(1, 180); chunks.append(stream[i:i + n].hex()); i += n
standard = ["0048", "0148 01".replace(" ", ""), "1048000400 03".replace(" ", ""), "184a10270005", "00"]

json.dump({"csv": CSV, "life": life, "rest": rest, "chunks": chunks, "standardHR": standard, "restingHR": 53.0, "age": 34, "weightKg": 78.0, "heightCm": 179.0, "days": DAYS, "t0": T0, "epochs": epochs, "records": records,
           "whoop": whoop, "whoopNaps": [{"onset": T0 + 5 * 86400 + 50000, "asleepMin": 61.0}], "strain": strain}, open(sys.argv[1], "w"))
