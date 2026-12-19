#!/usr/bin/env python3
"""Recompute the ablation tables from archived measurements. No EDA tools required."""

import hashlib
import json
import math
from pathlib import Path

BASE = Path(__file__).resolve().parent
ABC = "8e401543d3ecf65e3a3631c7a271793a4d356cb0"


def read(path):
    return json.loads((BASE / path).read_text())


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def check(ok, name, key):
    if not ok:
        raise ValueError(f"{name} / {key}")


def check_synthesis(d, result, manifest, data):
    name, synth = result["name"], result["synth"]
    opt = d / "synth"
    report = read(opt / "report.json")
    check(sha(opt / "report.json") == synth["report_sha256"], name, "report digest")
    for filename, expected_hash in manifest["raw_synthesis_sha256"][name].items():
        content = (opt / filename).read_bytes()
        if filename == "timing.rpt":
            content += b"\n\n"  # Restore the two empty lines at the end of OpenSTA's report.
        check(hashlib.sha256(content).hexdigest() == expected_hash, name, filename)
    for field in ("report", "timing_report", "log", "critical_paths"):
        check((BASE / Path(synth[field]).relative_to("ablation")).is_file(), name, field)
    check(synth["abc_commit"] == ABC and synth["abc_binary_sha256"] == manifest["tools"]["abc_binary_sha256"]
          and synth["abc_binary_sha256"] in (opt / "synth.log").read_text(), name, "ABC executable")
    check('abc -exe "/opt/yosys/bin/yosys-abc"' in (opt / "synth.ys").read_text(), name, "ABC selection")
    check(report["mode"] == "opt" and report["abc_constraints"] == data["synthesis"]["abc_constraints"],
          name, "mapping constraints")
    libs = {Path(x["path"]).name: x["sha256"] for x in report["libraries"] if "/opt/asap7/" in x["path"]}
    check(libs == manifest["tools"]["asap7_library_sha256"], name, "Liberty files")
    a, t = report["area"], report["timing"]
    for k, v in data["synthesis"]["timing_constraints"].items():
        check(t[k] == v, name, k)
    for k, v in synth.items():
        if isinstance(v, (int, float)):
            check(a.get(k, t.get(k)) == v, name, k)
    area, freq = a["area_um2"], t["estimated_fmax_mhz"]
    check(math.isclose(area, sum(a[k + "_area_um2"] for k in ("combinational", "sequential", "sram"))),
          name, "area")
    check(freq == 1000 / t["minimum_period_ns"] and t["timing_analyzed"], name, "frequency")
    check(len(t["critical_paths"]) == len(read(opt / "critical_paths.json")["checks"]) == 5,
          name, "paths")
    sources = {r["path"].removeprefix("/work/"): r["sha256"] for r in report["inputs"]}
    expected = dict(result["build"]["source_sha256"])
    expected.pop("scripts/sim.cpp")
    if d.parent.name == "results" and name != "baseline":
        # The runner substitutes parameter defaults only in the synthesis copy of student_top.
        expected["verilog/student_top.sv"] = synth["student_top_sha256"]
    check(sources == expected, name, "RTL inputs")
    check(report["tools"] == {"yosys": manifest["tools"]["yosys"], "opensta": manifest["tools"]["sta"]},
          name, "Yosys / OpenSTA")
    check((opt / "abc.constr").read_text().splitlines() ==
          ["set_driving_cell BUFx2_ASAP7_75t_R", "set_load 1"], name, "ABC constraints")
    check(synth["worst_path"] == {k: t["critical_paths"][0][k] for k in ("startpoint", "endpoint")},
          name, "worst path")
    return area, freq


def check_supplements(manifest, data):
    study = data["historical_predictor_study"]
    archive = read("predictor/archive.json")
    for path, digest in archive["files"].items():
        check(sha(BASE / "predictor" / path) == digest, "historical archive", path)
    measurements = read("predictor/measurements.json")
    group = read("predictor/results.json")
    selected = group["experiments"]
    check(study["revision"] == group["revision"] == measurements["revision"], "predictor", "RTL")
    check(study["measurements_sha256"] == sha(BASE / "predictor/measurements.json"), "predictor", "digest")
    check(len(measurements["patterns"]) == len(study["records"]) == 34, "predictor", "scope")
    check(selected == study["synthesis"] and set(selected) ==
          {"h1-b2-l2-c2", *(f"h{h}-b3-l3-c2" for h in range(1, 5))}, "predictor", "selection")
    for pattern in measurements["patterns"]:
        name = pattern["id"]
        row = study["records"][name]
        check(row["cycles"] == [b["cycles"] for b in pattern["cases"]] and
              row["conditional_mispredictions"] == [b["bm"] for b in pattern["cases"]] and
              all(b["digest"] == study["retired_trace_digest"][b["name"]] for b in pattern["cases"]),
              name, "historical simulation")
    for name in [*selected, "icache-shared-tag"]:
        d = BASE / "predictor" / name if name in selected else BASE / name
        result = read(d / "result.json")
        area, freq = check_synthesis(d, result, manifest, data)
        tests = result["perf"]["benchmarks"]
        reference = study["records"][name] if name in selected else data["experiments"]["baseline"]
        check([b["cycles"] for b in tests] == reference["cycles"] and
              [b["instructions"] for b in tests] == data["simulation"]["instructions"] and
              [b["name"] for b in tests] == manifest["perf_cases"], name, "repeated performance cases")
        g = math.prod(b["instructions"] / b["cycles"] for b in tests) ** (1 / 6)
        check(math.isclose(g, reference["ipc_geomean"]) and math.isclose(g, result["perf"]["ipc_geomean"])
              and math.isclose(g * freq, result["throughput_mips"]), name, "throughput")
        if name in selected:
            row = selected[name]
            base = selected[group["baseline"]]["throughput_mips"]
            check(row["area_um2"] == area and row["estimated_fmax_mhz"] == freq and
                  row["worst_setup_slack_ns"] == result["synth"]["worst_setup_slack_ns"] and
                  math.isclose(row["break_even_mhz"], base / g) and math.isclose(row["throughput_mips"], g * freq)
                  and math.isclose(row["delta_throughput_percent"], 100 * (g * freq / base - 1), abs_tol=1e-10),
                  name, "predictor summary")
            if name != group["baseline"]:
                check(result["patch_sha256"] == sha(BASE / "predictor" / "patches" / (name + ".patch")),
                      name, "RTL patch")
        else:
            check(result["overrides"] == {"ICACHE_SHARED_TAG": 1} and
                  result["synth"] == data["icache_shared_tag"]["synth"], name, "shared tag")


def main():
    manifest = read("run.json")
    matrix = read("matrix.json")["experiments"]
    summary, results = read("summary.json"), read("results.json")
    data = read("rv32im-ablation-results.json")
    rows = {**data["experiments"], **data["joint_experiments"]}
    sim = data["simulation"]
    names = [x["name"] for x in matrix]
    digest = hashlib.sha256(json.dumps(matrix, separators=(",", ":"), sort_keys=True).encode()).hexdigest()
    check(len(set(names)) == len(names) == 57 and set(names) == set(rows), "matrix", "coverage")
    check(manifest["selected"] == names and all(x["synth"] for x in matrix), "matrix", "selection")
    check(manifest["matrix_file_sha256"] == sim["matrix_file_sha256"] == sha(BASE / "matrix.json"),
          "matrix", "file hash")
    check(manifest["tools"]["abc_commit"] == data["synthesis"]["abc_commit"] == ABC, "tools", "ABC")
    for obj in (manifest, results, summary):
        check(obj["matrix_sha256"] == digest, "matrix", "digest")
    for obj in (summary, results):
        check([r["name"] for r in obj["experiments"]] == names, "summary", "ordering")

    ref = read("results/baseline/result.json")
    g0 = ref["perf"]["ipc_geomean"]
    a0, f0 = ref["synth"]["area_um2"], ref["synth"]["estimated_fmax_mhz"]
    correct = stage3 = bonus = perf = 0
    for item, row, raw in zip(matrix, results["experiments"], summary["experiments"]):
        name = item["name"]
        d = BASE / "results" / name
        result = read(d / "result.json")
        synth = result["synth"]
        compact = rows[name]
        check(result["status"] == raw["status"] == row["status"] == "ok", name, "status")
        check(result["effective"] == {**manifest["baseline_parameters"], **item["params"]},
              name, "effective parameters")
        check(item["params"] == result["overrides"] == row["overrides"] == compact["overrides"],
              name, "overrides")
        check(result["build"]["source_sha256"] == sim["sources_sha256"], name, "simulation sources")
        tests = result["perf"]["benchmarks"]
        cycles = [b["cycles"] for b in tests]
        check([b["name"] for b in tests] == sim["program_order"] and cycles == compact["cycles"],
              name, "benchmarks")
        check([b["instructions"] for b in tests] == sim["instructions"], name, "instructions")
        check(result["perf"]["latency"] == manifest["latency"] == 10, name, "latency")
        ipc = [n / c for n, c in zip(sim["instructions"], cycles)]
        g = math.prod(ipc) ** (1 / len(ipc))
        check(ipc == compact["ipc"] == [b["ipc"] for b in tests], name, "per-program IPC")
        check(raw["benchmarks"] == tests and row["benchmarks"] ==
              [{k: v for k, v in b.items() if k != "wall_seconds"} for b in tests], name, "raw counts")
        for obj in (row, raw, compact, result["perf"]):
            check(sum(cycles) == obj["total_cycles"] and math.isclose(g, obj["ipc_geomean"], abs_tol=1e-12),
                  name, "IPC / cycles")
        for b, line in zip(tests, (d / "perf.log").read_text().splitlines(), strict=True):
            check(line.startswith(f"{b['name']} instructions={b['instructions']} cycles={b['cycles']} "),
                  name, "perf.log")
        perf += len(tests)

        area, freq = check_synthesis(d, result, manifest, data)
        check(synth == raw["synth"] == row["synth"], name, "synthesis summary")
        check(all(synth[k] == v for k, v in compact["synth"].items()), name, "report data")
        for obj in (row, raw):
            check(obj["area_um2"] == area and obj["estimated_fmax_mhz"] == freq, name, "area / MHz")
            for k, value, base in (("ipc", g, g0), ("area", area, a0), ("fmax", freq, f0),
                                   ("cycles", sum(cycles), ref["perf"]["total_cycles"])):
                check(math.isclose(obj[f"delta_{k}_percent"], 100 * (value / base - 1), abs_tol=1e-10),
                      name, k + " delta")
        check(math.isclose(row["throughput_mips"], g * freq) and math.isclose(
            row["delta_throughput_percent"], 100 * (g * freq / (g0 * f0) - 1), abs_tol=1e-10), name, "G × MHz")
        ok = g >= 1.0985 and area <= 36000 and freq >= 300
        check(row["meets_stage3"] == ok and row["meets_stage3_500mhz"] == (ok and freq >= 500), name, "limits")
        stage3 += ok
        bonus += ok and freq >= 500
        if g >= 1.0985:
            c = result["correctness"]
            check(c and c["passed"] == 19 and not c["failed"], name, "correctness")
            counts = {b["name"]: b["cycles"] for b in c["cases"]}
            check(counts == data["official_correctness_cycles"][name] and
                  set(counts) == set(data["correctness_checks"]), name, "correctness counts")
            for case, line in zip(c["cases"], (d / "correctness.log").read_text().splitlines(), strict=True):
                check(line.startswith(f"PASS {case['name']} cycles={case['cycles']} "), name, "correctness.log")
            correct += len(counts)
        else:
            check(result["correctness"] is None, name, "correctness scope")
        for program, sample in data["probes"].get(name, {}).items():
            check(sample["cycles"] == cycles[sim["program_order"].index(program)], name, program + " sample")
    totals = manifest["coverage"]["all"]
    check([perf, correct, stage3, bonus] == [totals["performance_passed"], 19 * totals["correctness_configurations"],
          totals["stage3"], totals["stage3_500mhz"]], "manifest", "totals")
    check(len(manifest["raw_synthesis_sha256"]) == 63, "reports", "digest coverage")
    check_supplements(manifest, data)
    print("OK  34 historical predictors, 5 predictor syntheses and 1 shared-tag synthesis, 36 perf checks")
    print(f"OK  {len(names)} syntheses, {perf} perf checks, {correct} correctness checks, "
          f"{stage3} stage 3, {bonus} stage 3 at >=500 MHz")


if __name__ == "__main__":
    main()
