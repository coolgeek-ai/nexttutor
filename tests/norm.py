import re, sys
t = open(sys.argv[1], encoding="utf-8", errors="replace").read()
t = re.sub(r"nt-selftest\.[A-Za-z0-9]+", "nt-selftest.X", t)
t = re.sub(r"st-app-\d+", "st-app-N", t)
t = re.sub(r"nexttutor 3\.[01] 自测", "nexttutor V 自测", t)
t = re.sub(r"/tmp/[^\s]*|/home/[^\s]*", "PATH", t)
print("\n".join(l for l in t.split("\n") if "沙盒保留" not in l).rstrip("\n"))
