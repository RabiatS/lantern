"""Add the pictures and previews to the draft store pages. Never submits. python3 upload.py <repo>"""
import sys, json, time, hashlib, urllib.request, urllib.error, urllib.parse
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, sys.argv[1] + "/scripts"); import asc
OUT = Path(__file__).resolve().parent / "out"
PHONE, MAC = "e5251eda-d5ff-45e2-a23f-533c249c0073", "67ec9526-cf7b-4889-b400-127dba9d86db"
def send(m, p, b):
    r = urllib.request.Request(asc.checked(p), data=json.dumps(b).encode(), method=m, headers={"Authorization": "Bearer "+asc.token(), "Content-Type": "application/json"})
    try: return json.loads(urllib.request.urlopen(r).read() or b"{}")
    except urllib.error.HTTPError as e: raise SystemExit(f"{m} {p} {e.code} {e.read().decode()[:500]}")
def put(kind, sets, setid, f):
    data = f.read_bytes(); attr = {"fileName": f.name if kind == "appPreviews" else f"lantern-{f.parent.name}-{f.name}", "fileSize": len(data)}
    if kind == "appPreviews": attr |= {"mimeType": "video/mp4", "previewFrameTimeCode": "00:00:02:15"}
    one = kind[:-1]; rel = "appPreviewSet" if kind == "appPreviews" else "appScreenshotSet"
    d = send("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": attr, "relationships": {rel: {"data": {"type": sets, "id": setid}}}}})["data"]
    for o in d["attributes"]["uploadOperations"]:
        host = urllib.parse.urlparse(o["url"]).hostname; assert o["url"].startswith("https://") and host.endswith((".apple.com", ".itunes.com", ".amazonaws.com")), host
        r = urllib.request.Request(o["url"], data=data[o["offset"]:o["offset"]+o["length"]], method=o["method"], headers={h["name"]: h["value"] for h in o["requestHeaders"]}); urllib.request.urlopen(r).read()
    send("PATCH", f"/v1/{kind}/{d['id']}", {"data": {"type": kind, "id": d["id"], "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    print("sent", attr["fileName"], flush=True); return kind, d["id"], attr["fileName"]
def fill(loc, shape, files, kind):
    sets, key = ("appPreviewSets", "previewType") if kind == "appPreviews" else ("appScreenshotSets", "screenshotDisplayType")
    have = asc.get(f"/v1/appStoreVersionLocalizations/{loc}/{sets}")["data"]; s = next((x for x in have if x["attributes"][key] == shape), None)
    if s and asc.get(f"/v1/{sets}/{s['id']}/{kind}")["data"]: raise SystemExit(f"{shape} already holds {kind}, stopping")
    s = s or send("POST", f"/v1/{sets}", {"data": {"type": sets, "attributes": {key: shape}, "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc}}}}})["data"]
    return [put(kind, sets, s["id"], f) for f in files]   # one after another, so the order holds
pics = lambda n: sorted((OUT/n).glob("*.png"), key=lambda p: int(p.stem))
jobs = [(PHONE, "APP_IPHONE_67", pics("phone"), "appScreenshots"), (PHONE, "APP_IPAD_PRO_3GEN_129", pics("pad"), "appScreenshots"), (MAC, "APP_DESKTOP", pics("mac"), "appScreenshots"),
        (PHONE, "IPHONE_67", [OUT/"preview-phone.mp4"], "appPreviews"), (PHONE, "IPAD_PRO_3GEN_129", [OUT/"preview-pad.mp4"], "appPreviews")]
with ThreadPoolExecutor(5) as pool: done = [x for r in pool.map(lambda j: fill(*j), jobs) for x in r]
json.dump(done, open(OUT/"uploaded.json", "w"))
