"""Regression coverage for copied RTL trees and compiler dependency records."""
import hashlib
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
from source_deps import identities, read_dependencies, source_name, verilator_includes
from synth import quote, run_yosys


class DependencyTests(unittest.TestCase):
    def test_make_escaping_continuations_and_duplicates(self):
        with TemporaryDirectory() as work:
            root = Path(work).resolve()
            paths = [root / name for name in ("body with space.svh", "price$.vh", "hash#.sv")]
            for path in paths:
                path.touch()
            depfile = root / "inputs.d"
            depfile.write_text("out: body\\ with\\ space.svh \\\n price$$.vh hash\\#.sv body\\ with\\ space.svh\nphony:\n")
            self.assertEqual(read_dependencies(depfile, root), paths)

    def test_missing_physical_input_is_not_silently_dropped(self):
        with TemporaryDirectory() as work:
            root = Path(work)
            depfile = root / "inputs.d"
            depfile.write_text("out: logical.sv missing.svh\n")
            with self.assertRaisesRegex(ValueError, "missing.svh"):
                read_dependencies(depfile, root, {"logical.sv"})
            depfile.write_text("out: logical.sv\n")
            self.assertEqual(read_dependencies(depfile, root, {"logical.sv"}), [])

    def test_hashes_follow_selected_files_including_external_paths(self):
        with TemporaryDirectory() as work:
            root = Path(work).resolve()
            source = root / "selected.svh"
            unrelated = root / "unused.svh"
            source.write_text("first")
            unrelated.write_text("other")
            before = identities([source, source])
            self.assertEqual(len(before), 1)
            unrelated.write_text("changed")
            self.assertEqual(identities([source]), before)
            source.write_text("second")
            self.assertNotEqual(identities([source]), before)
            self.assertEqual(source_name(source, ROOT), str(source))
            self.assertEqual(source_name(source, root), "selected.svh")


class CompilerDependenciesTests(unittest.TestCase):
    def fixture(self, root):
        snapshot = root / "snapshot"
        (snapshot / "core").mkdir(parents=True)
        (root / "core").mkdir()
        # A tempting same-name file in the caller's directory must never win.
        (root / "core/body.svh").write_text("assign good = 0;\n")
        source = snapshot / "cpu_core.sv"
        source.write_text('`line 3 "cpu_core.sv" 0\nmodule student_top(output wire good);\n'
                          '`include "core/body.svh"\nendmodule\n')
        header = snapshot / "core/body.svh"
        header.write_text('`line 10 "cpu_core.sv" 0\n`include "core/nested.svh"\n'
                          '`ifdef SYNTHESIS\n`include "core/synth.svh"\n`endif\n')
        nested = snapshot / "core/nested.svh"
        nested.write_text("assign good = 1;\n")
        synth = snapshot / "core/synth.svh"
        synth.write_text("localparam integer SYNTH_MARKER = 7;\n")
        (snapshot / "core/unused.svh").write_text("// not an input\n")
        return source, header, nested, synth

    @unittest.skipUnless(shutil.which("verilator"), "Verilator is not installed")
    def test_verilator_records_only_selected_nested_headers(self):
        with TemporaryDirectory() as work:
            root = Path(work).resolve()
            source, header, nested, synth = self.fixture(root)
            for synthesis in (False, True):
                with TemporaryDirectory(dir=root) as compile_dir:
                    output = root / ("synthesis" if synthesis else "simulation")
                    command = ["verilator", "--cc", "--MMD", "--top-module", "student_top",
                               "--Mdir", str(output), "-Wno-fatal",
                               *(["-DSYNTHESIS"] if synthesis else ["-USYNTHESIS"]),
                               *verilator_includes([source]), str(source)]
                    subprocess.run(command, cwd=compile_dir, check=True, capture_output=True)
                    dependencies = read_dependencies(output / "Vstudent_top__ver.d", Path(compile_dir),
                                                     {"cpu_core.sv"})
                    selected = {p for p in dependencies if p.is_relative_to(root)}
                    self.assertEqual(selected, {source, header, nested, *([synth] if synthesis else [])})
                    self.assertEqual(next(i["sha256"] for i in identities(dependencies)
                                          if i["path"] == str(header)),
                                     hashlib.sha256(header.read_bytes()).hexdigest())
                    preprocessed = subprocess.check_output(["verilator", "-E", "-P",
                                                            *verilator_includes([source]), str(source)],
                                                           cwd=compile_dir, text=True)
                    self.assertIn("assign good = 1;", preprocessed)
                    self.assertNotIn("assign good = 0;", preprocessed)

    @unittest.skipUnless(shutil.which("yosys"), "Yosys is not installed")
    def test_yosys_dependencies_use_physical_paths_despite_line_mapping(self):
        with TemporaryDirectory() as work:
            root = Path(work).resolve()
            source, header, nested, synth = self.fixture(root)
            dependencies = run_yosys("yosys", root, "elaborate", [
                "read_verilog -sv -D SYNTHESIS -I" + str(source.parent) + " " + quote(source),
                "write_json " + quote(root / "design.json"),
            ], record_inputs=True)
            self.assertEqual(set(dependencies), {source, header, nested, synth})


if __name__ == "__main__":
    unittest.main()
