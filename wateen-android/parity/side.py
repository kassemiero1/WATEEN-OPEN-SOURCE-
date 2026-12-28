"""Lays an Android picture beside the iPhone's: side.py iphone.png android.png out.png"""
import sys
from PIL import Image, ImageChops
a, b = (Image.open(p).convert("RGB") for p in sys.argv[1:3])
b = b.resize(a.size) if a.size != b.size else b
out = Image.new("RGB", (a.width * 3 + 40, a.height), "white")
for i, im in enumerate((a, b, ImageChops.difference(a, b))): out.paste(im, (i * (a.width + 20), 0))
out.resize((out.width // 2, out.height // 2)).save(sys.argv[3])
