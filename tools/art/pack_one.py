"""Пакует атласы одного монстра и дописывает его в scripts/monsters/monster_atlas.gd."""
import json, os, glob, math, sys, re
import cv2, numpy as np
mid, ANIM, GAME = sys.argv[1], sys.argv[2], sys.argv[3]
FPS = {"idle": 12, "attack": 18, "poses": 0, "tremble": 18, "jumpscare": 26}
meta = json.load(open(f"{ANIM}/anim.json"))
out = f"{GAME}/assets/monsters/{mid}"; os.makedirs(out, exist_ok=True)
entry = {}
for clip, info in meta["clips"].items():
    files = sorted(glob.glob(f"{ANIM}/{clip}_*.png")); n = len(files)
    frames = [cv2.imread(f, cv2.IMREAD_UNCHANGED) for f in files]
    h, w = frames[0].shape[:2]
    cols = 5 if clip == "jumpscare" else min(n, 6); rows = math.ceil(n / cols)
    atlas = np.zeros((rows * h, cols * w, 4), np.uint8)
    for i, f in enumerate(frames):
        r, c = divmod(i, cols); atlas[r*h:(r+1)*h, c*w:(c+1)*w] = f
    if clip == "jumpscare":
        a = atlas[..., 3:4].astype(np.float32) / 255
        cv2.imwrite(f"{out}/{clip}.jpg", (atlas[..., :3] * a).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 88])
        path = f"res://assets/monsters/{mid}/{clip}.jpg"
    else:
        cv2.imwrite(f"{out}/{clip}.png", atlas, [cv2.IMWRITE_PNG_COMPRESSION, 9])
        path = f"res://assets/monsters/{mid}/{clip}.png"
    entry[clip] = {"path": path, "frames": n, "cols": cols, "rows": rows, "w": w, "h": h,
                   "fps": float(FPS.get(clip, 12)), "loop": bool(info.get("loop", False))}
first = sorted(glob.glob(f"{ANIM}/idle_*.png"))[0]
cv2.imwrite(f"{out}/portrait.png", cv2.imread(first, cv2.IMREAD_UNCHANGED))
p = f"{GAME}/scripts/monsters/monster_atlas.gd"; s = open(p).read()
m = re.search(r"const DATA := (\{.*?\n\})\n", s, re.S)
data = json.loads(m.group(1)); data[mid] = entry
s = s[:m.start(1)] + json.dumps(data, indent="\t") + s[m.end(1):]
open(p, "w").write(s)
print(mid, {k: v["frames"] for k, v in entry.items()})
