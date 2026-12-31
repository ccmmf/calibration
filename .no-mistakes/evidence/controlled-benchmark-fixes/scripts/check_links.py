"""Render RICE_DRYDOWN_FOLLOWUP.md with pandoc (GitHub-flavoured) and resolve every
relative link in the rendered HTML; then check the generator sentence's files are listed."""
import csv, hashlib, json, re, subprocess, sys
from html.parser import HTMLParser
from pathlib import Path

base = Path(sys.argv[1]); out_html = Path(sys.argv[2])
subprocess.run(["pandoc", "-f", "gfm", "-t", "html5", "-s", "--metadata", "title=RICE_DRYDOWN_FOLLOWUP.md (HEAD 6b7e624)",
                str(base / "RICE_DRYDOWN_FOLLOWUP.md"), "-o", str(out_html)], check=True)

class P(HTMLParser):
    def __init__(s): super().__init__(); s.links=[]; s.cur=None
    def handle_starttag(s, t, a):
        if t == "a": s.cur=[dict(a).get("href"), ""]
    def handle_data(s, d):
        if s.cur is not None: s.cur[1]+=d
    def handle_endtag(s, t):
        if t == "a" and s.cur: s.links.append(tuple(s.cur)); s.cur=None
p = P(); p.feed(out_html.read_text())
fail = []
rel = [(h, t) for h, t in p.links if h and not re.match(r"^(https?:|#|mailto:)", h)]
print(f"rendered {len(p.links)} links, {len(rel)} relative")
for h, t in rel:
    f = base / h
    ok = f.is_file() and f.stat().st_size > 0
    print(f"  {'PASS' if ok else 'FAIL'} [{t}] -> {h} ({f.stat().st_size if f.exists() else 'MISSING'} bytes)")
    if not ok: fail.append(h)

print("\n'daily output' link target:")
daily = [h for h, t in rel if t == "daily output"]
print("  hrefs:", daily)
if daily != ["results/forced_drydown_daily.csv"]: fail.append("daily output link")
rows = list(csv.DictReader(open(base / "results/forced_drydown_daily.csv")))
print(f"  {len(rows)} rows; columns: {list(rows[0])}")
dates_per_key = {}
for r in rows: dates_per_key.setdefault((r["task"], r["scenario"], r["year"]), set()).add(r["date"])
print(f"  {len(dates_per_key)} task/scenario/year series; distinct dates per series: {sorted({len(v) for v in dates_per_key.values()})}")
print(f"  scenarios: {sorted({r['scenario'] for r in rows})}")

print("\ngenerator sentence vs listed files:")
md = (base / "RICE_DRYDOWN_FOLLOWUP.md").read_text()
gen = re.search(r"`run_forced_rice_drydown.py` writes (.*?), and its SHA-256", md, re.S).group(1)
items = [re.sub(r"^the ", "", x.strip()) for x in re.split(r",\s*|\s+and\s+", " ".join(gen.split())) if x.strip()]
print("  generator writes:", items)
text_to_href = {" ".join(t.split()): h for h, t in rel}
expected = {"forced-run summary": "forced-run summary", "daily output": "daily output", "trajectory": "realized trajectory",
            "water ledger": "external water ledger", "log audit": "log audit", "methane-window bounds": "methane-window bounds",
            "storage-loss gap": "model-evolved storage-loss gap", "provenance": "forced-run provenance"}
for it in items:
    label = expected.get(it)
    ok = label in text_to_href
    print(f"  {'PASS' if ok else 'FAIL'} '{it}' listed above as [{label}] -> {text_to_href.get(label)}")
    if not ok: fail.append(it)
prov = json.load(open(base / "results/forced_drydown_provenance.json"))
sha = hashlib.sha256((base / "run_forced_rice_drydown.py").read_bytes()).hexdigest()
ok = sha == prov["script_sha256"]
print(f"  {'PASS' if ok else 'FAIL'} run_forced_rice_drydown.py sha256 {sha[:16]}... == provenance script_sha256 {prov['script_sha256'][:16]}...")
if not ok: fail.append("sha")
print("\nRESULT:", "FAIL " + str(fail) if fail else "ALL CHECKS PASS")
sys.exit(1 if fail else 0)
