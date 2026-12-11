#!/usr/bin/env python3
"""Run parameter/feature ablations for the RV32IM out-of-order core.

The runner reuses the official simulator harness and the verification build
entry. It builds one Verilator model per configuration, runs every
``perf_*`` testcase, and optionally synthesizes representative points with the
unchanged course Yosys/OpenSTA flow. Results are written as per-experiment
JSON, an aggregate JSON, and a Markdown table.

Examples:
  python3 verification/runners/run_ablation.py --list
  python3 verification/runners/run_ablation.py --validate-only
  python3 verification/runners/run_ablation.py --dry-run
  python3 verification/runners/run_ablation.py --only baseline,no-select-load
  python3 verification/runners/run_ablation.py --synth marked
  python3 verification/runners/run_ablation.py --synth all --resume
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import platform
import re
import shlex
import shutil
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))

from oj_io import prepare_case, compare_output
from toolchain import DEFAULT_APPIMAGE, enter_appimage

CYCLES = re.compile(r"^CPU2026 cycles=(\d+)$", re.MULTILINE)
PARAMETER = re.compile(r"parameter\s+integer\s+(\w+)\s*=\s*([^,\n]+)")
INTEGER = re.compile(r"-?\d+")
NAME = re.compile(r"[A-Za-z_]\w*")

DEFAULT_CORRECTNESS = (
    "correctness_add_to_100",
    "correctness_array_test1",
    "correctness_gcd",
    "correctness_hanoi",
    "correctness_statement_test",
)


def experiment(name, group, description, params, synth=False):
    return {"name": name, "group": group, "description": description,
            "params": dict(params), "synth": bool(synth)}


def default_matrix():
    return [
        experiment("baseline", "baseline", "default V10 configuration", {}, True),

        experiment("width-scalar", "width", "all four pipeline widths forced to 1",
                   {"FETCH_WIDTH": 1, "RENAME_WIDTH": 1, "ISSUE_WIDTH": 1, "COMMIT_WIDTH": 1}, True),
        experiment("fetch-width-1", "width", "single-instruction fetch width",
                   {"FETCH_WIDTH": 1}),
        experiment("issue-width-1", "width", "single-issue execution",
                   {"ISSUE_WIDTH": 1}),
        experiment("rename-width-1", "width", "single-instruction rename",
                   {"RENAME_WIDTH": 1}),
        experiment("commit-width-1", "width", "single-instruction commit",
                   {"COMMIT_WIDTH": 1}),

        experiment("no-predict", "frontend", "disable BTB and direction prediction",
                   {"PREDICT_ENABLE": 0}, True),
        experiment("btb-16", "frontend", "shrink BTB to 16 entries",
                   {"BTB_ENTRIES": 16}),
        experiment("btb-256", "frontend", "enlarge BTB to 256 entries",
                   {"BTB_ENTRIES": 256}),
        experiment("local-history-0", "frontend", "bimodal-only direction prediction",
                   {"LOCAL_HISTORY_BITS": 0}),
        experiment("local-history-2", "frontend", "two-bit local history",
                   {"LOCAL_HISTORY_BITS": 2}),
        experiment("btb-index-plain", "frontend", "plain PC BTB index instead of XOR folding",
                   {"BTB_INDEX_XOR": 0}),
        experiment("redirect-overlap-0", "frontend", "disable new-path overlap with draining fetch",
                   {"REDIRECT_OVERLAP": 0}),
        experiment("response-bypass-0", "frontend", "disable fetch-response bypass to decode",
                   {"RESPONSE_BYPASS": 0}),
        experiment("redirect-request-0", "frontend", "do not issue the target fetch on the redirect cycle",
                   {"REDIRECT_REQUEST": 0}),
        experiment("fetch-queue-8", "frontend", "halve the instruction FIFO",
                   {"FETCH_QUEUE_DEPTH": 8}),
        experiment("fetch-queue-32", "frontend", "double the instruction FIFO",
                   {"FETCH_QUEUE_DEPTH": 32}),
        experiment("fetch-outstanding-2", "frontend", "halve outstanding fetch requests",
                   {"FETCH_OUTSTANDING": 2}),
        experiment("fetch-outstanding-8", "frontend", "double outstanding fetch requests",
                   {"FETCH_OUTSTANDING": 8}),

        experiment("rob-16", "capacity", "halve the reorder buffer",
                   {"ROB_DEPTH": 16}, True),
        experiment("rob-64", "capacity", "double the reorder buffer",
                   {"ROB_DEPTH": 64}, True),
        experiment("prf-48", "capacity", "shrink the physical register file",
                   {"PRF_SIZE": 48}),
        experiment("prf-96", "capacity", "enlarge the physical register file",
                   {"PRF_SIZE": 96}, True),
        experiment("iq-6", "capacity", "halve the issue queue",
                   {"IQ_DEPTH": 6}),
        experiment("iq-16", "capacity", "enlarge the issue queue",
                   {"IQ_DEPTH": 16}),
        experiment("lsq-8", "capacity", "halve the load/store credit",
                   {"LSQ_DEPTH": 8}),
        experiment("lsq-32", "capacity", "double the load/store credit",
                   {"LSQ_DEPTH": 32}),
        experiment("mq-8", "capacity", "halve the persistent memory queue",
                   {"MEM_QUEUE_DEPTH": 8}),
        experiment("mq-32", "capacity", "double the persistent memory queue",
                   {"MEM_QUEUE_DEPTH": 32}),
        experiment("checkpoints-4", "capacity", "halve branch checkpoints",
                   {"BRANCH_CHECKPOINTS": 4}),
        experiment("checkpoints-16", "capacity", "double branch checkpoints",
                   {"BRANCH_CHECKPOINTS": 16}),

        experiment("no-select-load", "feature", "disable selection-cycle load admission",
                   {"SELECT_LOAD": 0}, True),
        experiment("no-execute-redirect", "feature", "disable execute-cycle frontend redirect",
                   {"EXECUTE_REDIRECT": 0}),
        experiment("no-early-recovery", "feature", "recover the backend at commit instead of early",
                   {"EARLY_RECOVERY": 0}, True),
        experiment("no-early-fetch", "feature", "disable early fetch after misprediction",
                   {"EARLY_FETCH": 0}),
        experiment("no-load-request-bypass", "feature", "route new loads through the memory queue",
                   {"LOAD_REQUEST_BYPASS": 0}),
        experiment("no-parallel-store", "feature", "serialize load and store enqueue",
                   {"PARALLEL_STORE_ENQUEUE": 0}),
        experiment("no-parallel-completion", "feature", "share the A-lane completion port",
                   {"PARALLEL_COMPLETION": 0}),
        experiment("train-execute", "feature", "train the predictor from execute instead of commit",
                   {"TRAIN_EXECUTE": 1}),

        experiment("icache-1k", "cache", "shrink the I-cache to 1 KiB",
                   {"ICACHE_BYTES": 1024}),
        experiment("icache-4k", "cache", "enlarge the I-cache to 4 KiB",
                   {"ICACHE_BYTES": 4096}),
        experiment("icache-line-64", "cache", "64-byte I-cache lines",
                   {"ICACHE_LINE_BYTES": 64}),
        experiment("dcache-8k", "cache", "shrink the D-cache to 8 KiB",
                   {"DCACHE_BYTES": 8192}, True),
        experiment("dcache-16k", "cache", "shrink the D-cache to 16 KiB",
                   {"DCACHE_BYTES": 16384}),
        experiment("dcache-64k", "cache", "enlarge the D-cache to 64 KiB",
                   {"DCACHE_BYTES": 65536}, True),
        experiment("dcache-1way", "cache", "direct-mapped D-cache",
                   {"DCACHE_WAYS": 1}),
        experiment("dcache-2way", "cache", "two-way D-cache",
                   {"DCACHE_WAYS": 2}),
        experiment("dcache-line-64", "cache", "64-byte D-cache lines",
                   {"DCACHE_LINE_BYTES": 64}),
        experiment("dcache-line-512", "cache", "512-byte D-cache lines",
                   {"DCACHE_LINE_BYTES": 512}),
        experiment("write-through", "cache", "write-through, write-no-allocate D-cache",
                   {"DCACHE_WRITE_BACK": 0, "DCACHE_WAYS": 1}, True),
        experiment("fast-hit-off", "cache", "disable D-cache synchronous hit bypass",
                   {"FAST_HIT_RESPONSE": 0}),
        experiment("pipelined-store-off", "cache", "disable overlap of successive store hits",
                   {"PIPELINED_STORE_HITS": 0}),
        experiment("fast-instr-off", "cache", "disable I-cache synchronous hit bypass",
                   {"FAST_INSTRUCTION_RESPONSE": 0}),
    ]


def read_json(path):
    return json.loads(Path(path).read_text())


def write_json(path, data):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, sort_keys=False) + "\n")


def jsonable(value):
    if isinstance(value, Path):
        return str(value)
    if isinstance(value, dict):
        return {key: jsonable(item) for key, item in value.items()}
    if isinstance(value, (list, tuple)):
        return [jsonable(item) for item in value]
    return value


def parse_defaults(text):
    return {name: value.strip() for name, value in PARAMETER.findall(text)}


def resolve_value(name, raw, defaults, stack):
    if name in stack:
        raise ValueError(f"recursive parameter default: {' -> '.join([*stack, name])}")
    if INTEGER.fullmatch(raw):
        return int(raw)
    if NAME.fullmatch(raw):
        if raw not in defaults:
            raise ValueError(f"unknown parameter reference: {raw}")
        return resolve_value(raw, defaults[raw], defaults, [*stack, name])
    raise ValueError(f"unsupported parameter expression for {name}: {raw}")


def effective_config(overrides, defaults):
    raw = dict(defaults)
    for name, value in overrides.items():
        if name not in raw:
            raise ValueError(f"unknown student_top parameter: {name}")
        raw[name] = str(value)
    return {name: resolve_value(name, value, raw, []) for name, value in raw.items()}


def power_of_two(value):
    return value > 0 and value & (value - 1) == 0


def validate_config(config):
    for key in ("FETCH_WIDTH", "RENAME_WIDTH", "ISSUE_WIDTH", "COMMIT_WIDTH"):
        if config[key] not in (1, 2):
            raise ValueError(f"{key} must be 1 or 2")
    if config["ROB_DEPTH"] < 2:
        raise ValueError("ROB_DEPTH must be at least 2")
    if config["PRF_SIZE"] < 33:
        raise ValueError("PRF_SIZE must be at least 33")
    if config["IQ_DEPTH"] < 1:
        raise ValueError("IQ_DEPTH must be positive")
    if not 1 <= config["LSQ_DEPTH"] <= config["ROB_DEPTH"]:
        raise ValueError("LSQ_DEPTH must be between 1 and ROB_DEPTH")
    if config["MEM_QUEUE_DEPTH"] < 1:
        raise ValueError("MEM_QUEUE_DEPTH must be positive")
    if config["BRANCH_CHECKPOINTS"] < 1:
        raise ValueError("BRANCH_CHECKPOINTS must be positive")
    if config["RAS_DEPTH"] < 0:
        raise ValueError("RAS_DEPTH must be nonnegative")
    if not 1 <= config["BTB_ENTRIES"] <= 65536:
        raise ValueError("BTB_ENTRIES must be in 1..65536")
    if not 0 <= config["LOCAL_HISTORY_BITS"] <= 4:
        raise ValueError("LOCAL_HISTORY_BITS must be in 0..4")
    for key in ("FETCH_QUEUE_DEPTH", "FETCH_OUTSTANDING"):
        if config[key] < 1:
            raise ValueError(f"{key} must be positive")
    for key in ("FAST_HIT_RESPONSE", "PIPELINED_STORE_HITS", "FAST_INSTRUCTION_RESPONSE",
                "DCACHE_WRITE_BACK", "PREDICT_ENABLE", "BTB_INDEX_XOR", "REDIRECT_OVERLAP",
                "RESPONSE_BYPASS", "REDIRECT_REQUEST", "SELECT_LOAD", "LOAD_REQUEST_BYPASS",
                "PARALLEL_STORE_ENQUEUE", "EXECUTE_REDIRECT", "EARLY_FETCH", "EARLY_RECOVERY",
                "PARALLEL_COMPLETION", "TRAIN_EXECUTE"):
        if config[key] not in (0, 1):
            raise ValueError(f"{key} must be 0 or 1")
    for key in ("ICACHE_BYTES", "DCACHE_BYTES", "ICACHE_LINE_BYTES", "DCACHE_LINE_BYTES"):
        if not power_of_two(config[key]):
            raise ValueError(f"{key} must be a power of two")
    if config["ICACHE_BYTES"] > 2 * 1024 * 1024 or config["DCACHE_BYTES"] > 2 * 1024 * 1024:
        raise ValueError("each cache must be at most 2 MiB")
    if config["ICACHE_WAYS"] != 1:
        raise ValueError("ICACHE_WAYS must be 1")
    if config["DCACHE_WAYS"] not in (1, 2, 4):
        raise ValueError("DCACHE_WAYS must be 1, 2 or 4")
    if config["DCACHE_WRITE_BACK"] == 0 and config["DCACHE_WAYS"] != 1:
        raise ValueError("write-through D-cache requires DCACHE_WAYS=1")
    if config["ICACHE_LINE_BYTES"] < 4 or config["ICACHE_LINE_BYTES"] > config["ICACHE_BYTES"]:
        raise ValueError("ICACHE_LINE_BYTES must be 4..ICACHE_BYTES")
    per_way = config["DCACHE_BYTES"] // config["DCACHE_WAYS"]
    if config["DCACHE_LINE_BYTES"] < 4 or config["DCACHE_LINE_BYTES"] > per_way:
        raise ValueError("DCACHE_LINE_BYTES must be 4..bytes per way")


def load_matrix(path):
    data = read_json(path)
    experiments = data.get("experiments") if isinstance(data, dict) else data
    if not isinstance(experiments, list) or not experiments:
        raise ValueError("matrix must contain a nonempty experiments list")
    result = []
    for item in experiments:
        if not isinstance(item, dict) or not isinstance(item.get("name"), str):
            raise ValueError("each experiment needs a string name")
        params = item.get("params", {})
        if not isinstance(params, dict):
            raise ValueError(f"{item['name']}: params must be an object")
        normalized = {}
        for key, value in params.items():
            if isinstance(value, bool) or not isinstance(value, (int, str)):
                raise ValueError(f"{item['name']}: {key} must be an integer")
            text = str(value)
            if not INTEGER.fullmatch(text):
                raise ValueError(f"{item['name']}: {key} must be an integer")
            normalized[key] = int(text)
        result.append({"name": item["name"], "group": item.get("group", "custom"),
                       "description": item.get("description", ""), "params": normalized,
                       "synth": bool(item.get("synth", False))})
    names = [item["name"] for item in result]
    if len(names) != len(set(names)):
        raise ValueError("experiment names must be unique")
    return result


def select_experiments(matrix, only, groups):
    if only:
        wanted = set(only)
        missing = wanted - {item["name"] for item in matrix}
        if missing:
            raise ValueError(f"unknown experiment(s): {', '.join(sorted(missing))}")
        return [item for item in matrix if item["name"] in wanted]
    if groups:
        wanted = set(groups)
        missing = wanted - {item["group"] for item in matrix}
        if missing:
            raise ValueError(f"unknown group(s): {', '.join(sorted(missing))}")
        return [item for item in matrix if item["group"] in wanted]
    return list(matrix)


def matrix_digest(experiments):
    payload = json.dumps(experiments, sort_keys=True, separators=(",", ":")).encode()
    return hashlib.sha256(payload).hexdigest()


def tail(path, lines=40):
    try:
        content = Path(path).read_text(errors="replace").splitlines()
    except OSError:
        return ""
    return "\n".join(content[-lines:])


def run_logged(command, log_path, cwd=ROOT, env=None):
    log_path = Path(log_path)
    log_path.parent.mkdir(parents=True, exist_ok=True)
    print("[cmd] " + shlex.join(str(item) for item in command), flush=True)
    with log_path.open("w") as log:
        completed = subprocess.run([str(item) for item in command], cwd=cwd, env=env,
                                   stdout=log, stderr=subprocess.STDOUT)
    if completed.returncode:
        raise RuntimeError(f"command failed with status {completed.returncode}; "
                           f"see {log_path}\n{tail(log_path)}")
    return completed


def sim_command(args, out, overrides):
    command = [sys.executable, str(ROOT / "verification/runners/build_trace.py"),
               "--out", str(out), "--jobs", str(args.jobs),
               "--filelist", str(ROOT / "verilog/filelist.f"),
               "--cxx", args.cxx, "--make", args.make, "--ar", args.ar]
    if args.verilator:
        command += ["--verilator", args.verilator]
    if args.sim_threads != 1:
        command += ["--threads", str(args.sim_threads)]
    parameters = {key: str(value) for key, value in overrides.items()}
    parameters["TRACE"] = "0"
    for key, value in parameters.items():
        command += ["--param", f"{key}={value}"]
    return command


def perf_cases(testcases):
    return sorted(path for path in Path(testcases).glob("perf_*") if path.is_dir())


def correctness_cases(testcases, names):
    cases = []
    for name in names:
        path = Path(testcases) / name
        if not path.is_dir():
            raise ValueError(f"correctness case does not exist: {path}")
        cases.append(path)
    return cases


def execute_case(sim, case, max_cycles, latency, timeout):
    data, answer = prepare_case(case, max_cycles, latency)
    started = time.monotonic()
    completed = subprocess.run([str(sim)], input=data, text=True, capture_output=True,
                               timeout=timeout)
    elapsed = time.monotonic() - started
    if completed.returncode:
        raise RuntimeError(f"{case.name}: simulator exited with status "
                           f"{completed.returncode}: {completed.stderr.strip()}")
    error = compare_output(completed.stdout, answer)
    if error:
        raise RuntimeError(f"{case.name}: {error}")
    match = CYCLES.search(completed.stderr)
    if not match:
        raise RuntimeError(f"{case.name}: missing cycle report on stderr")
    return int(match.group(1)), elapsed


def run_perf(sim, cases, max_cycles, latency, timeout, log_path):
    benchmarks = []
    with Path(log_path).open("w") as log:
        for case in cases:
            instructions = int(read_json(case / "metrics.json")["dynamic_instructions"])
            cycles, elapsed = execute_case(sim, case, max_cycles, latency, timeout)
            ipc = instructions / cycles
            benchmarks.append({"name": case.name, "instructions": instructions,
                               "cycles": cycles, "ipc": ipc,
                               "wall_seconds": elapsed})
            log.write(f"{case.name} instructions={instructions} cycles={cycles} "
                      f"ipc={ipc:.9f} wall={elapsed:.3f}s\n")
            print(f"  {case.name:24s} cycles={cycles:10d} ipc={ipc:.6f}", flush=True)
    geomean = math.exp(sum(math.log(item["ipc"]) for item in benchmarks) / len(benchmarks))
    return {"benchmarks": benchmarks, "ipc_geomean": geomean,
            "total_cycles": sum(item["cycles"] for item in benchmarks),
            "total_wall_seconds": sum(item["wall_seconds"] for item in benchmarks)}


def run_correctness(sim, cases, max_cycles, latency, timeout, log_path):
    passed = []
    with Path(log_path).open("w") as log:
        for case in cases:
            try:
                cycles, elapsed = execute_case(sim, case, max_cycles, latency, timeout)
            except (OSError, RuntimeError, subprocess.TimeoutExpired) as error:
                log.write(f"FAIL {case.name}: {error}\n")
                return {"cases": passed, "passed": len(passed), "failed": case.name,
                        "error": str(error)}
            passed.append({"name": case.name, "cycles": cycles, "wall_seconds": elapsed})
            log.write(f"PASS {case.name} cycles={cycles} wall={elapsed:.3f}s\n")
            print(f"  {case.name:32s} PASS cycles={cycles}", flush=True)
    return {"cases": passed, "passed": len(passed), "failed": None, "error": None}


def rewrite_defaults(path, overrides):
    text = Path(path).read_text()
    for name, value in overrides.items():
        pattern = re.compile(r"(parameter\s+integer\s+" + re.escape(name) + r"\s*=\s*)([^,\n]+)")
        text, count = pattern.subn(lambda match: match.group(1) + str(value), text, count=1)
        if count != 1:
            raise ValueError(f"could not override parameter {name} in {path}")
    Path(path).write_text(text)


def synth_source(out, overrides):
    source = Path(out) / "synth-src"
    if source.exists():
        shutil.rmtree(source)
    shutil.copytree(ROOT / "verilog", source / "verilog")
    rewrite_defaults(source / "verilog/student_top.sv", overrides)
    return source / "verilog/filelist.f"


def synth_command(args, filelist, out):
    command = [sys.executable, str(ROOT / "scripts/synth.py"),
               "--filelist", str(filelist), "--out", str(out),
               "--mode", "opt", "--clock-period", str(args.clock_period),
               "--abc-driving-cell", args.abc_driving_cell,
               "--abc-load-ff", str(args.abc_load_ff)]
    for option, value in (("--appimage", args.appimage), ("--yosys", args.yosys),
                          ("--abc", args.abc), ("--sta", args.sta),
                          ("--asap7-lib", args.asap7_lib)):
        if value:
            command += [option, str(value)]
    return command


def extract_synth(report_path, log_path):
    report = read_json(report_path)
    area = report["area"]
    timing = report["timing"]
    return {"report": str(report_path), "log": str(log_path),
            "area_um2": area["area_um2"],
            "logic_area_um2": area.get("logic_area_um2"),
            "combinational_area_um2": area["combinational_area_um2"],
            "sequential_area_um2": area["sequential_area_um2"],
            "sram_area_um2": area["sram_area_um2"],
            "estimated_fmax_mhz": timing.get("estimated_fmax_mhz"),
            "minimum_period_ns": timing.get("minimum_period_ns"),
            "worst_setup_slack_ns": timing.get("worst_setup_slack_ns")}


def should_synthesize(mode, item):
    return mode == "all" or (mode == "marked" and item["synth"])


def tool_versions():
    versions = {"python": platform.python_version(), "system": platform.system(),
                "machine": platform.machine()}
    probes = {"verilator": ["verilator", "--version"], "yosys": ["yosys", "-V"],
              "sta": ["sta", "-version"], "git": ["git", "--version"]}
    for name, command in probes.items():
        if shutil.which(command[0]) is None:
            versions[name] = None
            continue
        try:
            versions[name] = subprocess.check_output(command, text=True,
                                                     stderr=subprocess.STDOUT).strip().splitlines()[0]
        except (OSError, subprocess.CalledProcessError):
            versions[name] = None
    try:
        versions["git_commit"] = subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True,
            stderr=subprocess.DEVNULL).strip()
        versions["git_dirty"] = bool(subprocess.check_output(
            ["git", "status", "--porcelain"], cwd=ROOT, text=True,
            stderr=subprocess.DEVNULL).strip())
    except (OSError, subprocess.CalledProcessError):
        versions["git_commit"] = None
        versions["git_dirty"] = None
    return versions


def require_tools(args, synth_mode):
    if not ((args.verilator and Path(args.verilator).is_file()) or shutil.which("verilator")):
        raise RuntimeError("verilator not found; configure the course container/AppImage or VERILATOR")
    if synth_mode != "none":
        for name, explicit in (("yosys", args.yosys), ("sta", args.sta)):
            if not ((explicit and Path(explicit).is_file()) or shutil.which(name)):
                raise RuntimeError(f"{name} not found; synthesis requires the course container/AppImage")


def delta_percent(value, base):
    if value is None or base in (None, 0):
        return None
    return 100.0 * (value / base - 1.0)


def format_delta(value):
    return "-" if value is None else f"{value:+.2f}%"


def format_number(value, digits=3):
    return "-" if value is None else f"{value:,.{digits}f}"


def write_summary(out, experiments, results, args, digest):
    ordered = []
    for item in experiments:
        result = results.get(item["name"])
        if result is not None:
            ordered.append(result)
    baseline = next((item for item in ordered if item["name"] == args.baseline), None)
    base_perf = (baseline.get("perf") or {}) if baseline else {}
    base_synth = (baseline.get("synth") or {}) if baseline else {}
    base_ipc = base_perf.get("ipc_geomean")
    base_area = base_synth.get("area_um2")
    base_freq = base_synth.get("estimated_fmax_mhz")
    rows = []
    for item in ordered:
        perf = item.get("perf") or {}
        synth = item.get("synth") or {}
        ipc = perf.get("ipc_geomean")
        area = synth.get("area_um2")
        freq = synth.get("estimated_fmax_mhz")
        rows.append({
            "name": item["name"], "group": item.get("group", ""),
            "description": item.get("description", ""),
            "status": item.get("status", ""),
            "overrides": item.get("overrides", {}),
            "ipc_geomean": ipc, "delta_ipc_percent": delta_percent(ipc, base_ipc),
            "total_cycles": perf.get("total_cycles"),
            "delta_cycles_percent": delta_percent(perf.get("total_cycles"), base_perf.get("total_cycles")),
            "area_um2": area, "delta_area_percent": delta_percent(area, base_area),
            "estimated_fmax_mhz": freq, "delta_fmax_percent": delta_percent(freq, base_freq),
            "benchmarks": perf.get("benchmarks", []),
            "synth": item.get("synth"),
            "error": item.get("error"),
        })
    summary = {"schema_version": 1, "matrix_sha256": digest,
               "baseline": baseline["name"] if baseline else None,
               "latency": args.latency, "max_cycles": args.max_cycles,
               "synth_mode": args.synth, "experiments": rows}
    write_json(Path(out) / "summary.json", summary)
    lines = ["# CPU ablation summary", "",
             f"- Matrix SHA-256: `{digest}`",
             f"- Latency: `{args.latency}` cycles",
             f"- Cycle limit: `{args.max_cycles}`",
             f"- Synthesis selection: `{args.synth}`",
             f"- Baseline: `{summary['baseline'] or 'none'}`",
             "",
             "| experiment | group | overrides | status | IPC geo | dIPC | cycles | dCycles | area um^2 | dArea | MHz | dMHz |",
             "| --- | --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
    for row in rows:
        overrides = ", ".join(f"{key}={value}" for key, value in row["overrides"].items()) or "default"
        lines.append(f"| {row['name']} | {row['group']} | {overrides} | {row['status']} | "
                     f"{format_number(row['ipc_geomean'], 6)} | {format_delta(row['delta_ipc_percent'])} | "
                     f"{format_number(row['total_cycles'], 0)} | {format_delta(row['delta_cycles_percent'])} | "
                     f"{format_number(row['area_um2'], 3)} | {format_delta(row['delta_area_percent'])} | "
                     f"{format_number(row['estimated_fmax_mhz'], 2)} | {format_delta(row['delta_fmax_percent'])} |")
    benchmark_names = [item["name"] for item in next(
        (row["benchmarks"] for row in rows if row["benchmarks"]), [])]
    if benchmark_names:
        lines += ["", "## Cycles per benchmark", "",
                  "| experiment | " + " | ".join(benchmark_names) + " |",
                  "| --- | " + " | ".join("---:" for _ in benchmark_names) + " |"]
        for row in rows:
            cycles = {item["name"]: item["cycles"] for item in row["benchmarks"]}
            lines.append(f"| {row['name']} | " + " | ".join(
                str(cycles.get(name, "-")) for name in benchmark_names) + " |")
    lines += ["", "## Notes", ""]
    if baseline is None:
        lines.append(f"- Baseline `{args.baseline}` was not run; deltas are omitted.")
    lines += ["- `overrides` lists only parameters changed from the `student_top` defaults.",
              "- `dIPC`, `dCycles`, `dArea`, and `dMHz` are relative to the baseline row.",
              "- Cycles include reset, cache fills, and exit drain, matching the official perf protocol.",
              "- Only configurations marked for synthesis are run through Yosys/OpenSTA by default.",
              "- Full machine-readable data is in `summary.json` and each experiment's `result.json`.",
              ""]
    (Path(out) / "summary.md").write_text("\n".join(lines))


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", type=Path,
                        default=Path("build/ablation") / datetime.now(timezone.utc).strftime("run-%Y%m%d-%H%M%S"))
    parser.add_argument("--matrix", type=Path, help="custom ablation matrix JSON")
    parser.add_argument("--only", action="append", default=[], metavar="NAME[,NAME...]",
                        help="run only the named experiments")
    parser.add_argument("--group", action="append", default=[], metavar="GROUP[,GROUP...]",
                        help="run only the named groups")
    parser.add_argument("--baseline", default="baseline", metavar="NAME",
                        help="baseline experiment name, auto-added to filtered runs (default: baseline)")
    parser.add_argument("--list", action="store_true", help="list the selected matrix and exit")
    parser.add_argument("--validate-only", action="store_true", help="validate the matrix and exit")
    parser.add_argument("--dry-run", action="store_true", help="print build/synthesis commands and exit")
    parser.add_argument("--resume", action="store_true", help="reuse successful results in an existing output directory")
    parser.add_argument("--overwrite", action="store_true", help="allow writing into an existing output directory")
    parser.add_argument("--keep-going", action="store_true", help="record a failed experiment and continue")
    parser.add_argument("--synth", choices=("none", "marked", "all"), default="marked",
                        help="synthesize no points, marked points, or every point (default: marked)")
    parser.add_argument("--testcases", type=Path, default=ROOT / "testcases")
    parser.add_argument("--latency", type=int, default=10)
    parser.add_argument("--max-cycles", type=int, default=100_000_000)
    parser.add_argument("--timeout", type=float, default=3600.0, help="seconds per simulated program")
    parser.add_argument("--jobs", type=int, default=4)
    parser.add_argument("--sim-threads", type=int, default=1)
    parser.add_argument("--correctness", action="store_true", help="run a small correctness smoke set per configuration")
    parser.add_argument("--correctness-case", action="append", default=[], metavar="NAME")
    parser.add_argument("--clock-period", type=float, default=2.0)
    parser.add_argument("--abc-driving-cell", default="BUFx2_ASAP7_75t_R")
    parser.add_argument("--abc-load-ff", type=float, default=1.0)
    parser.add_argument("--appimage", default=str(DEFAULT_APPIMAGE))
    parser.add_argument("--verilator")
    parser.add_argument("--yosys")
    parser.add_argument("--abc")
    parser.add_argument("--sta")
    parser.add_argument("--asap7-lib", type=Path)
    parser.add_argument("--cxx", default="g++")
    parser.add_argument("--make", default="make")
    parser.add_argument("--ar", default="ar")
    args = parser.parse_args()

    only = [name for item in args.only for name in item.split(",") if name]
    groups = [name for item in args.group for name in item.split(",") if name]
    try:
        matrix = load_matrix(args.matrix) if args.matrix else default_matrix()
        selected = select_experiments(matrix, only, groups)
        baseline_name = args.baseline.strip()
        if (not (args.list or args.validate_only) and baseline_name
                and not any(item["name"] == baseline_name for item in selected)):
            baseline = next((item for item in matrix if item["name"] == baseline_name), None)
            if baseline is not None:
                selected = [baseline, *selected]
        defaults = parse_defaults((ROOT / "verilog/student_top.sv").read_text())
        experiments = []
        for item in selected:
            prepared = dict(item)
            prepared["effective"] = effective_config(item["params"], defaults)
            validate_config(prepared["effective"])
            experiments.append(prepared)
    except (OSError, ValueError, json.JSONDecodeError) as error:
        parser.error(str(error))
    digest = matrix_digest(matrix)

    if args.list:
        for item in experiments:
            params = ", ".join(f"{key}={value}" for key, value in item["params"].items()) or "default"
            print(f"{item['name']:28s} {item['group']:10s} synth={str(item['synth']):5s} "
                  f"{params:48s} {item['description']}")
        return 0
    if args.validate_only:
        print(f"validated {len(experiments)} experiment(s); matrix sha256={digest}")
        return 0
    if args.max_cycles < 1 or args.latency < 1 or args.timeout <= 0 or args.jobs < 1 or args.sim_threads < 1:
        parser.error("cycle/latency/timeout/jobs/threads values must be positive")
    if args.synth != "none" and (args.clock_period <= 0 or args.abc_load_ff < 0):
        parser.error("clock period and ABC load must be nonnegative")

    out = args.out.expanduser().resolve()
    if args.dry_run:
        for item in experiments:
            print(f"[{item['name']}]")
            print("  " + shlex.join(str(part) for part in sim_command(args, out / item["name"] / "sim", item["params"])))
            if should_synthesize(args.synth, item):
                print("  " + shlex.join(str(part) for part in synth_command(
                    args, out / item["name"] / "synth-src/verilog/filelist.f", out / item["name"] / "synth")))
        return 0

    if out.exists() and any(out.iterdir()):
        if not (args.resume or args.overwrite):
            parser.error(f"output directory is not empty: {out}; use --resume or --overwrite")
        if args.resume and not (out / "run.json").is_file():
            parser.error(f"--resume requires {out / 'run.json'}")

    if args.resume:
        previous = read_json(out / "run.json")
        if previous.get("matrix_sha256") != digest and not args.overwrite:
            parser.error("matrix changed since the previous run; use --overwrite or a new output directory")

    enter_appimage(args.appimage)
    try:
        require_tools(args, args.synth)
        cases = perf_cases(args.testcases)
        if not cases:
            raise RuntimeError(f"no perf_* testcases in {args.testcases}")
        correctness = correctness_cases(args.testcases,
                                        args.correctness_case or list(DEFAULT_CORRECTNESS)) if args.correctness else []
    except (OSError, RuntimeError, ValueError) as error:
        parser.error(str(error))

    out.mkdir(parents=True, exist_ok=True)
    write_json(out / "matrix.json", {"schema_version": 1, "experiments": matrix})
    write_json(out / "run.json", {
        "schema_version": 1, "matrix_sha256": digest,
        "started_at": datetime.now(timezone.utc).isoformat(),
        "arguments": jsonable(vars(args)), "tools": tool_versions(),
        "perf_cases": [case.name for case in cases],
        "correctness_cases": [case.name for case in correctness],
        "selected": [item["name"] for item in experiments]})

    results = {}
    if args.resume:
        for item in experiments:
            result_path = out / item["name"] / "result.json"
            if result_path.is_file():
                result = read_json(result_path)
                if result.get("status") == "ok":
                    results[item["name"]] = result

    try:
        for item in experiments:
            name = item["name"]
            expdir = out / name
            existing = results.get(name)
            if existing is not None:
                needs_synth = should_synthesize(args.synth, item) and not existing.get("synth")
                if not needs_synth:
                    print(f"[skip] {name}", flush=True)
                    continue
                print(f"[synth] {name}", flush=True)
                try:
                    filelist = synth_source(expdir, item["params"])
                    log_path = expdir / "synth.log"
                    run_logged(synth_command(args, filelist, expdir / "synth"), log_path)
                    existing["synth"] = extract_synth(expdir / "synth/opt/report.json", log_path)
                    write_json(expdir / "result.json", existing)
                except (OSError, RuntimeError, ValueError, subprocess.CalledProcessError,
                        json.JSONDecodeError) as error:
                    existing["status"] = "failed"
                    existing["error"] = str(error)
                    write_json(expdir / "result.json", existing)
                    results[name] = existing
                    if not args.keep_going:
                        raise
                continue

            result = {"name": name, "group": item["group"], "description": item["description"],
                      "overrides": item["params"], "effective": item["effective"],
                      "status": "ok", "error": None, "perf": None, "synth": None,
                      "correctness": None}
            expdir.mkdir(parents=True, exist_ok=True)
            try:
                print(f"[build] {name}", flush=True)
                run_logged(sim_command(args, expdir / "sim", item["params"]), expdir / "build.log")
                sim = expdir / "sim/sim"
                build = read_json(expdir / "sim/build.json")
                result["build"] = {"parameters": build.get("parameters"),
                                   "source_sha256": build.get("source_sha256"),
                                   "log": str(expdir / "build.log")}
                print(f"[perf] {name}", flush=True)
                result["perf"] = run_perf(sim, cases, args.max_cycles, args.latency,
                                          args.timeout, expdir / "perf.log")
                result["perf"].update({"latency": args.latency, "max_cycles": args.max_cycles})
                if correctness:
                    print(f"[correctness] {name}", flush=True)
                    result["correctness"] = run_correctness(sim, correctness, args.max_cycles,
                                                            args.latency, args.timeout,
                                                            expdir / "correctness.log")
                    if result["correctness"]["failed"]:
                        result["status"] = "failed"
                        result["error"] = result["correctness"]["error"]
                if should_synthesize(args.synth, item):
                    print(f"[synth] {name}", flush=True)
                    filelist = synth_source(expdir, item["params"])
                    log_path = expdir / "synth.log"
                    run_logged(synth_command(args, filelist, expdir / "synth"), log_path)
                    result["synth"] = extract_synth(expdir / "synth/opt/report.json", log_path)
            except (OSError, RuntimeError, ValueError, subprocess.CalledProcessError,
                    subprocess.TimeoutExpired, json.JSONDecodeError) as error:
                result["status"] = "failed"
                result["error"] = str(error)
                print(f"[fail] {name}: {error}", file=sys.stderr, flush=True)
            results[name] = result
            write_json(expdir / "result.json", result)
            if result["status"] != "ok" and not args.keep_going:
                raise RuntimeError(f"{name} failed: {result['error']}")
    finally:
        write_summary(out, experiments, results, args, digest)

    failed = [name for name, result in results.items() if result.get("status") != "ok"]
    print(f"Results: {out / 'summary.md'}", flush=True)
    if failed:
        print(f"Failed experiments: {', '.join(failed)}", file=sys.stderr, flush=True)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
