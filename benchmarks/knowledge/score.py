#!/usr/bin/env python3
"""Score knowledge-audit against the planted ground truth in expected.json.

Runs the bundled knowledge-audit-impl.py over the repo built by setup.sh, parses
its report, and checks the orphaned / stale / unpromoted / open sets exactly. Prints
precision and recall per check; exits non-zero on any false positive or false
negative. Stdlib only.

Usage: score.py [separate|nested]          builds the case with setup.sh (default: both)
       score.py <repo> <separate|nested>
"""
import json
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
IMPL = HERE.parent.parent / "knowledge-kit" / "bin" / "knowledge-audit-impl.py"


def run_audit(repo, args):
    r = subprocess.run([sys.executable, str(IMPL), "--root", repo, *args],
                       capture_output=True, text=True, encoding="utf-8", check=True)
    return r.stdout


def sections(report):
    secs, cur = {}, None
    for ln in report.splitlines():
        if ln.startswith("## "):
            cur = ln[3:].strip()
            secs[cur] = []
        elif cur is not None:
            secs[cur].append(ln)
    return secs


def body(secs, needle):
    for k, v in secs.items():
        if needle.lower() in k.lower():
            return v
    return []


def backticked(lines):
    out = []
    for ln in lines:
        if ln.lstrip().startswith("- "):
            m = re.search(r"`([^`]+)`", ln)
            if m:
                out.append(m.group(1))
    return out


def score_set(name, expected, got):
    exp, g = set(expected), set(got)
    fp, fn = g - exp, exp - g
    recall = len(exp & g) / len(exp) if exp else 1.0
    precision = len(exp & g) / len(g) if g else 1.0
    ok = not fp and not fn
    print(f"## {name}: {'PASS' if ok else 'FAIL'}  recall={recall:.2f} precision={precision:.2f}")
    if fn:
        print(f"   MISSED (false negatives): {sorted(fn)}")
    if fp:
        print(f"   EXTRA  (false positives): {sorted(fp)}")
    return ok


def score(repo, case):
    expected = json.loads((HERE / "expected.json").read_text(encoding="utf-8"))[case]
    secs = sections(run_audit(repo, expected["args"]))

    orphans = backticked(body(secs, "Orphaned"))
    stale = backticked(body(secs, "Stale"))
    unpromoted = re.findall(r"###\s+session\s+(\d+)", "\n".join(body(secs, "Unpromoted")))

    print(f"# knowledge-audit benchmark: {case}\n")
    ok = True
    ok &= score_set("orphaned", expected["orphans"], orphans)
    ok &= score_set("stale", expected["stale"], stale)
    ok &= score_set("unpromoted", expected["unpromoted_sessions"], unpromoted)
    ok &= score_set("left open", expected["left_open"], backticked(body(secs, "left open")))
    print(f"\nVERDICT: {'PASS' if ok else 'FAIL'}\n")
    return ok


def main():
    args = sys.argv[1:]
    if len(args) == 2:
        return 0 if score(args[0], args[1]) else 1
    ok = True
    for case in args or ["separate", "nested"]:
        repo = subprocess.run(["sh", str(HERE / "setup.sh"), case], capture_output=True,
                              text=True, encoding="utf-8", check=True).stdout.splitlines()[-1]
        ok &= score(repo, case)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
