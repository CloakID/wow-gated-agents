#!/usr/bin/env bash
# WoW v2 per-repo installer. Idempotent — re-run to upgrade.
#
#   install.sh <target-repo>        install or upgrade
#   install.sh --check <target>     report drift, change nothing; when the
#                                   engine differs, preview which sweep gates
#                                   change verdict under the package engine
#   install.sh --force-package ...  overwrite/delete package-owned files that
#                                   were modified locally since install (a
#                                   plain install REFUSES and lists them)
#   install.sh --source <dir> ...   canonical package to install from
#                                   (defaults to the repo holding this script)
#
# Prerequisites in the TARGET's environment (also listed in INSTALL.md):
#   bash 3.2+   this script, gates.sh and the negative tests
#   git 2.5+    worktrees and --git-common-dir, so hooks reach every worktree
#   python3     gates.py is the engine gates.sh delegates to
#   node 18+    OPTIONAL — status.mjs only. No node means no derived status;
#               enforcement is unaffected.
#
# Writes only repo-scoped things: the WoW section of CLAUDE.md between its
# markers, docs/process/, scripts/wow/ (engine + tests + GATES-SPEC.md +
# permissions policy + a wow.config.json created once), .claude/commands/wow-*.md,
# and the two git hooks. Everything else in the target is left alone, and an
# existing commit-msg/pre-commit hook is preserved and chained, never destroyed.
#
# Hooks go to the directory git actually reads: core.hooksPath when the repo sets
# one, otherwise the COMMON git dir, so every worktree inherits them.
set -uo pipefail

SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE="$SELF"   # canonical package = the repo holding this script
CHECK=0
TARGET=""

FORCE_SECTION=0
FORCE_PACKAGE=0
ENGINE_DRIFT=0
while [ $# -gt 0 ]; do
  case "$1" in
    --check)  CHECK=1; shift ;;
    --source) SOURCE="$(cd "$2" && pwd)"; shift 2 ;;
    --force-section) FORCE_SECTION=1; shift ;;   # DEV-R9-01: overwrite a locally-edited CLAUDE.md section
    --force-package) FORCE_PACKAGE=1; shift ;;   # engine/F-136: overwrite locally-modified package files
    -h|--help) sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) TARGET="$1"; shift ;;
  esac
done
[ -z "$TARGET" ] && { echo "usage: install.sh [--check] [--force-section] [--force-package] [--source <dir>] <target-repo>" >&2; exit 2; }
TARGET="$(cd "$TARGET" 2>/dev/null && pwd)" || { echo "no such target" >&2; exit 2; }
git -C "$TARGET" rev-parse --git-dir >/dev/null 2>&1 || { echo "target is not a git repo" >&2; exit 2; }

command -v python3 >/dev/null 2>&1 || {
  echo "  MISSING prerequisite: python3 — the engine, and the manifest this installer reads" >&2
  echo "install aborted: install the prerequisites above" >&2; exit 3; }

# ------------------------------------------------------- the install manifest
# What a complete installation is lives in formats.json, like every other format
# in this package. install.sh is its third consumer (gates.sh and status.mjs are
# the others); a private copy here would be one more place to drift.
FORMATS="$SOURCE/scripts/wow/formats.json"
[ -f "$FORMATS" ] || { echo "no formats.json at $FORMATS — is --source a WoW package?" >&2; exit 2; }

# prodsim/F-78 + F-81 (v0.7.4): macOS's stock /bin/bash is 3.2 forever, and
# 3.2 cannot parse a heredoc opened INSIDE command substitution — the parser
# desynchronised on an apostrophe in a Python comment and blamed an innocent
# line 225 lines away. INSTALL.md promises 3.2, so the promise is honored:
# every python-in-$() block is written to a temp file first (a plain heredoc,
# which 3.2 parses fine) and executed by path. A comment's punctuation is no
# longer load-bearing.
PYTMP="$(mktemp)"
trap 'rm -f "$PYTMP"' EXIT
cat > "$PYTMP" <<'MANIFEST_PY'
import json, shlex, sys
D = json.load(open(sys.argv[1]))
I = D["install"]
q = lambda xs: " ".join(shlex.quote(str(x)) for x in xs)
print("WOW_VERSION=%s" % shlex.quote(D["version"]))
# DEV-R9-02: the registry's row schema, so install can seed an empty-but-valid
# docs/GAPS.md instead of letting the first /wow-spec dead-end on GATE-12.
print("GAP_FILE=%s"   % shlex.quote(D["gap_row"]["file"]))
print("GAP_HEADER=%s" % shlex.quote("| " + " | ".join(D["gap_row"]["columns"]) + " |"))
print("GAP_SEP=%s"    % shlex.quote("|" + "|".join("---" for _ in D["gap_row"]["columns"]) + "|"))
print("ENGINE_FILES=(%s)" % q(I["engine_files"]))
print("SEED_FILES=(%s)"   % q(I.get("seed_files", [])))
print("ENGINE_DIRS=(%s)"  % q(I["engine_dirs"]))
print("CONFIG_FILE=%s"    % shlex.quote(I["config_file"]))
print("DIGEST_MANIFEST=%s" % shlex.quote(I.get("digest_manifest", "")))
print("HOOK_NAMES=(%s)"   % q(I["hooks"]))
print("HOOK_MARKER=%s"    % shlex.quote(I["hook_marker"]))
print("HOOK_KEEP=%s"      % shlex.quote(I["preserved_hook_suffix"]))
# DEV-R11-02 (v0.7.4): the hook BODY has one home — install.hook_template —
# rendered here for install.sh and by `gates.sh hooks --install` for self-heal.
for hname in I["hooks"]:
    body = I["hook_template"].replace("{marker}", I["hook_marker"]) \
        .replace("{keep}", I["preserved_hook_suffix"]) \
        .replace("{gate_lines}", "\n".join(I["hook_gate_lines"][hname]))
    print("HOOK_BODY_%s=%s" % (hname.replace("-", "_"), shlex.quote(body)))
c = I["claude_md"]
print("CLAUDE_FILE=%s"    % shlex.quote(c["file"]))
print("START=%s"          % shlex.quote(c["start_marker"]))
print("END=%s"            % shlex.quote(c["end_marker"]))
print("SECTION_FILE=%s"   % shlex.quote(c["section_source"]))
print("SECTION_HEAD=%s"   % shlex.quote(c["section_start_heading"]))
print("COMMANDS_DIR=%s"   % shlex.quote(I["commands_dir"]))
print("COMMAND_STUBS=(%s)" % q("%s:%s" % kv for kv in I["command_stubs"].items()))
print("REQ_TOOLS=(%s)"    % q("%s:%s" % kv for kv in I["prerequisites"]["required"].items()))
print("OPT_TOOLS=(%s)"    % q("%s:%s" % kv for kv in I["prerequisites"]["optional"].items()))
MANIFEST_PY
eval "$(python3 "$PYTMP" "$FORMATS")" || true
[ -n "${ENGINE_FILES+set}" ] || { echo "could not read the install manifest from formats.json" >&2; exit 2; }

DRIFT=0
say() { echo "  $*"; }
drift() { say "$*"; DRIFT=1; }

# ---------------------------------------------------------------- prerequisites
missing_prereq=0
need() { # need <command> <why>
  command -v "$1" >/dev/null 2>&1 && return 0
  echo "  MISSING prerequisite: $1 — $2" >&2; missing_prereq=1
}
for spec in ${REQ_TOOLS[@]+"${REQ_TOOLS[@]}"}; do
  need "${spec%%:*}" "required by the package (minimum version ${spec##*:})"
done
for spec in ${OPT_TOOLS[@]+"${OPT_TOOLS[@]}"}; do
  t="${spec%%:*}"
  command -v "$t" >/dev/null 2>&1 || \
    echo "  note: optional tool $t (${spec##*:}+) not found — status.mjs will not run; gates are unaffected." >&2
done
git_ver="$(git --version 2>/dev/null | awk '{print $3}')"
case "$git_ver" in
  1.*|2.[0-4].*) echo "  git $git_ver is older than 2.5 — worktree hook inheritance needs 2.5+" >&2 ;;
esac
[ "$missing_prereq" -eq 1 ] && { echo "install aborted: install the prerequisites above" >&2; exit 3; }

# ------------------------------------------- blocks-install (OBL-PKG-11, §12)
# Before writing anything: an open blocks-install obligation in the PACKAGE's
# own registry refuses install/upgrade into any scope-matched target. The
# package blocks its own distribution while it would do harm. Rows carry
# scope: (repo names or *); an unrecognized effect already failed gate-12's
# validation — here we only honor the closed enum.
cat > "$PYTMP" <<'PY'
import json, os, re, sys
src, target = sys.argv[1], sys.argv[2]
try:
    F = json.load(open(os.path.join(src, "scripts", "wow", "formats.json")))
    gr = F.get("gap_row")
    if gr is None:
        # pre-0.6 source: the schema predates the registry — not a registry
        # error, and the completeness check downstream refuses old sources in
        # its own honest words (frisbii installer-consult finding, v0.6.4).
        raise SystemExit(0)
    p = os.path.join(src, gr["file"])
    if not os.path.isfile(p):
        print("CONSULT-ERROR no %s in the package — absence of the registry is not "
              "absence of obligations (packages >= 0.6 ship one; an empty table is valid)"
              % gr["file"])
        raise SystemExit(0)
    for ln in open(p, encoding="utf-8"):
        if not re.match(gr["row_start"], ln):
            continue
        cells = [c.strip() for c in ln.strip().strip("|").split("|")]
        if len(cells) < len(gr["columns"]):
            # verifier F3: a registry the schema cannot read must refuse, not skip
            print("CONSULT-ERROR row %r has %d cells, schema needs %d"
                  % (cells[0] if cells else "?", len(cells), len(gr["columns"])))
            raise SystemExit(0)
        row = dict(zip(gr["columns"], cells))
        if re.match(gr["discharged_id"], row["id"]):
            continue
        m = re.match(gr["effect_cell"], row["effect"])
        if not m:
            print("CONSULT-ERROR row %s: effect outside the closed vocabulary: %r"
                  % (row["id"], row["effect"][:40]))
            raise SystemExit(0)
        if m.group(1) != "blocks-install":
            continue
        sm = re.search(gr["scope_parse"], row["effect"])
        scope = sm.group(1) if sm else "*"
        if scope == "*" or target in [x.strip() for x in scope.split(",")]:
            print(row["id"])
            raise SystemExit(0)
except SystemExit:
    raise
except Exception as e:
    # review FR-5: a consult that dies silently is a guard that is never
    # allowed to fire — "never silently non-blocking" (pilot N3). Fail CLOSED.
    print("CONSULT-ERROR %s" % e)
PY
BLOCKED_ROW="$(python3 "$PYTMP" "$SOURCE" "$(basename "$TARGET")")"
if [ -n "$BLOCKED_ROW" ]; then
  case "$BLOCKED_ROW" in
    CONSULT-ERROR*)
      MSG="could not evaluate the package registry ($BLOCKED_ROW) — refusing rather than guessing" ;;
    *)
      MSG="open blocks-install obligation $BLOCKED_ROW in the package registry" ;;
  esac
  if [ "$CHECK" = "1" ]; then
    say "NOTE: a plain install would be REFUSED — $MSG"
  else
    echo "REFUSED: $MSG" >&2
    echo "         (docs/GAPS.md in the source). Discharge it, narrow its scope, or fix the registry." >&2
    exit 4
  fi
fi

# ------------------------------------------------------------------- file copy
copy() { copy_as "$1" "$1"; }

# Package self-integrity (review PR-1): every playbook a command stub points at,
# and the CLAUDE.md section source, must exist in the package BEFORE we write a
# single file — a dir-copy of docs/process/ cannot notice an absent member.
MISSING_SRC=""
for stub_target in $(python3 -c "import json;I=json.load(open('$SOURCE/scripts/wow/formats.json'))['install'];print(' '.join(sorted(set(I['command_stubs'].values()))))" 2>/dev/null); do
  [ -f "$SOURCE/docs/process/$stub_target.md" ] || MISSING_SRC="$MISSING_SRC docs/process/$stub_target.md"
done
SECTION_SRC="$(python3 -c "import json;print(json.load(open('$SOURCE/scripts/wow/formats.json'))['install']['claude_md']['section_source'])" 2>/dev/null)"
[ -n "$SECTION_SRC" ] && [ ! -f "$SOURCE/$SECTION_SRC" ] && MISSING_SRC="$MISSING_SRC $SECTION_SRC"
for ef in "${ENGINE_FILES[@]}"; do
  case "$ef" in
    */GATES-SPEC.md) src_rel="$(basename "$ef")" ;;   # root-sourced, installs under scripts/wow/
    *)               src_rel="$ef" ;;
  esac
  # the package repo installing onto itself sources some files from their target path
  [ -e "$SOURCE/$src_rel" ] || [ -e "$SOURCE/$ef" ] || MISSING_SRC="$MISSING_SRC $ef"
done
for sf in ${SEED_FILES[@]+"${SEED_FILES[@]}"}; do
  [ -e "$SOURCE/$sf" ] || MISSING_SRC="$MISSING_SRC $sf"
done
# verifier F1: the refusal must happen BEFORE we write a single file — the old
# placement announced exit 5 after the copy loop, the CLAUDE.md rewrite, the
# stubs and both hooks had already landed in the target.
if [ -n "$MISSING_SRC" ] && [ "$CHECK" != "1" ]; then
  echo "REFUSED before writing anything: the package itself is missing:$MISSING_SRC" >&2
  echo "an incomplete framework must not install (review PR-1 / verifier F1)" >&2
  exit 5
fi

copy_as() { # copy_as <source-relative> <target-relative>
  local rel="$2"
  local src="$SOURCE/$1"
  local dst="$TARGET/$2"
  # review PR-1: a missing PACKAGE source silently skipped here shipped a repo
  # with dangling command stubs and no router, and --check called it clean.
  # A package that cannot supply its own manifest refuses to install.
  [ -e "$src" ] || { MISSING_SRC="$MISSING_SRC $1"; drift "MISSING-IN-PACKAGE $1"; return 0; }
  # Installing a repo onto itself is a legitimate no-op (it is how the package
  # repo re-runs its own installer), not an error.
  if [ "$src" -ef "$dst" ]; then say "ok       $rel (source is target)"; return 0; fi
  if [ "$CHECK" -eq 1 ]; then
    if [ ! -e "$dst" ]; then drift "MISSING  $rel"; ENGINE_DRIFT=1
    elif ! diff -rq "$src" "$dst" >/dev/null 2>&1; then drift "DRIFTED  $rel"; ENGINE_DRIFT=1
    else say "ok       $rel"; fi
    [ -d "$src" ] && check_extra "$1" "$2"
  else
    if [ -d "$src" ]; then
      # cp -R src dst nests src INSIDE dst when dst already exists. Copy the
      # contents instead, or a re-run produces scripts/wow/tests/tests.
      mkdir -p "$dst"; cp -R "$src/." "$dst/"
      prune "$1" "$2"
    else
      mkdir -p "$(dirname "$dst")"; cp "$src" "$dst"
    fi
    say "wrote    $rel"
  fi
}

# A package that drops a file must not leave it behind in every repo that ever
# installed it: "installed == canonical" is what --check claims to verify.
prune() { # prune <source-relative-dir> <target-relative-dir>
  local sd="$SOURCE/$1" td="$TARGET/$2" f rel
  [ -d "$td" ] || return 0
  while IFS= read -r f; do
    rel="${f#$td/}"
    [ -e "$sd/$rel" ] || { rm -f "$f"; say "removed  $2/$rel (no longer in the package)"; }
  done < <(find "$td" -type f 2>/dev/null)
}

check_extra() { # check_extra <source-relative-dir> <target-relative-dir>
  local sd="$SOURCE/$1" td="$TARGET/$2" f rel
  [ -d "$td" ] || return 0
  while IFS= read -r f; do
    rel="${f#$td/}"
    [ -e "$sd/$rel" ] || drift "EXTRA    $2/$rel (not in the package)"
  done < <(find "$td" -type f 2>/dev/null)
}

echo "WoW v2 $( [ "$CHECK" -eq 1 ] && echo check || echo install ): $SOURCE -> $TARGET"

# 0. drift refusal (engine/F-136, OBL-PKG-12) — BEFORE the first write. The
# installer overwrote a package-owned file a consumer had edited (a PO-approved
# playbook change, filed upstream) with the one line "wrote docs/process", and
# deleted consumer files under package directories with "removed". The digest
# manifest written at the previous install says what THAT install wrote: a file
# whose content differs from its recorded digest AND from what this install
# would write is a local modification, and a tracked file in a package
# directory that neither the manifest nor the package knows is a local file.
# Both are listed; a plain install refuses; --force-package goes ahead.
LOCAL_MODS=""
# PO ruling 2026-12-04 (A17 walked): the same refusal on a FIRST install. With
# no manifest and no engine in the target, a file that already stands in a
# package directory is the project's own — a brownfield repo with its own
# docs/process/ lost those files to the prune (an untracked one for good) with
# one "removed" line. Listed and refused like a local modification.
FIRST_INSTALL=0
[ -n "$DIGEST_MANIFEST" ] && ! [ -f "$TARGET/$DIGEST_MANIFEST" ] && ! [ -f "$TARGET/scripts/wow/gates.py" ] && FIRST_INSTALL=1
if [ -n "$DIGEST_MANIFEST" ] && ! [ "$SOURCE" -ef "$TARGET" ] && { [ -f "$TARGET/$DIGEST_MANIFEST" ] || [ "$FIRST_INSTALL" -eq 1 ]; }; then
  cat > "$PYTMP" <<'PY'
import hashlib, json, os, subprocess, sys
target, man, src = sys.argv[1:4]
first = len(sys.argv) > 4 and sys.argv[4] == "1"
try:
    rec = {} if first else (json.load(open(os.path.join(target, man))).get("digests") or {})
    I = json.load(open(os.path.join(src, "scripts", "wow", "formats.json")))["install"]
except Exception as e:
    print("UNREADABLE %s (%s)" % (man, e)); raise SystemExit(0)
sha = lambda p: hashlib.sha256(open(p, "rb").read()).hexdigest()
def src_of(rel):
    # GATES-SPEC.md is root-sourced and installs under scripts/wow/
    if rel in I["engine_files"] and rel.endswith("/GATES-SPEC.md"):
        cand = os.path.join(src, os.path.basename(rel))
        if os.path.isfile(cand):
            return cand
    return os.path.join(src, rel)
for rel in sorted(rec):
    p = os.path.join(target, rel)
    if not os.path.isfile(p):
        continue                      # deleted locally: the install restores it, nothing is lost
    cur = sha(p)
    if cur == rec[rel]:
        continue                      # as installed: a plain upgrade
    sp = src_of(rel)
    if os.path.isfile(sp):
        if sha(sp) != cur:
            print("M %s" % rel)       # differs from the recorded AND the incoming version
    else:
        print("D %s" % rel)           # modified here, dropped by the package: would be deleted
try:
    tracked = subprocess.check_output(["git", "-C", target, "ls-files", "--"] + list(I["engine_dirs"]),
                                      stderr=subprocess.DEVNULL).decode().split("\n")
except Exception:
    tracked = []
for rel in sorted(t for t in tracked if t):
    if rel in rec or os.path.isfile(os.path.join(src, rel)) or not os.path.isfile(os.path.join(target, rel)):
        continue
    print("X %s" % rel)               # a tracked local file in a package directory: prune would delete it
if first:
    # every file already standing where the package writes: tracked, untracked
    # or git-ignored (ADV-R20-02: nothing there can be the package's before a
    # first install, and an ignored file is as unrecoverable as an untracked one)
    found = [rel for rel in I["engine_files"] if os.path.isfile(os.path.join(target, rel))]
    for d in I["engine_dirs"]:
        for root, _dirs, files in os.walk(os.path.join(target, d)):
            for f in files:
                found.append(os.path.relpath(os.path.join(root, f), target))
    seen = set(t for t in tracked if t)
    for rel in sorted(set(found)):
        sp = src_of(rel)
        if os.path.isfile(sp):
            if sha(sp) != sha(os.path.join(target, rel)):
                print("N %s" % rel)   # the package installs its own file at this path: overwrite
        elif rel not in seen:
            print("X %s" % rel)       # not tracked: the prune would delete it for good
PY
  LOCAL_MODS="$(python3 "$PYTMP" "$TARGET" "$DIGEST_MANIFEST" "$SOURCE" "$FIRST_INSTALL")"
elif [ -n "$DIGEST_MANIFEST" ] && [ -f "$TARGET/scripts/wow/gates.py" ] && ! [ "$SOURCE" -ef "$TARGET" ]; then
  say "note     no $DIGEST_MANIFEST in the target (installed before v0.7.5): a local edit to a package file cannot be told from an older package version, so package files are overwritten as before — the manifest written now arms the refusal for the next upgrade (engine/F-136)"
fi
if [ -n "$LOCAL_MODS" ]; then
  mods_list() { # one line per finding, in words
    printf '%s\n' "$LOCAL_MODS" | while IFS= read -r ln; do
      case "$ln" in
        "M "*) echo "modified since install: ${ln#M }" ;;
        "D "*) echo "modified since install: ${ln#D } (no longer in the package — the install would DELETE it)" ;;
        "X "*) echo "local file in a package directory: ${ln#X } (not in the package — the install would DELETE it)" ;;
        "N "*) echo "your own file where the package installs one: ${ln#N } (the install would OVERWRITE it)" ;;
        *)     echo "$ln" ;;
      esac
    done
  }
  if [ "$CHECK" -eq 1 ]; then
    mods_list | while IFS= read -r ln; do say "LOCAL    $ln"; done
    if [ "$FIRST_INSTALL" -eq 1 ]; then
      say "         (a plain install REFUSES while these stand: this would be a FIRST install and these are the project's own files — move them out of the package directories; --force-package overwrites/deletes them. engine/F-136)"
    else
      say "         (a plain install REFUSES while these stand: each is an upstream finding to file — keep a copy — or an edit to revert; --force-package overwrites/deletes them. engine/F-136)"
    fi
    DRIFT=1
  elif [ "$FORCE_PACKAGE" -eq 1 ]; then
    mods_list | while IFS= read -r ln; do say "forced   $ln — overwritten/deleted by --force-package (engine/F-136)"; done
  else
    echo "  REFUSED before writing anything: package-owned path(s) carry local changes this install would destroy (engine/F-136, OBL-PKG-12):" >&2
    mods_list | sed 's/^/           /' >&2
    if [ "$FIRST_INSTALL" -eq 1 ]; then
      echo "           Nothing was written. This is a FIRST install and these files are the project's own: the package owns docs/process/ and scripts/wow/ — move them elsewhere (e.g. docs/project-process/) and re-run. To overwrite/delete them anyway, re-run with --force-package." >&2
    else
      echo "           Nothing was written; the files are listed, not lost. Each is either an upstream finding (file it — docs/pilot-feedback.md — and keep a copy outside the package directories) or an edit to revert (git checkout -- <path>). To overwrite/delete them anyway, re-run with --force-package." >&2
    fi
    exit 6
  fi
fi

# 1. process docs and engine, per install.engine_dirs / install.engine_files
for d in "${ENGINE_DIRS[@]}"; do copy "$d"; done
for f in "${ENGINE_FILES[@]}"; do
  # GATES-SPEC.md lives at the package root and installs under scripts/wow/, so
  # the repo's CLAUDE.md router can cite a path that exists locally.
  case "$f" in
    */GATES-SPEC.md) copy_as "$(basename "$f")" "$f" ;;
    *)               copy "$f" ;;
  esac
done

# 1b. seed files (F-06, v0.6.3) — copied ONCE from the package template, then
# owned by the repo. permissions-policy.json describes which commands THIS
# repo's verify steps may run; treating it as an engine file meant --check
# reported the repo's own policy as DRIFTED and the next upgrade overwrote it.
for sf in ${SEED_FILES[@]+"${SEED_FILES[@]}"}; do
  if [ ! -e "$TARGET/$sf" ]; then
    if [ "$CHECK" -eq 1 ]; then drift "MISSING  $sf"
    else
      mkdir -p "$TARGET/$(dirname "$sf")"
      cp "$SOURCE/$sf" "$TARGET/$sf"
      say "seeded   $sf (template — now repo-owned, never overwritten)"
    fi
  else
    # DEV-R12-07 (R12b): repo-owned, never overwritten — but when the package's
    # TEMPLATE changed since this copy was seeded, say so, or a release note
    # like "git reset moved to the ask set" never reaches an upgraded consumer.
    if cmp -s "$SOURCE/$sf" "$TARGET/$sf"; then
      say "ok       $sf (repo-owned, identical to the package template)"
    else
      say "ok       $sf (repo-owned, not overwritten; the package TEMPLATE differs from your copy — diff it by hand: \`diff $SOURCE/$sf $TARGET/$sf\`; carry what you want, DEV-R12-07)"
    fi
  fi
done
# DEV-R12-14 (R12b): v0.7.5 retired the per-worktree runs/.gate-log — a stale
# one left in the tree gets committed by the 'git add -A' the epilogue suggests.
if [ -f "$TARGET/runs/.gate-log" ]; then
  say "note     runs/.gate-log is the RETIRED per-worktree rejection log (v0.7.5 logs to <git-common-dir>/wow/gate-log, prodsim/F-97) — delete it before committing; it holds no live state"
fi

# 2. wow.config.json — created once, never overwritten (it holds repo-local
# truth) — EXCEPT the wow_version key, which the installer owns (DEV-R9-04:
# after every upgrade the stamp read one version while status.mjs read
# another, and every consumer sweep named the stale stamp as truth).
if [ ! -e "$TARGET/$CONFIG_FILE" ]; then
  if [ "$CHECK" -eq 1 ]; then drift "MISSING  $CONFIG_FILE"
  else
    mkdir -p "$TARGET/$(dirname "$CONFIG_FILE")"
    cat > "$TARGET/$CONFIG_FILE" <<CFG
{
  "wow_version": "$WOW_VERSION",
  "repo": "$(basename "$TARGET")",
  "migrated_from_gsd": false,
  "jira": {
    "project_key": "<TBD>",
    "cloud_id": "<TBD>",
    "mapping": { "spec": "Epic", "unit": "Story", "task": "Task", "defect": "Bug" }
  },
  "\$mapping_note": "check YOUR Jira hierarchy before trusting 'task': standard projects usually want 'Subtask' — a premium multi-level hierarchy wants 'Task' (prodsim/F-61)",
  "merge_to_main": "pr",
  "archive": { "mode": "move", "path": "runs/archive/" },
  "\$optional_keys": "requirement_id, probe_command_pattern, main_branch, run_base, jira.scope, jira.status_conventions, legacy_freeze_exclude, status_extensions, run_staged_scope_extra, orch_classification, package_integrity_check, enforcement_layer_check — each defaults sanely when absent; scripts/wow/GATES-SPEC.md §Config keys says what each does and is the complete list (DEV-R9-08, engine/F-134)"
}
CFG
    say "wrote    $CONFIG_FILE (template — set the Jira project key)"
  fi
else
  cat > "$PYTMP" <<'PY'
import io, re, sys
p, v, check = sys.argv[1:4]
s = io.open(p, encoding="utf-8").read()
m = re.search(r'"wow_version"\s*:\s*"([^"]*)"', s)
if not m:
    print("no-key"); raise SystemExit(0)
if m.group(1) == v:
    print("current"); raise SystemExit(0)
print(m.group(1))
if check != "1":
    io.open(p, "w", encoding="utf-8").write(s[:m.start(1)] + v + s[m.end(1):])
PY
  STAMPED="$(python3 "$PYTMP" "$TARGET/$CONFIG_FILE" "$WOW_VERSION" "$CHECK")"
  case "$STAMPED" in
    current) say "ok       $CONFIG_FILE (existing, not overwritten; wow_version current)" ;;
    no-key)  say "ok       $CONFIG_FILE (existing, not overwritten; carries no wow_version key)" ;;
    *) if [ "$CHECK" -eq 1 ]; then
         drift "STALE    $CONFIG_FILE wow_version is $STAMPED, package is $WOW_VERSION (a plain install re-stamps this one key)"
       else
         say "stamped  $CONFIG_FILE wow_version: $STAMPED -> $WOW_VERSION (the one key the installer owns; DEV-R9-04)"
       fi ;;
  esac
fi

# 2a. package digests (platform/F-92 fix 2, v0.7.5): sha256 of every
# package-owned file as installed, so check-parity can say "modified since
# install" about a file an agent edits to license its own change.
if [ -n "$DIGEST_MANIFEST" ] && [ "$CHECK" -ne 1 ]; then
  cat > "$PYTMP" <<'PY'
import hashlib, io, json, os, sys
target, out = sys.argv[1], sys.argv[2]
files = sys.argv[3:]
d = {}
for rel in files:
    p = os.path.join(target, rel)
    if os.path.isfile(p):
        d[rel] = hashlib.sha256(open(p, "rb").read()).hexdigest()
io.open(os.path.join(target, out), "w", encoding="utf-8").write(
    json.dumps({"$comment": "written by install.sh — sha256 of package-owned files as installed (platform/F-92); check-parity reports drift",
                "digests": d}, indent=2, sort_keys=True) + "\n")
print(len(d))
PY
  DIGEST_LIST=""
  for f in "${ENGINE_FILES[@]}"; do
    case "$f" in */GATES-SPEC.md) DIGEST_LIST="$DIGEST_LIST scripts/wow/$(basename "$f")" ;; *) DIGEST_LIST="$DIGEST_LIST $f" ;; esac
  done
  for d in "${ENGINE_DIRS[@]}"; do
    for f in $(cd "$SOURCE" && find "$d" -type f | sort); do DIGEST_LIST="$DIGEST_LIST $f"; done
  done
  # shellcheck disable=SC2086
  N_DIG="$(python3 "$PYTMP" "$TARGET" "$DIGEST_MANIFEST" $DIGEST_LIST)"
  say "wrote    $DIGEST_MANIFEST ($N_DIG package-owned file digest(s); check-parity reports drift — platform/F-92)"
fi

# 2b. docs/GAPS.md — seeded empty-but-valid (DEV-R9-02: a fresh adopter's first
# /wow-spec dead-ended on GATE-12's 'no registry', and no installed doc carries
# the row schema; an empty table is a valid registry, so install seeds one).
if [ ! -e "$TARGET/$GAP_FILE" ]; then
  if [ "$CHECK" -eq 1 ]; then drift "MISSING  $GAP_FILE (obligation registry — GATE-12 refuses without it)"
  else
    mkdir -p "$TARGET/$(dirname "$GAP_FILE")"
    printf '%s\n\n%s\n%s\n' "# Obligation registry (FORMATS §12)" "$GAP_HEADER" "$GAP_SEP" > "$TARGET/$GAP_FILE"
    say "seeded   $GAP_FILE (empty-but-valid registry — repo-owned from here)"
  fi
else
  say "ok       $GAP_FILE (existing, repo-owned)"
fi

# 3. CLAUDE.md WoW section, between markers, rest of the file untouched
if [ -f "$SOURCE/$SECTION_FILE" ]; then
  # Package layout: the router lives in CLAUDE-WOW-SECTION.md, unwrapped. Take
  # everything from the first "## Way of Working" heading and add the markers.
  SECTION="$(printf '%s\n%s\n%s' "$START" \
    "$(awk -v h="$SECTION_HEAD" '$0 ~ h, 0' "$SOURCE/$SECTION_FILE")" "$END")"
  SECTION_SRC="$SOURCE/$SECTION_FILE"
else
  SECTION_SRC="$SOURCE/$CLAUDE_FILE"
  SECTION="$(awk "/$START/,/$END/" "$SECTION_SRC" 2>/dev/null)"
fi
if [ -f "$SECTION_SRC" ] && [ -n "$SECTION" ]; then
  DST="$TARGET/$CLAUDE_FILE"
  # DEV-R9-01 (v0.7.3 R9): a plain install replaced the section WHOLE and a
  # repo-local decision recorded inside the markers vanished with only
  # "(replaced)" — the loss warning lived in the OPTIONAL --check, whose last
  # line then told the reader to run the thing that deletes it. The written
  # section now carries a content stamp; a section whose current content does
  # not match its stamp (or an unstamped one that differs from the incoming
  # section) is REFUSED with the would-be-lost lines shown, unless
  # --force-section. Repo-local router content belongs OUTSIDE the markers.
  STAMP_PREFIX="<!-- wow-v2-section-hash:"
  hash_of() { python3 -c 'import sys,hashlib;print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest()[:16])'; }
  # ADV-R10-10: an editor converting CLAUDE.md to CRLF is zero semantic change,
  # not local edits — normalize before stamping/comparing.
  strip_stamp() { tr -d '\r' | grep -v "^$STAMP_PREFIX"; }
  # prodsim/F-83 + DEV-R11-01: a FORMATTER's output is not a local edit —
  # emphasis markers (either spelling), trailing whitespace and BLANK LINES
  # (prettier puts one after the opening marker and one before the stamp) are
  # formatting; the stamp hashes the NORMALIZED section so a formatted section
  # still matches its own stamp, and substance is what the guard refuses.
  normalize() { tr -d '*_' | sed -e 's/[[:space:]]*$//' -e '/^$/d'; }
  SEC_HASH="$(printf '%s\n' "$SECTION" | normalize | hash_of)"
  # written prettier-conformant: blank after the opening marker, blank before the stamp
  SECTION_STAMPED="$(printf '%s\n' "$SECTION" | sed -e "1a\\
" -e "\$i\\
\\
$STAMP_PREFIX $SEC_HASH -->")"
  cur_section() { awk "/$START/,/$END/" "$DST" 2>/dev/null | tr -d '\r'; }
  section_guard() { # returns 0 = safe to write, 1 = refuse
    [ -f "$DST" ] || return 0
    local cur cur_body cur_stamp cur_hash
    cur="$(cur_section)"
    [ -n "$cur" ] || return 0
    cur_body="$(printf '%s\n' "$cur" | strip_stamp)"
    cur_stamp="$(printf '%s\n' "$cur" | sed -n "s|^$STAMP_PREFIX \([0-9a-f]*\) -->\$|\1|p")"
    cur_hash="$(printf '%s\n' "$cur_body" | normalize | hash_of)"
    if [ -n "$cur_stamp" ] && [ "$cur_stamp" = "$cur_hash" ]; then return 0; fi
    # unstamped (pre-R9 install) or a pre-R11b stamp (hashed raw): identical to
    # the incoming section after normalization is a safe no-op re-stamp
    if [ "$(printf '%s\n' "$cur_body" | normalize | hash_of)" \
       = "$(printf '%s\n' "$SECTION" | normalize | hash_of)" ]; then return 0; fi
    return 1
  }
  if [ "$CHECK" -eq 1 ]; then
    if [ ! -f "$DST" ] || [ "$(cur_section | strip_stamp | normalize | hash_of)" != "$(printf '%s\n' "$SECTION" | normalize | hash_of)" ]; then
      drift "DRIFTED  $CLAUDE_FILE wow-v2 section"
      # platform/F-66 (v0.7.3): 'DRIFTED' alone cannot be told apart from a
      # routine version difference. Show the first differing lines so the
      # reader can tell a reverted decision from a version bump BEFORE
      # letting the installer write.
      if [ -f "$DST" ]; then
        cur_section | strip_stamp | diff - <(printf '%s\n' "$SECTION") 2>/dev/null \
          | head -8 | sed 's/^/         | /'
        if section_guard; then
          say "         (installed vs package; < = yours, > = package. A plain install replaces the section whole.)"
        else
          say "         (installed vs package; < = yours, > = package. This section carries LOCAL EDITS — a plain install now REFUSES to replace it; move repo-local lines below the closing marker, or pass --force-section to discard them.)"
        fi
      fi
    else say "ok       $CLAUDE_FILE wow-v2 section"; fi
  else
    if [ -f "$DST" ] && grep -q -- "$START" "$DST"; then
      if [ "$(cur_section | strip_stamp | normalize | hash_of)" = "$(printf '%s\n' "$SECTION" | normalize | hash_of)" ] \
         && cur_section | grep -q "^$STAMP_PREFIX"; then
        say "ok       $CLAUDE_FILE wow-v2 section (unchanged)"   # DEV-R12-23d: identical content is not 'replaced'
      elif [ "$FORCE_SECTION" -eq 0 ] && ! section_guard; then
        echo "  REFUSED  $CLAUDE_FILE wow-v2 section: its content does not match the stamp the installer wrote (or predates stamping and differs from the package) — these lines would be LOST:" >&2
        cur_section | strip_stamp | diff - <(printf '%s\n' "$SECTION") 2>/dev/null \
          | grep '^<' | head -12 | sed 's/^/           /' >&2
        echo "           Move repo-local lines below the closing marker, then re-run; or re-run with --force-section to discard them (DEV-R9-01)." >&2
        DRIFT=1
      else
      # The section is passed as a FILE, never interpolated into the replacement.
      # As a re.sub replacement string, a backslash in the section is an escape:
      # \d raised re.error (leaving CLAUDE.md untouched while the installer
      # printed success) and \g<0> duplicated the whole block, markers included.
      SECFILE="$(mktemp)"; printf '%s\n' "$SECTION_STAMPED" > "$SECFILE"
      if python3 - "$DST" "$SECFILE" "$START" "$END" <<'PY'
import io, re, sys
dst, secfile, start, end = sys.argv[1:5]
s = io.open(dst, encoding="utf-8").read()
new = io.open(secfile, encoding="utf-8").read().rstrip("\n")
pat = re.compile(re.escape(start) + ".*?" + re.escape(end), re.S)
if not pat.search(s):
    sys.exit(4)
io.open(dst, "w", encoding="utf-8").write(pat.sub(lambda _m: new, s, count=1))
PY
      then say "wrote    $CLAUDE_FILE wow-v2 section (replaced$( [ "$FORCE_SECTION" -eq 1 ] && echo ', --force-section'))"
      else echo "  ERROR    $CLAUDE_FILE section not replaced (python3 exited $?)" >&2; DRIFT=1; fi
      rm -f "$SECFILE"
      fi
    else
      # Only separate with a blank line when there is prior content to separate from.
      { [ -f "$DST" ] && { cat "$DST"; echo; }; printf '%s\n' "$SECTION_STAMPED"; } > "$DST.tmp" \
        && mv "$DST.tmp" "$DST" && say "wrote    $CLAUDE_FILE wow-v2 section (appended)"
    fi
  fi
fi

# 4. command stubs — pointers only; the playbooks stay the single home
mkcmd() {
  local name="$1" body="$2"
  local dst="$TARGET/$COMMANDS_DIR/wow-$name.md"
  if [ "$CHECK" -eq 1 ]; then
    # Compare both sides through $( ), which strips trailing newlines from each.
    if [ ! -f "$dst" ] || [ "$(cat "$dst")" != "$(printf '%s' "$body")" ]; then
      drift "DRIFTED  $COMMANDS_DIR/wow-$name.md"
    else say "ok       $COMMANDS_DIR/wow-$name.md"; fi
  else
    mkdir -p "$TARGET/$COMMANDS_DIR"; printf '%s' "$body" > "$dst"
  fi
}
for pair in "${COMMAND_STUBS[@]}"; do
  n="${pair%%:*}"; d="${pair##*:}"
  mkcmd "$n" "Read \`docs/process/$d.md\` in full and follow it for \$ARGUMENTS.
Load only the files it names (its Load line where it has one).
Do not proceed from memory.
"
done
mkcmd status "Run \`node scripts/wow/status.mjs \$ARGUMENTS\` and report its output.
Load only what that script names; derive nothing from memory.
If the script is absent, say so — do not substitute a narrative status.
"
[ "$CHECK" -eq 0 ] && say "wrote    $COMMANDS_DIR/wow-*.md ($(( ${#COMMAND_STUBS[@]} + 1 )) stubs)"

# 5. git hooks, in the directory git actually reads
HOOKS="$(git -C "$TARGET" config --get core.hooksPath 2>/dev/null)"
if [ -n "$HOOKS" ]; then
  case "$HOOKS" in /*) ;; *) HOOKS="$TARGET/$HOOKS" ;; esac
  HOOKS_WHY="core.hooksPath"
else
  COMMON="$(git -C "$TARGET" rev-parse --git-common-dir)"
  case "$COMMON" in /*) ;; *) COMMON="$TARGET/$COMMON" ;; esac
  HOOKS="$COMMON/hooks"; HOOKS_WHY="common git dir (inherited by every worktree)"
fi

hook_body() { # hook_body <name> — rendered from formats.json install.hook_template (one home)
  local var="HOOK_BODY_${1//-/_}"
  printf '%s' "${!var}"
}

write_hook() {
  local name="$1"
  local dst="$HOOKS/$name"
  local body; body="$(hook_body "$name")"
  if [ "$CHECK" -eq 1 ]; then
    if [ ! -f "$dst" ]; then drift "MISSING  hook $name"
    elif ! grep -q "$HOOK_MARKER" "$dst"; then drift "DRIFTED  hook $name (not a WoW hook)"
    elif [ "$(cat "$dst")" != "$body" ]; then
      # Grepping for the string "gates.sh" reported ok for a hook someone had
      # rewritten to `# gates.sh` + `exit 0`. Enforcement is the layer that must
      # not be silently removable, so --check diffs the body.
      drift "DRIFTED  hook $name (body differs from canonical — enforcement may be neutered)"
    else say "ok       hook $name"; fi
  else
    mkdir -p "$HOOKS"
    # Preserve a project's own hook and chain to it, rather than destroying it.
    if [ -f "$dst" ] && ! grep -q "$HOOK_MARKER" "$dst"; then
      if [ ! -f "$dst$HOOK_KEEP" ]; then
        mv "$dst" "$dst$HOOK_KEEP"; chmod +x "$dst$HOOK_KEEP"
        say "kept     hook $name -> $name$HOOK_KEEP (chained, runs first)"
      elif cmp -s "$dst" "$dst$HOOK_KEEP"; then
        : # the same foreign hook re-clobbered ours; the chained copy is already it
      else
        # DEV-R11-03 (v0.7.4): a SECOND, different foreign hook (husky re-installs
        # on every npm install) used to be silently overwritten — "chains, never
        # destroys" was false on the second clobber. Rotate the old chained copy
        # aside and chain the new one; nothing is destroyed, and the rotated
        # copies do not run (the message says so).
        n=1; while [ -f "$dst$HOOK_KEEP.$n" ]; do n=$((n+1)); done
        mv "$dst$HOOK_KEEP" "$dst$HOOK_KEEP.$n"
        mv "$dst" "$dst$HOOK_KEEP"; chmod +x "$dst$HOOK_KEEP"
        say "kept     hook $name -> $name$HOOK_KEEP (chained, runs first); previous chained hook rotated to $name$HOOK_KEEP.$n (kept, NOT run — merge it into $name$HOOK_KEEP if it still matters)"
      fi
    fi
    printf '%s\n' "$body" > "$dst"; chmod +x "$dst"
    say "wrote    hook $name ($HOOKS_WHY)"
  fi
}
for h in "${HOOK_NAMES[@]}"; do write_hook "$h"; done

echo
if [ -n "$MISSING_SRC" ]; then
  echo "PACKAGE INCOMPLETE — missing from the package itself:$MISSING_SRC" >&2
  [ "$CHECK" != "1" ] && echo "NOTE: this fired AFTER the pre-write check — a file vanished mid-install; the target may be partial" >&2
  exit 5
fi
# prodsim/F-117 (v0.7.7): an upgrade grades artifacts written under the OLD
# rules by the NEW ones, and the first anyone heard of it was a red sweep after
# the install was committed. --check now previews it: on a scratch clone of the
# target's HEAD (nothing in the target is touched) the sweep runs once under
# the INSTALLED engine and once under the PACKAGE engine, and every gate whose
# verdict changes is named with its first failure lines. Only when the engine
# actually differs; parity is not compared (a scratch clone has no hooks).
if [ "$CHECK" -eq 1 ] && [ "$ENGINE_DRIFT" -eq 1 ] && [ -x "$TARGET/scripts/wow/gates.sh" ] \
   && git -C "$TARGET" rev-parse --verify --quiet HEAD >/dev/null 2>&1; then
  PREVIEW="$(mktemp -d)"
  # ADV-R16-04 (v0.7.7 R16b): a plain clone carries ONE local branch — the
  # checked-out one — and turns every other branch of the target into
  # `origin/<name>`. `gate-2 --close` reads `wow/<run>/base`, gate-7 the run
  # refs and the main branch: both engines were run in a ref environment the
  # product repo does not have, and the preview printed "PASS now" for a close
  # form that is FAIL in the repo the operator is standing in. The scratch copy
  # now carries the target's refs under their OWN names: the clone's `origin`
  # (the target path — its tracking refs exist nowhere in the target) is
  # removed, then every local branch, tag and remote-tracking ref of the target
  # is fetched to the same name. The copy's ref list is then COMPARED with the
  # target's; when they differ nothing is previewed and the block says which
  # refs could not be reproduced — a verdict from another ref environment is
  # not a preview. Reads only: the target is the fetch SOURCE, nothing in it is
  # written (no worktree, no ref, no config).
  preview_refs() {  # preview_refs <repo dir> — "<refname> <sha>" per branch / tag / remote-tracking ref
    git -C "$1" for-each-ref --format='%(refname) %(objectname)' refs/heads refs/tags refs/remotes 2>/dev/null | sort
  }
  PREVIEW_OK=0; PREVIEW_REFS_BAD=""
  if git clone -q --shared "$TARGET" "$PREVIEW/t" >/dev/null 2>&1 && [ -f "$PREVIEW/t/scripts/wow/gates.sh" ]; then
    PREVIEW_OK=1
    git -C "$PREVIEW/t" remote remove origin >/dev/null 2>&1 || true
    git -C "$PREVIEW/t" fetch -q --update-head-ok "$TARGET" \
      '+refs/heads/*:refs/heads/*' '+refs/tags/*:refs/tags/*' '+refs/remotes/*:refs/remotes/*' >/dev/null 2>&1 || true
    preview_refs "$TARGET" > "$PREVIEW/refs.target.txt"
    preview_refs "$PREVIEW/t" > "$PREVIEW/refs.copy.txt"
    if ! cmp -s "$PREVIEW/refs.target.txt" "$PREVIEW/refs.copy.txt" \
       || [ "$(git -C "$TARGET" rev-parse HEAD 2>/dev/null)" != "$(git -C "$PREVIEW/t" rev-parse HEAD 2>/dev/null)" ]; then
      PREVIEW_REFS_BAD="$(cat "$PREVIEW/refs.target.txt" "$PREVIEW/refs.copy.txt" | sort | uniq -u | cut -d' ' -f1 | sort -u | head -4 | tr '\n' ' ')"
      [ -n "$PREVIEW_REFS_BAD" ] || PREVIEW_REFS_BAD="HEAD "
    fi
  fi
  if [ "$PREVIEW_OK" -eq 1 ] && [ -n "$PREVIEW_REFS_BAD" ]; then
    say "upgrade impact (prodsim/F-117): NOT previewed — the scratch copy could not reproduce the target's refs (first that differ: ${PREVIEW_REFS_BAD% }). The gates read run branches (wow/<run>/base, wow/<run>/int) and the main branch; a verdict taken in another ref environment would not be this repo's, so none is printed. Run the forms in the repo itself after installing on a branch, and read INSTALL.md's what-goes-red table (ADV-R16-04)"
  elif [ "$PREVIEW_OK" -eq 1 ]; then
    # DEV-R15-01 (v0.7.7 R15b): the preview compared the PASS/FAIL verdict of
    # the two sweeps only, and said "no gate changes verdict" for a repo whose
    # in-flight run went red at `gate-2 --close` three steps later — (1) a
    # close form is legitimately red mid-run, so FAIL→FAIL hid a NEW refusal;
    # (2) the close / gate-open forms behind most INSTALL rows were never run.
    # Now: for every ACTIVE run (runs/<id>/PLAN.md; at most PREVIEW_RUN_CAP)
    # the forms below run under both engines, and what is compared is the
    # refusal LINES — a line the package engine prints and the installed one
    # does not is reported whether or not the verdict moves. The block ends by
    # naming what was and was not previewed.
    PREVIEW_RUN_CAP=5
    PREVIEW_RUNS=""; PREVIEW_RUNS_N=0; PREVIEW_RUNS_SKIPPED=0
    for pd in "$PREVIEW/t"/runs/*/; do
      [ -f "${pd}PLAN.md" ] || continue
      rid="$(basename "$pd")"
      case "$rid" in archive|quick|debug) continue ;; esac
      if [ "$PREVIEW_RUNS_N" -ge "$PREVIEW_RUN_CAP" ]; then PREVIEW_RUNS_SKIPPED=$((PREVIEW_RUNS_SKIPPED+1)); continue; fi
      PREVIEW_RUNS="$PREVIEW_RUNS $rid"; PREVIEW_RUNS_N=$((PREVIEW_RUNS_N+1))
    done
    preview_form() {  # preview_form <old|new> <label> <gates.sh args…>
      local tag="$1" label="$2" rc; shift 2
      echo "@@FORM $label" >> "$PREVIEW/$tag.forms.txt"
      ( cd "$PREVIEW/t" && bash scripts/wow/gates.sh "$@" ) >> "$PREVIEW/$tag.forms.txt" 2>&1; rc=$?
      echo "@@RC $rc" >> "$PREVIEW/$tag.forms.txt"
    }
    preview_forms() {  # every per-run and registry form, under the engine now in the scratch clone
      local tag="$1" r
      : > "$PREVIEW/$tag.forms.txt"
      preview_form "$tag" "gate-12 --kind feature" gate-12 --kind feature
      for r in $PREVIEW_RUNS; do
        preview_form "$tag" "gate-2 --close --run $r" gate-2 --close --run "$r"
        preview_form "$tag" "gate-8 --run $r" gate-8 --run "$r"
        preview_form "$tag" "gate-13 --run $r" gate-13 --run "$r"
        preview_form "$tag" "gate-9 --gate G4 --run $r" gate-9 --gate G4 --run "$r"
      done
    }
    ( cd "$PREVIEW/t" && bash scripts/wow/gates.sh sweep ) > "$PREVIEW/old.txt" 2>&1
    ( cd "$PREVIEW/t" && bash scripts/wow/gates.sh sweep --p5 ) > "$PREVIEW/old-p5.txt" 2>&1
    preview_forms old
    for d in "${ENGINE_DIRS[@]}"; do
      [ -d "$SOURCE/$d" ] && { rm -rf "$PREVIEW/t/$d"; mkdir -p "$PREVIEW/t/$d"; cp -R "$SOURCE/$d/." "$PREVIEW/t/$d/"; }
    done
    for f in "${ENGINE_FILES[@]}"; do
      case "$f" in
        */GATES-SPEC.md) [ -f "$SOURCE/$(basename "$f")" ] && cp "$SOURCE/$(basename "$f")" "$PREVIEW/t/$f" ;;
        *)               [ -f "$SOURCE/$f" ] && cp "$SOURCE/$f" "$PREVIEW/t/$f" ;;
      esac
    done
    ( cd "$PREVIEW/t" && bash scripts/wow/gates.sh sweep ) > "$PREVIEW/new.txt" 2>&1
    ( cd "$PREVIEW/t" && bash scripts/wow/gates.sh sweep --p5 ) > "$PREVIEW/new-p5.txt" 2>&1
    preview_forms new
    cat > "$PYTMP" <<'PY'
import re, sys
def parse(path):
    verdict, msgs, cur = {}, {}, None
    for ln in open(path, encoding="utf-8", errors="replace"):
        m = re.match(r"^(PASS|FAIL) (\S+)\s*$", ln)
        if m:
            cur = m.group(2); verdict[cur] = m.group(1); msgs[cur] = []
        elif cur and ln.startswith("     ") and ln.strip():
            msgs[cur].append(ln.strip())
    return verdict, msgs
def parse_forms(path):
    # DEV-R15-01: one block per directly-invoked form — "@@FORM <label>", the
    # gate's own output, "@@RC <exit code>".
    verdict, msgs, cur = {}, {}, None
    for ln in open(path, encoding="utf-8", errors="replace"):
        ln = ln.rstrip("\n")
        if ln.startswith("@@FORM "):
            cur = ln[7:]; msgs[cur] = []
        elif ln.startswith("@@RC ") and cur:
            verdict[cur] = "PASS" if ln[5:].strip() == "0" else "FAIL"; cur = None
        elif cur and ln.strip():
            msgs[cur].append(re.sub(r"^GATE-[0-9]+: ", "", ln.strip()))
    return verdict, msgs
def norm(x):
    return re.sub(r"\b[0-9a-f]{7,40}\b", "<sha>", re.sub(r"\s+", " ", x))
def show(lines):
    for x in lines[:3]:
        print("               %s" % x[:300])
    if len(lines) > 3:
        print("               … %d more" % (len(lines) - 3))
flips = reds = news = 0
sets = [("under `sweep`", parse(sys.argv[1]), parse(sys.argv[3])),
        ("under `sweep --p5`", parse(sys.argv[2]), parse(sys.argv[4])),
        ("", parse_forms(sys.argv[5]), parse_forms(sys.argv[6]))]
for label, (ov, om), (nv, nm) in sets:
    for g in sorted(nv):
        if g == "parity":
            continue
        name = ("%s %s" % (g, label)).strip()
        lines = [x for x in nm[g] if not x.startswith("subject:")]
        if nv[g] != ov.get(g):
            flips += 1
            if nv[g] == "FAIL":
                reds += 1
                print("WILL GO RED  %s: %s now, FAIL under the package engine — %d line(s):"
                      % (name, ov.get(g, "not run"), len(lines)))
                show(lines)
            else:
                print("will go green  %s: %s now, PASS under the package engine" % (name, ov.get(g, "not run")))
        elif nv[g] == "FAIL":
            # red under BOTH engines (a close form mid-run, an open defect): the
            # verdict does not move, the REASONS may — a refusal line the
            # installed engine does not print is what the run meets next.
            seen = set(norm(x) for x in om.get(g, []))
            fresh = [x for x in lines if norm(x) not in seen]
            if fresh:
                news += 1
                print("STAYS RED, NEW REFUSAL  %s: FAIL now and FAIL under the package engine, "
                      "with %d refusal line(s) the installed engine does not print (new, or "
                      "reworded — read them):" % (name, len(fresh)))
                show(fresh)
if not flips and not news:
    print("no gate changes verdict and no previewed form gains a refusal line — in the forms "
          "listed under 'previewed' below; that is NOT 'nothing will go red'")
elif reds or news:
    print("a gate that WILL GO RED (or gains a refusal) grades artifacts written under the "
          "installed version — decide BEFORE installing: fix forward, archive the closed run "
          "(runs/archive/** is not re-graded), or record the gap in docs/GAPS.md")
PY
    say "upgrade impact (prodsim/F-117) — on a scratch clone of the target's HEAD carrying the target's branches, tags and remote-tracking refs under their own names (ADV-R16-04), installed engine vs package engine; refusal LINES are compared, not only verdicts (DEV-R15-01):"
    python3 "$PYTMP" "$PREVIEW/old.txt" "$PREVIEW/old-p5.txt" "$PREVIEW/new.txt" "$PREVIEW/new-p5.txt" \
      "$PREVIEW/old.forms.txt" "$PREVIEW/new.forms.txt" | sed 's/^/    /'
    if [ -n "$PREVIEW_RUNS" ]; then
      say "    previewed: sweep · sweep --p5 · gate-12 --kind feature · and for each active run ($(echo $PREVIEW_RUNS | sed 's/ /, /g')): gate-2 --close, gate-8, gate-13, gate-9 --gate G4"
    else
      say "    previewed: sweep · sweep --p5 · gate-12 --kind feature (no active run with a committed runs/<id>/PLAN.md — no close or plan form was run)"
    fi
    [ "$PREVIEW_RUNS_SKIPPED" -gt 0 ] && say "    NOT previewed: $PREVIEW_RUNS_SKIPPED further active run(s) beyond the first $PREVIEW_RUN_CAP"
    say "    NOT previewed: uncommitted work · parity and the commit hooks (GATE-1, GATE-11, GATE-14 --staged) · gate-10 and gate-6 (they need Jira / probes) · gate-9 --gate G1|G2 · every --paths form · a close form on artifacts the run has not written yet (a walk, a reconciliation, a sign-off line) — INSTALL.md's what-goes-red table lists those rows; read it for the phase your run is in"
  else
    say "upgrade impact (prodsim/F-117): could not build a scratch clone of the target — not previewed"
  fi
  rm -rf "$PREVIEW"
fi
if [ "$CHECK" -eq 1 ]; then
  # DEV-R9-01: the epilogue used to say only "re-run install.sh" right under a
  # warning that re-running would lose lines — the last line a hurried reader
  # follows must not contradict the warning above it.
  [ "$DRIFT" -eq 0 ] && { echo "no drift"; exit 0; } \
    || { if [ -n "$LOCAL_MODS" ] && [ "$FIRST_INSTALL" -eq 1 ]; then echo "NOT INSTALLED — the project's own files stand in the package's directories (LOCAL lines above): a plain install is REFUSED before writing anything; move them elsewhere or run with --force-package to overwrite/delete them (ADV-R20-05)"; elif [ -n "$LOCAL_MODS" ]; then echo "DRIFT FOUND — a package file was modified locally since install (LOCAL lines above): a plain re-run is REFUSED before writing anything; move your change upstream or re-run with --force-package to discard it (DEV-R15-08)"; else echo "DRIFT FOUND — re-run install.sh to upgrade (a $CLAUDE_FILE section carrying local edits is refused with the would-be-lost lines shown; see above)"; fi; exit 1; }
fi
[ "$DRIFT" -eq 0 ] || { echo "install finished WITH ERRORS (see above)"; exit 1; }
# DEV-R9-11: the run-base default chain ends at 'main'; on a repo whose default
# branch is something else, P3's mandated check-id --base assert refuses with a
# finding id and no remedy — warn at the moment the fix is one config key.
if ! git -C "$TARGET" rev-parse --verify --quiet main >/dev/null 2>&1 \
   && [ "$(git -C "$TARGET" symbolic-ref --short HEAD 2>/dev/null)" != "main" ]; then
  grep -q '"main_branch"' "$TARGET/$CONFIG_FILE" 2>/dev/null \
    || say "note: this repo has no 'main' branch — set \"main_branch\" (and, if runs should base elsewhere, \"run_base\") in $CONFIG_FILE, or gate-7 --p5 and check-id --base will refuse with no resolvable default"
fi
echo "installed. Next, in the target repo:"
echo "  1. set the Jira project key in $CONFIG_FILE"
echo "  2. bash scripts/wow/tests/run-all.sh    (one negative test per gate + the wiring test)"
echo "  3. node scripts/wow/status.mjs          (derived status)"
echo "  4. commit the install itself with the framework-maintenance lane trailer:"
echo "       git add -A && git commit -m 'chore: install WoW v2 $WOW_VERSION [WOW:publish]'"
echo "     ([WOW:publish] covers framework maintenance and resolves to no task by design — LANES.md;"
echo "      do not mix application code into this commit)"
