import cv2, sys, os, numpy as np
src, out = sys.argv[1], sys.argv[2]
cap = cv2.VideoCapture(src)
fps = cap.get(cv2.CAP_PROP_FPS); n = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
w = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH)); h = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
print('fps', fps, 'frames', n, 'size', w, h, 'dur', n / fps)
step = max(1, int(fps * 0.5))
frames = []; prev = None; i = 0
while True:
    ok, f = cap.read()
    if not ok: break
    if i % step == 0:
        small = cv2.resize(f, (64, 64)).astype(float)
        if prev is None or np.abs(small - prev).mean() > 6:
            frames.append((i / fps, f)); prev = small
    i += 1
print('kept', len(frames))
for t, f in frames:
    cv2.imwrite(os.path.join(out, f'f_{t:06.2f}.jpg'), f, [cv2.IMWRITE_JPEG_QUALITY, 88])
# contact sheets of 8 (4x2), each tile scaled to 300 wide
tw = 300; th = int(h * tw / w)
for s in range(0, len(frames), 8):
    tiles = []
    for t, f in frames[s:s + 8]:
        im = cv2.resize(f, (tw, th))
        cv2.putText(im, f'{t:.1f}s', (6, 22), cv2.FONT_HERSHEY_SIMPLEX, 0.6, (0, 0, 255), 2)
        tiles.append(im)
    while len(tiles) < 8: tiles.append(np.full((th, tw, 3), 255, np.uint8))
    sheet = np.vstack([np.hstack(tiles[:4]), np.hstack(tiles[4:])])
    cv2.imwrite(os.path.join(out, f'sheet{s // 8:02d}.jpg'), sheet, [cv2.IMWRITE_JPEG_QUALITY, 85])
