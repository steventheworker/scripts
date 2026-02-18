#!/usr/bin/env python3
"""
ctx.py

Usage:
    python ctx.py                # walk current directory, output to ./<cwdname>.ctx
    python ctx.py dir1 dir2      # traverse dir1 and dir2, output ./dir1-dir2.ctx
    python ctx.py -o outdir dir1 # same but put the .ctx in 'outdir' directory

Behavior:
- If no paths are provided, the current directory is used.
- The output directory is chosen with -o/--outdir (defaults to current directory).
- The output filename is formed by joining the basenames of the provided paths with '-'.
  If no paths provided, uses the current working directory name.
- Traverses directories recursively. If a path is a file, it is included directly.
- For each included file, writes a header line: // <relative-path> then the file contents.
"""

import argparse
import os
import sys
from pathlib import Path

def gather_files(paths):
    """
    Given a list of Path objects (files or dirs), yield tuples (relative_path, full_path)
    where relative_path is relative to the path root provided (for readability in header).
    """
    for p in paths:
        if p.is_file():
            # header will be the filename relative to its parent directory
            yield (p.name, p.resolve())
        elif p.is_dir():
            # walk directory recursively
            for root, dirs, files in os.walk(p, followlinks=False):
                root_path = Path(root)
                for fname in files:
                    fpath = root_path / fname
                    # compute path relative to the provided root directory
                    rel = fpath.relative_to(p)
                    yield (str(rel), fpath.resolve())
        else:
            # ignore non-existent paths (warn user)
            print(f"Warning: path not found or not accessible: {p}", file=sys.stderr)

def make_output_name_from_args(paths):
    """
    For each provided path, derive a name token. If path is a directory -> basename(dir).
    If path is a file -> basename(parent dir) if available else basename(file w/o ext).
    Join tokens with '-' to produce the base filename (no extension).
    If no paths provided, use current directory name.
    """
    if not paths:
        return Path.cwd().name or "ctx"
    tokens = []
    for p in paths:
        if p.is_dir():
            name = p.name or "root"
        elif p.is_file():
            parent = p.parent
            if parent and parent.name:
                name = parent.name
            else:
                # fallback to filename without extension
                name = p.stem or p.name
        else:
            # non-existent -> use the path text's last component
            name = Path(p).name or "path"
        # sanitize name: remove spaces and problematic chars
        safe = "".join(ch if ch.isalnum() or ch in ("-", "_") else "-" for ch in name)
        tokens.append(safe)
    return "-".join(tokens) if tokens else (Path.cwd().name or "ctx")

def write_ctx(output_file: Path, files_iter):
    """
    Append each file to output_file with a header line.
    """
    # Open in text mode, utf-8, create/truncate
    with output_file.open("w", encoding="utf-8", errors="replace") as out:
        for rel, full in files_iter:
            try:
                out.write(f"// {rel}\n")
                with open(full, "r", encoding="utf-8", errors="replace") as fin:
                    # stream copy
                    for line in fin:
                        out.write(line)
                out.write("\n")  # separate files with an extra newline
            except Exception as e:
                print(f"Warning: couldn't read file {full}: {e}", file=sys.stderr)

def main(argv=None):
    argv = argv if argv is not None else sys.argv[1:]
    parser = argparse.ArgumentParser(description="Create a .ctx concatenation of files.")
    parser.add_argument("-o", "--outdir", default=".", help="Output directory (not filename). Default: current directory.")
    parser.add_argument("paths", nargs="*", help="Paths (files or directories) to include. Default: current directory if omitted.")
    args = parser.parse_args(argv)

    # Resolve output dir
    outdir = Path(args.outdir).expanduser().resolve()
    try:
        outdir.mkdir(parents=True, exist_ok=True)
    except Exception as e:
        print(f"Error: can't create or access output directory '{outdir}': {e}", file=sys.stderr)
        sys.exit(2)

    # Determine input paths
    if args.paths:
        path_objects = [Path(p).expanduser() for p in args.paths]
    else:
        path_objects = [Path.cwd()]

    # Build output filename base
    base_name = make_output_name_from_args(path_objects)
    output_file = outdir / f"{base_name}.ctx"

    # Gather files
    files_iter = list(gather_files(path_objects))
    if not files_iter:
        print("No files found to write. Exiting.", file=sys.stderr)
        sys.exit(1)

    # Write
    write_ctx(output_file, files_iter)
    print(f"Wrote {len(files_iter)} files to: {output_file}")

if __name__ == "__main__":
    main()

