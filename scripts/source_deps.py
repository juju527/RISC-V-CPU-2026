"""Include search paths and actual compiler dependencies for RTL builds.

Call compilers in an empty working directory: both Verilator and Yosys search
the working directory before -I, which otherwise lets another checkout shadow
the selected sources. Include names are relative to a listed source directory.
"""
import hashlib
import re


def include_dirs(sources):
    return list(dict.fromkeys(path.resolve().parent for path in sources))


def verilator_includes(sources):
    return ["-I" + str(path) for path in include_dirs(sources)]


def read_dependencies(depfile, cwd, logical_names=()):
    """Read compiler-generated Make rules, including escaped spaces/continuations.

    Verilator also emits `line aliases as dependencies. Only explicitly named,
    missing logical files may be omitted; a missing physical input is an error.
    """
    paths = []
    rules = 0
    for line in depfile.read_text().replace("\\\n", " ").splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        separator = re.search(r"(?<!\\):(?:\s|$)", line)
        if separator is None:
            raise ValueError(f"invalid dependency rule in {depfile}: {line}")
        rules += 1
        for token in re.findall(r"(?:\\.|[^\s])+", line[separator.end():]):
            name = re.sub(r"\\(.)", r"\1", token).replace("$$", "$")
            path = (cwd / name).resolve()
            if not path.is_file():
                if name in logical_names:
                    continue
                raise ValueError(f"missing compiler dependency in {depfile}: {name}")
            paths.append(path)
    if not rules:
        raise ValueError(f"empty dependency file: {depfile}")
    return list(dict.fromkeys(paths))


def identities(paths):
    return [{"path": str(path), "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
            for path in dict.fromkeys(paths)]


def source_name(path, root):
    """Keep workspace manifests readable while supporting external file lists."""
    return str(path.relative_to(root) if path.is_relative_to(root) else path)
