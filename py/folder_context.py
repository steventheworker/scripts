#!/usr/bin/env python3
import argparse
import os
import subprocess
import sys
from pathlib import Path

EXCLUDE_FILENAMES = {".DS_Store", ".gitignore", ".env.dev", ".env.development", ".env.local", ".env.prod", ".env.production", "LICENSE.md", "pnpm-lock.yaml", ".npmignore", "mystrings.d.ts", "en-us.js", "IDEFindNavigatorScopes.plist", "IDEWorkspaceChecks.plist"}
EXCLUDE_DIRS = {".git", ".venv", "node_modules", "__pycache__", "Pods", ".idea", ".vscode", "Assets.xcassets"}
EXCLUDE_EXT = { ".env", ".png", ".jpg", ".jpeg", ".gif", ".bmp", ".webp", ".svg", ".tiff", ".ico", ".psd", ".ai", ".aep", ".lrcat", ".exr", ".fbx", ".obj", ".stl", ".dae", ".bvh", ".prefab", ".color", # images
    ".mp4", ".mov", ".avi", ".mkv", ".webm", ".flv", ".wmv", ".prproj", # video
    ".mp3", ".wav", ".flac", ".aac", ".ogg", ".m4a", # audio
    ".env", ".so", ".dll", ".exe", ".sqlite3", ".sqlite", ".iso", ".class", ".jar", ".xib", ".bin", ".zip", ".bundle", ".tar.gz", ".tar", ".gz", ".bz2", ".7z", ".rar", ".zst", ".app", ".scpt", ".docx", ".pptx", ".pdf", ".xlsm", ".unity", ".xcworkspacedata", ".xcuserstate", ".lock", ".pbxproj", ".xcbkptlist", ".wflow", ".bttpreset", ".manifest.json", ".module.scss.ts", ".module.scss", # documents / binaries
}

def is_binary_file(path: Path, chunk_size: int = 8192) -> bool:
    """
    Heuristic: if file contains null bytes in first chunk, treat as binary.
    """
    try:
        with open(path, "rb") as f:
            chunk = f.read(chunk_size)
            if b"\0" in chunk:
                return True
    except Exception:
        return True  # unreadable = treat as binary
    return False

def is_inside_git_worktree(start_dir: Path) -> bool:
    try:
        r = subprocess.run(
            ["git", "rev-parse", "--is-inside-work-tree"],
            cwd=str(start_dir),
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            check=True,
        )
        return r.stdout.strip() == "true"
    except Exception:
        return False

def git_toplevel(start_dir: Path) -> Path | None:
    try:
        r = subprocess.run(
            ["git", "rev-parse", "--show-toplevel"],
            cwd=str(start_dir),
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            check=True,
        )
        return Path(r.stdout.strip())
    except Exception:
        return None

def gather_files(paths: list[Path]):
    """
    Yield tuples (header_rel, fullpath) for candidate regular files.
    Directory walk is recursive and prunes EXCLUDE_DIRS.
    """
    for p in paths:
        if p.is_file():
            yield (p.name, p.resolve())
        elif p.is_dir():
            for root, dirs, files in os.walk(p, followlinks=False):
                # prune excluded dirs in-place
                dirs[:] = [d for d in dirs if d not in EXCLUDE_DIRS]

                root_path = Path(root)
                for fname in files:
                    if fname in EXCLUDE_FILENAMES:
                        continue

                    fpath = root_path / fname

                    if not fpath.is_file():
                        continue

                    # extension filter
                    if "".join(fpath.suffixes).lower() in EXCLUDE_EXT:
                        continue

                    # binary detection (catches Unix executables with no extension)
                    if is_binary_file(fpath):
                        continue

                    rel = fpath.relative_to(p)
                    yield (str(rel), fpath.resolve())
        else:
            print(f"Warning: path not found or not accessible: {p}", file=sys.stderr)

def make_output_name_from_args(paths: list[Path]) -> str:
    if not paths:
        return Path.cwd().name or "ctx"

    tokens = []
    for p in paths:
        if p.is_dir():
            name = p.name or "root"
        elif p.is_file():
            name = p.parent.name or (p.stem or p.name)
        else:
            name = Path(p).name or "path"

        safe = "".join(ch if ch.isalnum() or ch in ("-", "_") else "-" for ch in name)
        tokens.append(safe)

    return "-".join(tokens) if tokens else (Path.cwd().name or "ctx")

def filter_git_ignored(files: list[Path], cwd_for_git: Path, verbose: bool = False) -> list[Path]:
    """
    Return only the files that are NOT ignored by git, when run inside a worktree.
    Uses `git check-ignore -z --stdin` for robust parsing.
    If verbose=True, uses `-v` too, but still parses via -z.
    """
    if not files:
        return files

    # Prepare NUL-separated list of paths relative to cwd_for_git (usually repo root).
    rels = []
    for f in files:
        try:
            rels.append(f.relative_to(cwd_for_git).as_posix())
        except ValueError:
            # file not under this repo root; keep it (cannot be ignored by this repo)
            rels.append(None)

    candidates = [r for r in rels if r is not None]
    if not candidates:
        return files

    cmd = ["git", "check-ignore", "-z", "--stdin"]
    if verbose:
        cmd.insert(2, "-v")  # git check-ignore -v -z --stdin

    input_data = ("\0".join(candidates) + "\0").encode("utf-8", errors="surrogateescape")

    try:
        proc = subprocess.run(
            cmd,
            cwd=str(cwd_for_git),
            input=input_data,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            check=False,  # exit 0 if any ignored, 1 if none ignored
        )
    except FileNotFoundError:
        return files  # git not available

    out = proc.stdout
    if not out:
        return files  # none ignored

    # Parse NUL-separated output.
    # Without -v: output is a list of ignored paths.
    # With -v: output is triplets: <source>\0<lineno>\0<path>\0 repeated.
    ignored = set()
    parts = out.split(b"\0")
    if parts and parts[-1] == b"":
        parts.pop()

    if verbose:
        # Triplets: source, lineno, path
        for i in range(2, len(parts), 3):
            ignored.add(parts[i].decode("utf-8", errors="surrogateescape"))
    else:
        for p in parts:
            ignored.add(p.decode("utf-8", errors="surrogateescape"))

    # Keep only non-ignored (and keep any files outside repo root)
    kept = []
    for f, rel in zip(files, rels):
        if rel is None:
            kept.append(f)
        elif rel not in ignored:
            kept.append(f)
    return kept

def write_ctx(output_file: Path, header_and_paths: list[tuple[str, Path]]):
    with output_file.open("w", encoding="utf-8", errors="replace") as out:
        for header_rel, full in header_and_paths:
            try:
                out.write(f"// {header_rel}\n")
                with open(full, "r", encoding="utf-8", errors="replace") as fin:
                    for line in fin:
                        out.write(line)
                out.write("\n")
            except Exception as e:
                print(f"Warning: couldn't read file {full}: {e}", file=sys.stderr)

def main(argv=None):
    argv = argv if argv is not None else sys.argv[1:]
    parser = argparse.ArgumentParser(description="Create a .ctx concatenation of files.")
    parser.add_argument("-o", "--outdir", default=".", help="Output directory (not filename). Default: current directory.")
    parser.add_argument("--git-ignore", action="store_true", default=True,
                        help="Filter out git-ignored files when in a git repo (default: on).")
    parser.add_argument("--no-git-ignore", action="store_false", dest="git_ignore",
                        help="Do not filter out git-ignored files.")
    parser.add_argument("--git-ignore-verbose", action="store_true",
                        help="Use `git check-ignore -v` (still robustly parsed with -z).")
    parser.add_argument("paths", nargs="*", help="Paths (files or directories). Default: current directory if omitted.")
    args = parser.parse_args(argv)

    outdir = Path(args.outdir).expanduser().resolve()
    try:
        outdir.mkdir(parents=True, exist_ok=True)
    except Exception as e:
        print(f"Error: can't create or access output directory '{outdir}': {e}", file=sys.stderr)
        sys.exit(2)

    path_objects = [Path(p).expanduser() for p in args.paths] if args.paths else [Path.cwd()]

    base_name = make_output_name_from_args(path_objects)
    output_file = outdir / f"{base_name}.ctx"

    # Gather candidates (already prunes .git/.venv/node_modules)
    gathered = list(gather_files(path_objects))
    if not gathered:
        print("No files found to write. Exiting.", file=sys.stderr)
        sys.exit(1)

    # Optional git-ignore filtering
    if args.git_ignore:
        # Choose a representative directory to test git-ness: first dir path, else file parent, else cwd.
        probe = None
        for p in path_objects:
            if p.is_dir():
                probe = p
                break
        if probe is None:
            probe = (path_objects[0].parent if path_objects and path_objects[0].exists() else Path.cwd())

        if is_inside_git_worktree(probe):
            top = git_toplevel(probe) or probe
            # Filter only by paths; keep headers aligned by filtering the (header, path) pairs
            full_paths = [fp for _, fp in gathered]
            kept_paths = set(filter_git_ignored(full_paths, cwd_for_git=top, verbose=args.git_ignore_verbose))
            gathered = [(h, fp) for (h, fp) in gathered if fp in kept_paths]

    if not gathered:
        print("All files were filtered out (excluded dirs / gitignored). Nothing to write.", file=sys.stderr)
        sys.exit(1)

    write_ctx(output_file, gathered)
    print(f"Wrote {len(gathered)} files to: {output_file}")

if __name__ == "__main__":
    main()
