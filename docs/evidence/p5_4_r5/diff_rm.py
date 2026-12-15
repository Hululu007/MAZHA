from PIL import Image, ImageChops
import numpy as np

a = Image.open(r"C:\pt\p5_4_r5\rm_A.png").convert("RGB")
b = Image.open(r"C:\pt\p5_4_r5\rm_B.png").convert("RGB")
print("sizes", a.size, b.size)

# progress bar strip (device 1856x2160): time row ~ y 1900..2000
box = (0, 1900, 1856, 2000)
ca, cb = a.crop(box), b.crop(box)
d = ImageChops.difference(ca, cb)
bbox = d.getbbox()
arr = np.asarray(d).astype(int)
print("bbox", bbox, "maxdiff", arr.max(),
      "nonzero>8 px", int((arr.sum(axis=2) > 8).sum()), "of", arr.shape[0] * arr.shape[1])

da = np.asarray(ImageChops.difference(a, b)).astype(int)
print("whole nonzero>8", int((da.sum(axis=2) > 8).sum()), "of", da.shape[0] * da.shape[1])

rows = np.where((arr.sum(axis=2) > 8).sum(axis=1) > 0)[0] + 1900
print("rows with diff:", (int(rows.min()), int(rows.max()), len(rows)) if len(rows) else None)

d.save(r"C:\pt\p5_4_r5\rm_diff_strip.png")
