"""Keeps only the traced resources that jitLLM and TornadoVM need (their class files, which TC reads to
compile kernels, and their own settings). The agent's caller filter covers reflection and FFM but not
resources, and other libraries' resources, such as Hibernate's service files, would override the
metadata Spring AOT and GraalVM's repository provide for them."""
import json, sys
path = sys.argv[1]
d = json.load(open(path))
keep = ("uk/ac/manchester/tornado", "org/beehive", "tornado", "jitllm")
res = d.get("resources", [])
kept = [r for r in res if any(k in json.dumps(r) for k in keep) and "META-INF/services" not in json.dumps(r)]
d["resources"] = kept
json.dump(d, open(path, "w"), indent=2)
print(f"filter-trace: kept {len(kept)} of {len(res)} resources")
