#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yi Ding
# SPDX-License-Identifier: GPL-2.0-only
# Install a pre-commit hook into the rewrite kernel repo. It blocks a commit whose
# rewrite drivers do not register exactly the KUnit cases that the tracked
# rewrite-kunit-manifest.tsv lists.
#
# Kernel commit 1115e0c added five cases without the manifest, and a debug kernel
# failed its boot gate days later for that alone. The kernel trees are linked
# worktrees of one repo, so one hook in the shared hooks directory covers all.
#
# Idempotent. Re-run after moving the repos to refresh the baked paths.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERIFIER="$(cd "$HERE/../tests" && pwd)/rewrite-kunit-manifest.py"

KERNEL_TREE=${KERNEL_TREE:-"$HERE/../../../rock-5b/kernel/linux-6.18-rkvenc"}
if [ ! -d "$KERNEL_TREE/.git" ] && [ ! -f "$KERNEL_TREE/.git" ]; then
	echo "install-kernel-hooks: not a kernel worktree: $KERNEL_TREE" >&2
	echo "  set KERNEL_TREE=/path/to/a/rewrite/worktree" >&2
	exit 1
fi
[ -r "$VERIFIER" ] || { echo "missing verifier: $VERIFIER" >&2; exit 1; }

COMMON_DIR=$(git -C "$KERNEL_TREE" rev-parse --git-common-dir)
case "$COMMON_DIR" in
	/*) ;;
	*) COMMON_DIR="$KERNEL_TREE/$COMMON_DIR" ;;
esac
HOOK_DIR="$COMMON_DIR/hooks"
HOOK="$HOOK_DIR/pre-commit"
mkdir -p "$HOOK_DIR"

if [ -e "$HOOK" ] && ! grep -q 'rewrite-kunit-manifest guard' "$HOOK" 2>/dev/null; then
	echo "install-kernel-hooks: a foreign pre-commit hook already exists:" >&2
	echo "  $HOOK" >&2
	echo "  Refusing to overwrite. Merge the guard below by hand." >&2
	exit 1
fi

cat > "$HOOK" <<EOF
#!/usr/bin/env bash
# rewrite-kunit-manifest guard, written by rock-5b-ysp install-kernel-hooks.sh.
# Run that again after moving the repos.
set -euo pipefail

VERIFIER="$VERIFIER"
DIRS=(drivers/video/rockchip/mpp-rewrite drivers/video/rockchip/rga-rewrite)

git diff --cached --quiet -- "\${DIRS[@]}" && exit 0

# Look at what is staged, not at the working tree.
tmp=\$(mktemp -d "\${TMPDIR:-/var/tmp}/kunit-precommit.XXXXXX")
trap 'rm -rf "\$tmp"' EXIT
git ls-files -z -- "\${DIRS[@]}" | git checkout-index --prefix="\$tmp/" -z --stdin

if ! python3 "\$VERIFIER" "\$tmp"; then
	echo "pre-commit: the drivers and the KUnit manifest of ysp differ." >&2
	echo "  Update it with \$VERIFIER --update TREE" >&2
	echo "  and commit both sides together. --no-verify skips this check." >&2
	exit 1
fi
EOF
chmod +x "$HOOK"
echo "installed rewrite-kunit-manifest pre-commit guard:"
echo "  hook:     $HOOK"
echo "  verifier: $VERIFIER"
echo "  covers every worktree sharing $COMMON_DIR"
