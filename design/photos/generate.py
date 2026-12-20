# Generates recipe photos via the Gemini API (key injected by the network proxy). Usage: python3 generate.py b2 b3 ...
import json, re, sys, base64, subprocess, urllib.request, os
S = os.environ.get("OUT", ".")
MODEL = os.environ.get("MODEL", "gemini-3.1-flash-image")
md = open("/home/user/family-meal-planner/design/photos/prompts.md").read()
prompts = dict(re.findall(r"\*\*\d+\. (\w+)\.png\*\* \([^)]*\)\n(.+)", md))
ref = base64.b64encode(open(f"{S}/ref-small.jpg", "rb").read()).decode()
for rid in sys.argv[1:]:
    text = "The attached photo is the style reference: match its surface, light, overhead angle, plate style and colour exactly, but show a different dish. " + prompts[rid]
    body = {"contents": [{"parts": [{"inline_data": {"mime_type": "image/jpeg", "data": ref}}, {"text": text}]}],
            "generationConfig": {"responseModalities": ["IMAGE"], "imageConfig": {"aspectRatio": "4:3", "imageSize": "2K"}}}
    req = urllib.request.Request(f"https://generativelanguage.googleapis.com/v1beta/models/{MODEL}:generateContent",
        data=json.dumps(body).encode(), headers={"content-type": "application/json", "x-goog-api-key": "dummy"})
    try:
        r = json.load(urllib.request.urlopen(req, timeout=180))
    except urllib.error.HTTPError as e:
        print(rid, "HTTP", e.code, e.read()[:1500].decode()); continue
    parts = r["candidates"][0]["content"]["parts"]
    img = next((p for p in parts if "inlineData" in p or "inline_data" in p), None)
    if not img: print(rid, "NO IMAGE", json.dumps(r)[:400]); continue
    d = img.get("inlineData") or img.get("inline_data")
    raw = f"{S}/gen/{rid}.raw"; open(raw, "wb").write(base64.b64decode(d["data"]))
    subprocess.run(["convert", raw, "-quality", "90", f"{S}/gen/{rid}.jpg"], check=True)
    os.remove(raw)
    print(rid, "ok", d.get("mimeType"), subprocess.run(["identify", "-format", "%wx%h %b", f"{S}/gen/{rid}.jpg"], capture_output=True, text=True).stdout, json.dumps(r.get("usageMetadata")))
