"""Check listing.md against Apple's character limits."""
import pathlib, re, sys

text = (pathlib.Path(__file__).parent / "listing.md").read_text()
bad = "\u2014" in text
for title, limit, body in re.findall(r"^## ([^\n]*?) \((\d+)\)\n\n(.*?)(?=\n\n## )", text, re.S | re.M):
    over = len(body) > int(limit)
    bad |= over
    print(f"{'OVER' if over else 'ok':4} {len(body):5} of {limit:4}  {title}")
sys.exit(bad)
