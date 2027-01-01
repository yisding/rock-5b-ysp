#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yi Ding
# SPDX-License-Identifier: GPL-2.0-only
# Reproduce the focused clean-source build gate for the RK3588 rewrite drivers.
#
# The gate intentionally builds from git-archive copies, not the live kernel
# worktrees, so generated files and local object state cannot hide portability
# problems. Each profile gets its own scratch tree, which is removed after that
# profile passes unless KEEP_TMP=1. It builds the two rewrite drivers with their
# optional KUnit coverage, both IOMMU providers used by MPP/RGA, and the Rock
# 5B DTB that wires the media topology.
set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$TEST_DIR/../.." && pwd)"
ROCK5B_WORKSPACE="${ROCK5B_WORKSPACE:-$ROOT_DIR/../rock-5b}"

KERNEL_6_18="${KERNEL_6_18:-$ROCK5B_WORKSPACE/kernel/linux-6.18-rkvenc}"
KERNEL_MAINLINE="${KERNEL_MAINLINE:-$ROCK5B_WORKSPACE/kernel/linux}"
ARCH="${ARCH:-arm64}"
CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
JOBS="${JOBS:-$(nproc)}"
KEEP_TMP="${KEEP_TMP:-0}"
ALLOW_DIRTY="${ALLOW_DIRTY:-0}"
FAIL_ON_WARNING="${FAIL_ON_WARNING:-1}"
REWRITE_BUILD_PROFILES="${REWRITE_BUILD_PROFILES:-normal kunit-run}"
REWRITE_BUILD_TMP_ROOT="${REWRITE_BUILD_TMP_ROOT:-$ROOT_DIR/../tmp}"
VERIFY_ABI_STATIC_ASSERT="${VERIFY_ABI_STATIC_ASSERT:-0}"
SPARSE="${SPARSE:-sparse}"

# With a trailing slash make builds every object of the directory. It builds
# nothing, and succeeds, if the driver is configured off: see require_config.
DRIVER_DIRS=(
  drivers/video/rockchip/mpp-rewrite/
  drivers/video/rockchip/rga-rewrite/
)
TARGETS=(
  drivers/iommu/rockchip-iommu.o
  drivers/iommu/vsi-iommu.o
  "${DRIVER_DIRS[@]}"
  rockchip/rk3588-rock-5b.dtb
)

tmp_root=

usage() {
  cat <<EOF
Usage: ${0##*/} [6.18|mainline|all|audit]

Environment:
  KERNEL_6_18       6.18 rewrite kernel checkout (default: ../rock-5b/kernel/linux-6.18-rkvenc)
  KERNEL_MAINLINE   mainline rewrite kernel checkout (default: ../rock-5b/kernel/linux)
  ROCK5B_WORKSPACE  grouped board workspace (default: ../rock-5b)
  ARCH              kernel ARCH (default: arm64)
  CROSS_COMPILE     cross compiler prefix (default: aarch64-linux-gnu-)
  JOBS              make parallelism (default: nproc)
  KEEP_TMP=1        keep scratch source/output/log directories
  ALLOW_DIRTY=1     allow dirty kernel worktrees, but still build HEAD archive
  FAIL_ON_WARNING=0 do not fail on "warning:" lines in the build log
  REWRITE_BUILD_PROFILES
                    space-separated profiles: normal, kunit-run,
                    test-disabled, memory, race, sparse
                    (default: normal kunit-run)
                    normal: KUnit-enabled provider/rewrite/DTB build
                    kunit-run: execute every KUnit suite in a KVM guest with
                            rewrite-kunit-qemu.sh and require every case to
                            pass with a quiet console and lockdep alive.  Not
                            an object build: it builds a whole minimal kernel
                            in a persistent directory under
                            \$ROCK5B_WORKSPACE/build/rewrite-kunit-qemu and
                            needs QEMU and /dev/kvm (see that script's --help;
                            KUNIT_QEMU_* variables pass through)
                    test-disabled: same targets in a kernel without KUnit
                    memory: KASAN/fault-injection provider/rewrite/DTB build
                            with the package's 2048-byte frame-warning ceiling
                            and the debug-object lifecycle family
                    race: KCSAN/lockdep provider/rewrite/DTB build
                    sparse: run sparse over both drivers, without KUnit.
                            6.18 only: sparse 0.6.4 cannot read newer kernels.
                            Needs "sudo apt install sparse", or
                            SPARSE=/path/to/sparse
  REWRITE_BUILD_TMP_ROOT
                    scratch-directory parent (default: ../tmp beside this repo)
  VERIFY_ABI_STATIC_ASSERT=1
                    mutate the MPP ABI size in a test-disabled profile and
                    require the existing static assertion to fail compilation
EOF
}

cleanup() {
  if [ "$KEEP_TMP" != 1 ] && [ -n "$tmp_root" ] && [ -d "$tmp_root" ]; then
    rm -rf "$tmp_root"
  fi
}
trap cleanup EXIT

need_tool() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "missing required tool: $1" >&2
    exit 1
  }
}

check_clean_tree() {
  local tree="$1"

  git -C "$tree" rev-parse --verify HEAD >/dev/null
  if [ "$ALLOW_DIRTY" != 1 ] &&
     ! git -C "$tree" diff-index --quiet HEAD --; then
    echo "dirty kernel tree: $tree" >&2
    echo "Set ALLOW_DIRTY=1 to build the committed HEAD anyway." >&2
    exit 1
  fi
}

# What can be said about the sources without building them.
check_sources() {
  local tree
  local path
  local first
  local second

  for tree in "$@"; do
    check_clean_tree "$tree"
  done
  python3 "$TEST_DIR/rewrite-layering-check.py" "$@"
  for tree in "$@"; do
    python3 "$TEST_DIR/rewrite-kunit-manifest.py" "$tree"
  done
  [ "$#" = 2 ] || return 0
  for path in "${DRIVER_DIRS[@]%/}" include/uapi/linux/rk-mpp.h; do
    first="$(git -C "$1" rev-parse --verify "HEAD:$path")"
    second="$(git -C "$2" rev-parse --verify "HEAD:$path")"
    if [ "$first" != "$second" ]; then
      echo "the two kernel lines differ in $path" >&2
      exit 1
    fi
  done
  echo "PASS: both kernel lines carry the same drivers and MPP UAPI header"
}

set_rewrite_config() {
  local src="$1"
  local out="$2"

  "$src/scripts/config" --file "$out/.config" \
    -e ARCH_ROCKCHIP \
    -d ROCKCHIP_MPP_SERVICE \
    -d ROCKCHIP_MULTI_RGA \
    -d VIDEO_ROCKCHIP_RGA \
    -e KUNIT \
    -e KUNIT_DEBUGFS \
    -e KUNIT_DEFAULT_ENABLED \
    -e KUNIT_AUTORUN_ENABLED \
    -e ROCKCHIP_IOMMU \
    -e VSI_IOMMU \
    -e ROCKCHIP_MPP_REWRITE \
    -e ROCKCHIP_MPP_REWRITE_KUNIT_TEST \
    -e ROCKCHIP_RGA_REWRITE \
    -e ROCKCHIP_RGA_REWRITE_KUNIT_TEST
}

set_profile_config() {
  local src="$1"
  local out="$2"
  local profile="$3"

  case "$profile" in
  normal)
    ;;
  test-disabled | sparse)
    # With KUNIT=y a VISIBLE_IF_KUNIT function is not static, even without the
    # tests of its driver. So only a kernel without KUnit shows who needs one.
    "$src/scripts/config" --file "$out/.config" \
      -d KUNIT \
      -d ROCKCHIP_MPP_REWRITE_KUNIT_TEST \
      -d ROCKCHIP_RGA_REWRITE_KUNIT_TEST
    ;;
  memory)
    "$src/scripts/config" --file "$out/.config" \
      -e DEBUG_KERNEL \
      -e DEBUG_FS \
      -d KCSAN \
      -e KASAN \
      -e KASAN_GENERIC \
      -e KASAN_INLINE \
      -e KASAN_VMALLOC \
      -e FAULT_INJECTION \
      -e FAULT_INJECTION_DEBUG_FS \
      -e FAULT_INJECTION_STACKTRACE_FILTER \
      -e FAILSLAB \
      -e FAIL_PAGE_ALLOC \
      -e FAULT_INJECTION_USERCOPY \
      -e FUNCTION_ERROR_INJECTION \
      -e DEBUG_OBJECTS \
      -e DEBUG_OBJECTS_FREE \
      -e DEBUG_OBJECTS_TIMERS \
      -e DEBUG_OBJECTS_WORK \
      -e DEBUG_OBJECTS_RCU_HEAD \
      --set-val FRAME_WARN 2048
    ;;
  race)
    "$src/scripts/config" --file "$out/.config" \
      -e EXPERT \
      -e DEBUG_KERNEL \
      -d KASAN \
      -e KCSAN \
      -e PROVE_LOCKING \
      --set-val FRAME_WARN 4096
    ;;
  *)
    echo "unknown REWRITE_BUILD_PROFILES entry: $profile" >&2
    exit 2
    ;;
  esac
}

require_config() {
  local out="$1"
  local symbol="$2"

  if ! grep -qx "CONFIG_${symbol}=y" "$out/.config"; then
    echo "required config did not resolve to y: CONFIG_${symbol}" >&2
    echo "Relevant config lines:" >&2
    grep -E "CONFIG_(ARCH_ROCKCHIP|VSI_IOMMU|ROCKCHIP_(IOMMU|.*REWRITE)|ROCKCHIP_MPP_SERVICE|ROCKCHIP_MULTI_RGA|VIDEO_ROCKCHIP_RGA|KUNIT|KASAN|KCSAN|FAULT_INJECTION|FAILSLAB|FAIL_PAGE_ALLOC|PROVE_LOCKING|DEBUG_KERNEL|EXPERT|DEBUG_OBJECTS)" "$out/.config" >&2 || true
    exit 1
  fi
}

require_config_disabled() {
  local config="$1"
  local symbol="$2"

  if grep -Eq "^CONFIG_${symbol}=[ym]$" "$config"; then
    echo "required config resolved enabled: CONFIG_${symbol}" >&2
    grep -E "CONFIG_(ROCKCHIP_(MPP|RGA)_REWRITE_KUNIT_TEST|KUNIT_ALL_TESTS)" \
      "$config" >&2 || true
    exit 1
  fi
}

# The tests follow KUNIT_ALL_TESTS: on with it, off without.
check_test_defaults() {
  local src="$1"
  local out="$2"
  local config="$out/.config.test-defaults"
  local all symbol

  for all in e d; do
    cp "$out/.config" "$config"
    "$src/scripts/config" --file "$config" \
      -e ARCH_ROCKCHIP \
      -d ROCKCHIP_MPP_SERVICE \
      -d ROCKCHIP_MULTI_RGA \
      -d VIDEO_ROCKCHIP_RGA \
      -e KUNIT \
      "-$all" KUNIT_ALL_TESTS \
      -e ROCKCHIP_MPP_REWRITE \
      -u ROCKCHIP_MPP_REWRITE_KUNIT_TEST \
      -e ROCKCHIP_RGA_REWRITE \
      -u ROCKCHIP_RGA_REWRITE_KUNIT_TEST
    make -C "$src" O="$out" ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE" \
      KCONFIG_CONFIG="$config" olddefconfig >/dev/null
    for symbol in KUNIT ROCKCHIP_MPP_REWRITE ROCKCHIP_RGA_REWRITE; do
      if ! grep -qx "CONFIG_${symbol}=y" "$config"; then
        echo "test default proof lost required parent: CONFIG_${symbol}" >&2
        exit 1
      fi
    done
    for symbol in KUNIT_ALL_TESTS ROCKCHIP_MPP_REWRITE_KUNIT_TEST \
                  ROCKCHIP_RGA_REWRITE_KUNIT_TEST; do
      if [ "$all" = d ]; then
        require_config_disabled "$config" "$symbol"
      elif ! grep -qx "CONFIG_${symbol}=y" "$config"; then
        echo "KUNIT_ALL_TESTS=y leaves it off: CONFIG_${symbol}" >&2
        exit 1
      fi
    done
  done
}

configure_tree() {
  local label="$1"
  local tree="$2"
  local src="$3"
  local out="$4"
  local profile="$5"
  local base_config="$tree/.config"

  if [ -f "$base_config" ]; then
    cp "$base_config" "$out/.config"
    echo "[$label] config: copied $base_config"
  else
    echo "[$label] config: make defconfig"
    make -C "$src" O="$out" ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE" defconfig
  fi

  check_test_defaults "$src" "$out"
  set_rewrite_config "$src" "$out"
  set_profile_config "$src" "$out" "$profile"
  make -C "$src" O="$out" ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE" olddefconfig

  require_config "$out" ARCH_ROCKCHIP
  require_config "$out" ROCKCHIP_IOMMU
  require_config "$out" VSI_IOMMU
  require_config "$out" ROCKCHIP_MPP_REWRITE
  require_config "$out" ROCKCHIP_RGA_REWRITE

  case "$profile" in
  normal)
    require_config "$out" ROCKCHIP_MPP_REWRITE_KUNIT_TEST
    require_config "$out" ROCKCHIP_RGA_REWRITE_KUNIT_TEST
    ;;
  test-disabled | sparse)
    require_config_disabled "$out/.config" KUNIT
    require_config_disabled "$out/.config" ROCKCHIP_MPP_REWRITE_KUNIT_TEST
    require_config_disabled "$out/.config" ROCKCHIP_RGA_REWRITE_KUNIT_TEST
    ;;
  memory)
    require_config "$out" ROCKCHIP_MPP_REWRITE_KUNIT_TEST
    require_config "$out" ROCKCHIP_RGA_REWRITE_KUNIT_TEST
    require_config "$out" KASAN
    require_config "$out" FAULT_INJECTION
    require_config "$out" FAILSLAB
    require_config "$out" FAIL_PAGE_ALLOC
    require_config "$out" FAULT_INJECTION_USERCOPY
    require_config "$out" DEBUG_OBJECTS
    require_config "$out" DEBUG_OBJECTS_FREE
    require_config "$out" DEBUG_OBJECTS_TIMERS
    require_config "$out" DEBUG_OBJECTS_WORK
    require_config "$out" DEBUG_OBJECTS_RCU_HEAD
    ;;
  race)
    require_config "$out" ROCKCHIP_MPP_REWRITE_KUNIT_TEST
    require_config "$out" ROCKCHIP_RGA_REWRITE_KUNIT_TEST
    require_config "$out" KCSAN
    require_config "$out" PROVE_LOCKING
    ;;
  esac
}

# The driver functions that some of the given objects use and none of them has.
undefined_symbols() {
  "${CROSS_COMPILE}nm" "$@" | awk '
    $1 == "U" { used[$2] }
    NF == 3 && $2 ~ /[A-Z]/ { defined[$3] }
    END { for (s in used) if (s ~ /^rk_(mpp|rga[23]?)_/ && !(s in defined)) print s }'
}

# The warnings and errors in a sparse log. Sparse does not know that guard()
# unlocks, so it finds the locks unbalanced in every function that uses one.
sparse_complaints() {
  local line

  while IFS= read -r line; do
    if [[ $line =~ ^([^:]+):.*"context imbalance in '"([a-z0-9_]+) ]] &&
       sed -nE "/^([[:alpha:]].*[ *])?${BASH_REMATCH[2]}\(/,/^}/p" "${BASH_REMATCH[1]}" |
         grep 'guard(' >/dev/null; then
      continue
    fi
    echo "$line"
  done < <(grep -E 'warning:|error:' "$1")
}

# "make" also succeeds if it did not run sparse at all, and after an error sparse
# says no more about that file.
check_sparse_log() {
  local src="$1"
  local log="$2"
  local complaints
  local dir
  local file

  complaints="$(sparse_complaints "$log")"
  if [ -n "$complaints" ]; then
    printf '%s\nsparse has complaints; see %s\n' "$complaints" "$log" >&2
    exit 1
  fi
  for dir in "${DRIVER_DIRS[@]}"; do
    for file in "$src/$dir"*.c; do
      [[ $file = *_kunit.c ]] && continue
      if ! grep -qE "^ +CHECK +.*/${file##*/}\$" "$log"; then
        echo "sparse did not check ${file#"$src/"}; see $log" >&2
        exit 1
      fi
    done
  done
}

# Nothing here is linked, so a file that the Makefile forgets and a function that
# no file has would not show. The driver files must do without the test files.
check_objects() {
  local src="$1"
  local out="$2"
  local profile="$3"
  local dir
  local file
  local undefined
  local -a objects
  local -a driver

  for dir in "${DRIVER_DIRS[@]}"; do
    for file in "$src/$dir"*.c; do
      [[ $profile = @(test-disabled|sparse) && $file = *_kunit.c ]] && continue
      file="${file#"$src/"}"
      if [ ! -f "$out/${file%.c}.o" ]; then
        echo "not built: $file" >&2
        exit 1
      fi
    done
    objects=("$out/$dir"*.o)
    driver=()
    for file in "${objects[@]}"; do
      [[ $file = *_kunit.o ]] || driver+=("$file")
    done
    undefined="$( { undefined_symbols "${driver[@]}"
      undefined_symbols "${objects[@]}"; } | sort -u)"
    if [ -n "$undefined" ]; then
      printf 'no file of %s has:\n%s\n' "$dir" "$undefined" >&2
      exit 1
    fi
  done
}

verify_abi_static_assert() {
  local src="$1"
  local out="$2"
  local log="$3"
  local dir="${DRIVER_DIRS[0]}"
  local -a sources

  mapfile -t sources < <(grep -rlE '^#define RK_MPP_MSG_V1_ABI_SIZE[[:space:]]+24$' "$src/$dir")
  if [ "${#sources[@]}" != 1 ]; then
    echo "expected one definition of RK_MPP_MSG_V1_ABI_SIZE, not ${#sources[@]}" >&2
    exit 1
  fi
  sed -i -E 's/^(#define RK_MPP_MSG_V1_ABI_SIZE[[:space:]]+)24$/\125/' "${sources[0]}"
  if make -C "$src" O="$out" ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE" \
    -j "$JOBS" "$dir" >"$log" 2>&1; then
    echo "deliberate MPP ABI mutation unexpectedly compiled" >&2
    exit 1
  fi
  if ! grep -Eiq 'static assertion failed|static_assert' "$log"; then
    echo "MPP ABI mutation failed for an unexpected reason; see $log" >&2
    exit 1
  fi
  echo "PASS: deliberate MPP ABI mutation failed at compile time"
}

run_kunit_profile() {
  local label="$1"
  local tree="$2"
  local commit

  commit="$(git -C "$tree" rev-parse --short=12 HEAD)"
  echo "[$label/kunit-run] source: $tree @ $commit"
  # The script exports HEAD itself, so a dirty worktree cannot leak in.  It
  # keeps one build directory per branch, shared with by-hand runs, so the
  # gate is incremental after the first build of a line.
  JOBS="$JOBS" bash "$TEST_DIR/rewrite-kunit-qemu.sh" "$tree"
  echo "[$label/kunit-run] PASS: every KUnit suite ran clean at $commit"
}

build_one_profile() {
  local label="$1"
  local tree="$2"
  local profile="$3"
  local commit
  local profile_tmp
  local src
  local out
  local log
  local -a targets=("${TARGETS[@]}")
  local -a check=()

  check_clean_tree "$tree"
  if [ "$profile" = kunit-run ]; then
    run_kunit_profile "$label" "$tree"
    return
  fi
  if [ "$profile" = sparse ]; then
    [ "$label" = 6.18 ] || {
      echo "the sparse profile is for 6.18 only" >&2
      exit 2
    }
    need_tool "$SPARSE"
  fi
  commit="$(git -C "$tree" rev-parse --short=12 HEAD)"
  mkdir -p "$REWRITE_BUILD_TMP_ROOT"
  profile_tmp="$(mktemp -d "$REWRITE_BUILD_TMP_ROOT/rkcompat-rewrite-build.$label.$profile.XXXXXX")"
  tmp_root="$profile_tmp"
  src="$profile_tmp/src"
  out="$profile_tmp/out"
  log="$profile_tmp/build.log"

  mkdir -p "$src" "$out"
  echo "[$label/$profile] source: $tree @ $commit"
  git -C "$tree" archive --format=tar HEAD | tar -C "$src" -xf -

  configure_tree "$label/$profile" "$tree" "$src" "$out" "$profile"

  if [ "$profile" = sparse ]; then
    targets=("${DRIVER_DIRS[@]}")
    make -C "$src" O="$out" ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE" \
      -j "$JOBS" prepare
    # C=1 checks what is compiled: after "prepare", only the drivers.
    check=(C=1 CHECK="$SPARSE")
  fi
  echo "[$label/$profile] build: ${targets[*]}"
  make -C "$src" O="$out" ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE" \
    -j "$JOBS" "${check[@]}" "${targets[@]}" 2>&1 | tee "$log"

  if [ "$profile" = sparse ]; then
    check_sparse_log "$src" "$log"
  elif [ "$FAIL_ON_WARNING" = 1 ] && grep -i "warning:" "$log"; then
    echo "[$label/$profile] build completed but emitted warnings; see $log" >&2
    exit 1
  fi
  check_objects "$src" "$out" "$profile"

  if [ "$VERIFY_ABI_STATIC_ASSERT" = 1 ]; then
    if [ "$profile" != test-disabled ]; then
      echo "VERIFY_ABI_STATIC_ASSERT=1 requires the test-disabled profile" >&2
      exit 2
    fi
    verify_abi_static_assert "$src" "$out" "$profile_tmp/abi-mutation.log"
  fi

  echo "[$label/$profile] PASS: clean rewrite object build at $commit"
  if [ "$KEEP_TMP" = 1 ]; then
    echo "[$label/$profile] kept source: $src"
    echo "[$label/$profile] kept output: $out"
    echo "[$label/$profile] kept log:    $log"
  else
    rm -rf "$profile_tmp"
    tmp_root=
  fi
}

build_one() {
  local label="$1"
  local tree="$2"
  local profile

  for profile in $REWRITE_BUILD_PROFILES; do
    build_one_profile "$label" "$tree" "$profile"
  done
}

main() {
  local which="${1:-all}"

  if [ "$which" = "-h" ] || [ "$which" = "--help" ]; then
    usage
    exit 0
  fi

  need_tool git
  need_tool tar
  need_tool make
  need_tool grep

  case "$which" in
  audit)
    check_sources "$KERNEL_6_18" "$KERNEL_MAINLINE"
    ;;
  6.18)
    check_sources "$KERNEL_6_18"
    build_one "6.18" "$KERNEL_6_18"
    ;;
  mainline)
    check_sources "$KERNEL_MAINLINE"
    build_one "mainline" "$KERNEL_MAINLINE"
    ;;
  all)
    check_sources "$KERNEL_6_18" "$KERNEL_MAINLINE"
    build_one "6.18" "$KERNEL_6_18"
    build_one "mainline" "$KERNEL_MAINLINE"
    ;;
  *)
    usage >&2
    exit 2
    ;;
  esac
}

main "$@"
