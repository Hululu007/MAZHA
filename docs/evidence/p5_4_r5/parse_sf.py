import re
import glob
import numpy as np

ROOT = r"C:\pt\p5_4_r5"

for path in sorted(glob.glob(ROOT + r"\sf_s*.txt")):
    frames = {}
    periods = []
    with open(path, "r", errors="ignore") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("###"):
                continue
            parts = line.split()
            if len(parts) == 1 and parts[0].isdigit():
                periods.append(int(parts[0]))
                continue
            if len(parts) == 3 and all(p.isdigit() for p in parts):
                d, a, r = (int(p) for p in parts)
                if a <= 0 or r <= 0 or d <= 0:
                    continue
                # drop absurd sentinel values (> 10 days in ns)
                if a > 10**15 or r > 10**15 or d > 10**15:
                    continue
                frames[a] = (d, a, r)
    ts = np.array(sorted(frames.keys()), dtype=np.int64)
    if len(ts) < 2:
        print(path, "frames", len(ts))
        continue
    diff = np.diff(ts) / 1e6
    diff = diff[(diff > 0) & (diff < 10000)]
    period = (np.median(periods) / 1e6) if periods else None
    print(path.split("\\")[-1], "frames", len(ts), "intervals", len(diff),
          "span_s", round((ts[-1] - ts[0]) / 1e9, 2), "refresh_period_ms",
          None if period is None else round(period, 2))
    print("   interval ms  median %.2f p90 %.2f p95 %.2f p99 %.2f max %.2f mean %.2f" % (
        np.median(diff), np.percentile(diff, 90), np.percentile(diff, 95),
        np.percentile(diff, 99), diff.max(), diff.mean()))
    for thr in (8.33, 16.68, 33.34):
        print("   >%.2fms: %d (%.1f%%)" % (thr, int((diff > thr).sum()),
                                          100.0 * (diff > thr).sum() / len(diff)))
