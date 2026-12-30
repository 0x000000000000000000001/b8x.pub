#!/usr/bin/env bash
# Atomic staging and swap helpers for clean octopurs builds in postpull.sh.
#
# During a clean build (`bin/build -c`, e.g. after a Docker image or compiler
# change), building directly into live `.octopurs` leaves services that start or
# restart mid-build (api, api-worker, api-proj) without `build-manifest.json`
# for several minutes. Staging into `.octopurs.stage` keeps live `.octopurs`
# completely untouched until the new build succeeds, then swaps them atomically
# (via Linux `renameat2(RENAME_EXCHANGE)` when available) while keeping the old
# directory inode alive in `.octopurs.prev` until draining containers exit.

octopurs_stage_prepare() {
  local project_dir="$1"
  local stage_dir="$2"

  rm -rf "$stage_dir"
  mkdir -p "$stage_dir" || return 1

  # Symlink run/ first so relative symlinks like spago.yaml -> run/bak/js/...
  # resolve identically inside the staging directory.
  local item
  for item in run octopurs.toml env bin public; do
    if [ -e "$project_dir/$item" ] || [ -L "$project_dir/$item" ]; then
      ln -s "$project_dir/$item" "$stage_dir/$item" || return 1
    fi
  done

  # Preserve relative symlink targets (e.g. spago.yaml -> run/bak/js/spago.js.yaml)
  # so `usesRuntimeConfig` and `bin/build` see the exact same symlink target.
  for item in spago.yaml spago.lock .spago; do
    if [ -L "$project_dir/$item" ]; then
      local link_target
      link_target="$(readlink "$project_dir/$item")"
      if [ "${link_target#/}" = "$link_target" ] && [ -e "$stage_dir/$link_target" ]; then
        ln -s "$link_target" "$stage_dir/$item" || return 1
      else
        ln -s "$project_dir/$item" "$stage_dir/$item" || return 1
      fi
    elif [ -e "$project_dir/$item" ]; then
      ln -s "$project_dir/$item" "$stage_dir/$item" || return 1
    fi
  done

  # Materialize src/ and test/ as real directory trees (hardlinked on Linux via
  # `cp -al`, falling back to `cp -R` on BSD/macOS) because Go's
  # `filepath.WalkDir` in octopurs does not traverse a root directory symlink.
  local sub
  for sub in src test; do
    if [ -d "$project_dir/$sub" ]; then
      if ! cp -al "$project_dir/$sub" "$stage_dir/$sub" 2>/dev/null; then
        rm -rf "$stage_dir/$sub"
        cp -R "$project_dir/$sub" "$stage_dir/$sub" || return 1
      fi
    fi
  done
}

# Atomically swap two existing directories on the same filesystem using Linux's
# renameat2(RENAME_EXCHANGE). Returns:
#   0 -> exchanged atomically
#   2 -> renameat2 unsupported on this platform/filesystem (caller may fallback)
#   1 -> unexpected error
octopurs_exchange_dirs() {
  local src_dir="$1"
  local dst_dir="$2"

  if ! command -v python3 >/dev/null 2>&1; then
    return 2
  fi

  python3 - "$src_dir" "$dst_dir" <<'PY'
import ctypes
import errno
import os
import sys

libc = ctypes.CDLL(None, use_errno=True)
if not hasattr(libc, "renameat2"):
    sys.exit(2)

AT_FDCWD = -100
RENAME_EXCHANGE = 2

rc = libc.renameat2(
    ctypes.c_int(AT_FDCWD),
    ctypes.c_char_p(os.fsencode(sys.argv[1])),
    ctypes.c_int(AT_FDCWD),
    ctypes.c_char_p(os.fsencode(sys.argv[2])),
    ctypes.c_uint(RENAME_EXCHANGE),
)
if rc != 0:
    err = ctypes.get_errno()
    if err in (errno.ENOSYS, errno.EINVAL, errno.EOPNOTSUPP):
        sys.exit(2)
    sys.stderr.write(f"renameat2(RENAME_EXCHANGE) failed: {os.strerror(err)} (errno={err})\n")
    sys.exit(1)
PY
}

octopurs_stage_publish() {
  local project_dir="$1"
  local stage_dir="$2"
  local staged_octo="$stage_dir/.octopurs"
  local live_octo="$project_dir/.octopurs"
  local prev_octo="$project_dir/.octopurs.prev"

  if [ ! -d "$staged_octo/entries" ] || [ -z "$(find "$staged_octo/entries" -maxdepth 2 -name build-manifest.json 2>/dev/null | head -n 1)" ]; then
    echo "Error: staged build produced no entry build-manifest.json under $staged_octo/entries; keeping live .octopurs untouched." >&2
    return 1
  fi

  # Fresh host (no existing .octopurs): single atomic rename.
  if [ ! -e "$live_octo" ] && [ ! -L "$live_octo" ]; then
    mv "$staged_octo" "$live_octo" || return 1
    rm -rf "$stage_dir"
    return 0
  fi

  rm -rf "$prev_octo"

  local exchange_rc=0
  octopurs_exchange_dirs "$staged_octo" "$live_octo" || exchange_rc=$?

  if [ "$exchange_rc" -eq 0 ]; then
    # $live_octo now holds the new build; $staged_octo holds the previous inode
    # still bind-mounted by running containers. Keep it in .octopurs.prev until
    # draining containers are replaced and retired.
    mv "$staged_octo" "$prev_octo" || true
  elif [ "$exchange_rc" -eq 2 ]; then
    mv "$live_octo" "$prev_octo" || return 1
    if ! mv "$staged_octo" "$live_octo"; then
      mv "$prev_octo" "$live_octo" 2>/dev/null || true
      return 1
    fi
  else
    return 1
  fi

  if [ -d "$prev_octo" ]; then
    touch "$prev_octo/.retired" 2>/dev/null || true
  fi
  rm -rf "$stage_dir"
}

# Reclaim .octopurs.prev once enough time has elapsed for rolling restarts and
# graceful container drains (`shutdown_grace_ms = 450000` -> 7.5 min).
octopurs_stage_gc_prev() {
  local project_dir="$1"
  local max_age_min="${2:-15}"
  local prev_octo="$project_dir/.octopurs.prev"

  [ -d "$prev_octo" ] || return 0

  if [ -f "$prev_octo/.retired" ]; then
    if [ -n "$(find "$prev_octo" -maxdepth 1 -name .retired -mmin "+$max_age_min" 2>/dev/null | head -n 1)" ]; then
      rm -rf "$prev_octo"
    fi
  else
    if [ -n "$(find "$project_dir" -maxdepth 1 -name .octopurs.prev -mmin "+$max_age_min" 2>/dev/null | head -n 1)" ]; then
      rm -rf "$prev_octo"
    fi
  fi
}

octopurs_staged_clean_build() {
  local project_dir="$1"
  shift
  local stage_dir="$project_dir/.octopurs.stage"

  echo "Staging clean octopurs build in $stage_dir (keeping live .octopurs intact)..."
  if ! octopurs_stage_prepare "$project_dir" "$stage_dir"; then
    rm -rf "$stage_dir"
    return 1
  fi

  local octo_bin="${OCTOPURS_BIN:-}"
  if [ -z "$octo_bin" ]; then
    if [ -x "$project_dir/../octopurs/bin/octopurs" ]; then
      octo_bin="$project_dir/../octopurs/bin/octopurs"
    elif command -v octopurs >/dev/null 2>&1; then
      octo_bin="$(command -v octopurs)"
    fi
  fi

  local persistent_cache_root="$project_dir/var/cache/octopurs"
  mkdir -p "$persistent_cache_root/cargo-target" "$persistent_cache_root/workers" 2>/dev/null || true

  local rc=0
  (
    cd "$stage_dir" || exit 1
    export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$persistent_cache_root/cargo-target}"
    export OCTOPURS_WORKER_CACHE_DIR="${OCTOPURS_WORKER_CACHE_DIR:-$persistent_cache_root/workers}"
    if [ -n "$octo_bin" ]; then
      ROOT_DIR="$stage_dir" OCTOPURS_BIN="$octo_bin" "$project_dir/bin/build" "$@"
    else
      ROOT_DIR="$stage_dir" "$project_dir/bin/build" "$@"
    fi
  ) || rc=$?

  if [ "$rc" -ne 0 ]; then
    rm -rf "$stage_dir"
    return "$rc"
  fi

  if ! octopurs_stage_publish "$project_dir" "$stage_dir"; then
    rm -rf "$stage_dir"
    return 1
  fi
}
