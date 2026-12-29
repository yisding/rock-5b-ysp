#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yi Ding
# SPDX-License-Identifier: GPL-2.0-only
# Require the booted rewrite KUnit suites to be present and completely green.
set -euo pipefail

TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd "$TEST_DIR/../.." && pwd)
# shellcheck source=suite-common.sh disable=SC1091
source "$TEST_DIR/suite-common.sh"

KUNIT_DEBUGFS_ROOT=${KUNIT_DEBUGFS_ROOT:-/sys/kernel/debug/kunit}
# Suite names only: the expected case list comes from the manifest, so a count
# cannot drift away from it. A legacy "suite:count" entry is accepted and the
# count ignored, for callers pinned to an older invocation.
KUNIT_REQUIRED_SUITES=${KUNIT_REQUIRED_SUITES:-"rk_mpp_rewrite rockchip-rga-rewrite"}
KUNIT_MANIFEST=${KUNIT_MANIFEST:-"$TEST_DIR/rewrite-kunit-manifest.tsv"}
KUNIT_REPORT=${KUNIT_REPORT:-}
KUNIT_DMESG_SOURCE=${KUNIT_DMESG_SOURCE:-}
# Mainline has no debug_locks sysctl; the live value is the "debug_locks:"
# row of /proc/lockdep_stats (root-readable, like the KUnit debugfs results).
KUNIT_DEBUG_LOCKS_FILE=${KUNIT_DEBUG_LOCKS_FILE:-/proc/lockdep_stats}
# Unset: required unless the booted config is a production one, see below.
KUNIT_REQUIRE_LOCKDEP=${KUNIT_REQUIRE_LOCKDEP:-}
KUNIT_DMESG_REPORT=${KUNIT_DMESG_REPORT:-}
KUNIT_INTERVAL_REPORT=${KUNIT_INTERVAL_REPORT:-}
KUNIT_FATAL_REPORT=${KUNIT_FATAL_REPORT:-}
KUNIT_KERNEL_RELEASE=${KUNIT_KERNEL_RELEASE:-$(uname -r)}
KUNIT_KERNEL_VERSION=${KUNIT_KERNEL_VERSION:-$(uname -v)}
KUNIT_SOURCE_COMMIT=${KUNIT_SOURCE_COMMIT:-}
KUNIT_EXPECTED_SOURCE_COMMIT=${KUNIT_EXPECTED_SOURCE_COMMIT:-}
KUNIT_CONFIG_FILE=${KUNIT_CONFIG_FILE:-"/boot/config-$KUNIT_KERNEL_RELEASE"}
KUNIT_PACKAGE_ID=${KUNIT_PACKAGE_ID:-}
# A PPA kernel has no commit in its uname. These tie it to one instead.
KUNIT_RUNNING_NOTES=${KUNIT_RUNNING_NOTES:-/sys/kernel/notes}
KUNIT_IMAGE_FILE=${KUNIT_IMAGE_FILE:-"/boot/vmlinuz-$KUNIT_KERNEL_RELEASE"}
KUNIT_PACKAGE_PINS=${KUNIT_PACKAGE_PINS:-"$REPO_ROOT/packaging/ppa/build-source-packages.sh"}
KUNIT_CONFIG_SHA256=

if [ -n "$KUNIT_REPORT" ]; then
	report_base=${KUNIT_REPORT%.tsv}
	KUNIT_DMESG_REPORT=${KUNIT_DMESG_REPORT:-"$report_base-dmesg-scan.tsv"}
	KUNIT_INTERVAL_REPORT=${KUNIT_INTERVAL_REPORT:-"$report_base-journal.txt"}
	KUNIT_FATAL_REPORT=${KUNIT_FATAL_REPORT:-"$report_base-fatal.txt"}
fi

write_result()
{
	local row=$1

	printf "%b\n" "$row"
	if [ -n "$KUNIT_REPORT" ]; then
		printf "%b\n" "$row" >> "$KUNIT_REPORT"
	fi
}

check_suite()
{
	local spec=$1
	local suite=${spec%%:*}
	local expected
	local results="$KUNIT_DEBUGFS_ROOT/$suite/results"
	local row
	local status=0
	local manifest_names
	local names
	local actual_hash
	local manifest_hash

	# The manifest names every case in registration order; the expected
	# count is derived from it rather than asserted alongside it.
	manifest_names=$(mktemp "${TMPDIR:-$REPO_ROOT}/.rewrite-kunit-manifest.XXXXXX")
	awk -F '\t' -v suite="$suite" '$1 == suite { print $3 }' \
		"$KUNIT_MANIFEST" > "$manifest_names"
	expected=$(wc -l < "$manifest_names" | tr -d '[:space:]')
	if [ "$expected" = 0 ]; then
		echo "missing KUnit manifest entries for suite: $suite" >&2
		rm -f "$manifest_names"
		return 2
	fi
	manifest_hash=$(sha256sum "$manifest_names" | awk '{ print $1 }')

	# debugfs files can report st_size == 0 while returning data when read.
	# Test access, then let the KTAP parser reject empty or malformed content.
	if [ ! -r "$results" ]; then
		echo "missing or unreadable KUnit results for $suite: $results" >&2
		write_result "$suite\t$expected\tmissing\tmissing\tmissing\tmissing\tmissing\tfail\t$KUNIT_KERNEL_RELEASE\t$KUNIT_SOURCE_COMMIT\t$KUNIT_CONFIG_SHA256\t$KUNIT_PACKAGE_ID\t$manifest_hash"
		rm -f "$manifest_names"
		return 1
	fi

	names=$(mktemp "${TMPDIR:-$REPO_ROOT}/.rewrite-kunit-names.XXXXXX")
	if row=$(awk -v suite="$suite" -v expected="$expected" \
		-v names="$names" '
	BEGIN {
		plan = -1;
		cases = 0;
		failed = 0;
		skipped = 0;
		summary = "missing";
	}
	/^    1\.\.[0-9]+[[:space:]]*$/ {
		value = $0;
		sub(/^    1\.\./, "", value);
		sub(/[[:space:]]+$/, "", value);
		plan = value + 0;
	}
	# KTAP makes the "- " description separator optional and the kernel
	# KUnit runner never emits it ("    ok 1 case_name").
	/^    (ok|not ok) [0-9]+ (- )?[^ ]/ {
		cases++;
		number = $0;
		sub(/^    (ok|not ok) /, "", number);
		sub(/ .*/, "", number);
		if (number + 0 != cases)
			sequence_bad = 1;
		name = $0;
		sub(/^    (ok|not ok) [0-9]+ (- )?/, "", name);
		sub(/[[:space:]]+# (SKIP|TODO).*$/, "", name);
		if (name == "" || seen_name[name]++)
			sequence_bad = 1;
		print name > names;
		if ($0 ~ /^    not ok /)
			failed++;
		if ($0 ~ /# SKIP([[:space:]]|$)/)
			skipped++;
	}
	$1 == "ok" && $2 == 1 && $3 == suite {
		summary = "ok";
	}
	$1 == "not" && $2 == "ok" && $3 == 1 && $4 == suite {
		summary = "not-ok";
	}
	END {
		close(names);
		verdict = (plan == expected && cases == expected && failed == 0 &&
		           skipped == 0 && summary == "ok" &&
			   !sequence_bad) ? "pass" : "fail";
		printf "%s\t%d\t%d\t%d\t%d\t%d\t%s\t%s", suite, expected,
		       plan, cases, failed, skipped, summary, verdict;
		exit verdict == "pass" ? 0 : 1;
	}
	' "$results"); then
		status=0
	else
		status=$?
	fi
	actual_hash=$(sha256sum "$names" | awk '{ print $1 }')
	# Report which cases the boot ran that the manifest does not list, and
	# which it lists that never ran. A bare hash mismatch told an operator
	# only that something moved, which is how a stale manifest survived for
	# days in the 2026-07-30 false-red.
	if ! cmp -s "$manifest_names" "$names"; then
		status=1
		row="${row%$'\t'*}"$'\tfail'
		echo "KUnit case list differs from the manifest: $suite" >&2
		comm -13 <(sort "$manifest_names") <(sort "$names") |
			sed 's/^/  ran but not in the manifest: + /' >&2
		comm -23 <(sort "$manifest_names") <(sort "$names") |
			sed 's/^/  in the manifest but did not run: - /' >&2
		if cmp -s <(sort "$manifest_names") <(sort "$names"); then
			echo "  same cases, different execution order" >&2
		fi
	fi
	rm -f "$names" "$manifest_names"
	write_result "$row\t$KUNIT_KERNEL_RELEASE\t$KUNIT_SOURCE_COMMIT\t$KUNIT_CONFIG_SHA256\t$KUNIT_PACKAGE_ID\t$actual_hash"
	return "$status"
}

# The commit build-source-packages.sh pins for the installed kernel package.
# Prints nothing when the pins have moved on from the installed version.
package_source_commit()
{
	local version=${KUNIT_PACKAGE_ID#*=}

	awk -F ':-|}' -v version="${version%-*}" '
		/^KERNEL_[A-Z0-9_]+_COMMIT=/ {
			sub(/_COMMIT=.*/, "", $1);
			commit[$1] = $2;
		}
		/^KERNEL_[A-Z0-9_]+_UPSTREAM_VERSION=/ && $2 == version {
			sub(/_UPSTREAM_VERSION=.*/, "", $1);
			print commit[$1];
			exit;
		}
	' "$KUNIT_PACKAGE_PINS"
}

# Successive PPA kernels share a release and a fixed build timestamp, so an
# upgraded package that has not been booted yet looks like the running kernel.
# The build notes (GNU build ID) do differ, and the image embeds them.
running_kernel_is_installed_image()
{
	python3 -I - "$KUNIT_RUNNING_NOTES" "$KUNIT_IMAGE_FILE" <<-'EOF'
		import pathlib, sys
		notes, image = (pathlib.Path(p).read_bytes() for p in sys.argv[1:])
		sys.exit(0 if notes and notes in image else 1)
	EOF
}

check_identity()
{
	local package_name
	local release_commit
	local packaged_commit

	if [ -z "$KUNIT_PACKAGE_ID" ] &&
		command -v dpkg-query >/dev/null 2>&1; then
		package_name=$(dpkg-query -S "/boot/vmlinuz-$KUNIT_KERNEL_RELEASE" \
			2>/dev/null | awk -F ': ' 'NR == 1 { print $1 }')
		if [ -n "$package_name" ]; then
			KUNIT_PACKAGE_ID=$(dpkg-query -W -f='${Package}=${Version}' \
				"$package_name" 2>/dev/null || :)
		fi
		if [ -z "$KUNIT_PACKAGE_ID" ]; then
			KUNIT_PACKAGE_ID=$(dpkg-query -W -f='${Package}=${Version}' \
				"linux-image-$KUNIT_KERNEL_RELEASE" 2>/dev/null || :)
		fi
	fi
	if [ -z "$KUNIT_PACKAGE_ID" ]; then
		echo "missing installed-kernel package identity for KUnit evidence" >&2
		return 1
	fi
	packaged_commit=$(package_source_commit)

	if [ -z "$KUNIT_SOURCE_COMMIT" ]; then
		release_commit=$(printf "%s\n" "$KUNIT_KERNEL_RELEASE" |
			sed -n 's/.*-g\([0-9a-fA-F]\{12,40\}\)\([.-].*\)\?$/\1/p')
		if [ -z "$release_commit" ]; then
			# The ysp-build-stamp extension appends " (g<sha>)" to the
			# build timestamp (`uname -v`) instead of the release
			# string, which Armbian's deb packaging derives
			# independently and rejects when diverged. Accept the old
			# unparenthesized form so already-built evidence remains valid.
			release_commit=$(printf "%s\n" "$KUNIT_KERNEL_VERSION" |
				sed -n \
					-e 's/.* g\([0-9a-fA-F]\{12,40\}\)$/\1/p' \
					-e 's/.* (g\([0-9a-fA-F]\{12,40\}\))$/\1/p')
		fi
		KUNIT_SOURCE_COMMIT=$(printf "%s" "$release_commit" |
			tr 'A-F' 'a-f')
		KUNIT_SOURCE_COMMIT=${KUNIT_SOURCE_COMMIT:-$packaged_commit}
	fi
	if ! grep -Eq '^[0-9a-f]{12,40}$' <<< "$KUNIT_SOURCE_COMMIT"; then
		echo "missing or invalid KUnit source commit identity: uname carries none and $KUNIT_PACKAGE_PINS does not pin $KUNIT_PACKAGE_ID" >&2
		return 1
	fi
	if [ -n "$KUNIT_EXPECTED_SOURCE_COMMIT" ] &&
		case "$KUNIT_SOURCE_COMMIT" in
		"$KUNIT_EXPECTED_SOURCE_COMMIT"|"$KUNIT_EXPECTED_SOURCE_COMMIT"*) false ;;
		*) true ;;
		esac; then
		echo "booted KUnit source commit does not match expected commit" >&2
		return 1
	fi
	case "$KUNIT_KERNEL_RELEASE $KUNIT_KERNEL_VERSION" in
	*"g${KUNIT_SOURCE_COMMIT}"*|*"g${KUNIT_SOURCE_COMMIT:0:12}"*)
		;;
	*)
		if [[ "$packaged_commit" != "$KUNIT_SOURCE_COMMIT"* ]]; then
			echo "kernel identity is not bound to KUnit source commit: $KUNIT_KERNEL_RELEASE / $KUNIT_KERNEL_VERSION / $KUNIT_PACKAGE_ID" >&2
			return 1
		fi
		if ! running_kernel_is_installed_image; then
			echo "running kernel is not the installed $KUNIT_PACKAGE_ID; reboot into it first" >&2
			return 1
		fi
		;;
	esac
	if [ ! -r "$KUNIT_CONFIG_FILE" ]; then
		echo "missing booted kernel config for KUnit evidence: $KUNIT_CONFIG_FILE" >&2
		return 1
	fi
	KUNIT_CONFIG_SHA256=$(sha256sum "$KUNIT_CONFIG_FILE" | awk '{ print $1 }')
	# A production build has no lockdep to lose. Every debug or sanitizer
	# build must still have it alive.
	if [ -z "$KUNIT_REQUIRE_LOCKDEP" ]; then
		KUNIT_REQUIRE_LOCKDEP=0
		if grep -Eq '^CONFIG_(LOCKDEP|KASAN|KCSAN)=y' "$KUNIT_CONFIG_FILE"; then
			KUNIT_REQUIRE_LOCKDEP=1
		fi
	fi
}

check_boot_log()
{
	local tmp_root
	local boot_log
	local interval
	local fatal
	local report
	local status=clean
	local interval_lines=0
	local fatal_lines=0
	local lockdep_state=unavailable
	local interval_status=0

	tmp_root=$(mktemp -d "${TMPDIR:-$REPO_ROOT}/.rewrite-kunit-dmesg.XXXXXX")
	boot_log="$tmp_root/boot-kernel.txt"
	interval=${KUNIT_INTERVAL_REPORT:-"$tmp_root/kunit-journal.txt"}
	fatal=${KUNIT_FATAL_REPORT:-"$tmp_root/kunit-fatal.txt"}
	report=${KUNIT_DMESG_REPORT:-"$tmp_root/kunit-dmesg-scan.tsv"}
	mkdir -p "$(dirname "$interval")" "$(dirname "$fatal")" "$(dirname "$report")"

	if [ -n "$KUNIT_DMESG_SOURCE" ]; then
		if [ ! -r "$KUNIT_DMESG_SOURCE" ]; then
			status=unavailable
			: > "$boot_log"
		else
			awk '{ print }' "$KUNIT_DMESG_SOURCE" > "$boot_log"
		fi
	elif ! dmesg > "$boot_log" 2> "$tmp_root/dmesg-error.txt"; then
		status=unavailable
		: > "$boot_log"
	fi

	if awk '
		/KTAP version 1[[:space:]]*$/ {
			ktap = $0;
			saw_ktap = 1;
			next;
		}
		saw_ktap && /1\.\.[0-9]+[[:space:]]*$/ {
			print ktap;
			print;
			capture = 1;
			saw_ktap = 0;
			next;
		}
		capture {
			print;
		}
		capture &&
		/(ok|not ok)[[:space:]]+2[[:space:]]+rockchip-rga-rewrite([[:space:]]|$)/ {
			complete = 1;
			exit;
		}
		END {
			exit capture && complete ? 0 : 2;
		}
	' "$boot_log" > "$interval"; then
		:
	else
		interval_status=$?
		status=unavailable
	fi

	# The interval is mostly the suites' own KTAP rows, and passing case
	# names legitimately contain fatal-looking tokens (the iommu-fault
	# generation/match cases). Scan only non-KTAP lines: a real KASAN/BUG/
	# WARNING/lockdep report never renders as a version, plan, result, or
	# "#" diagnostic row. Failed cases are gated by the debugfs KTAP parse.
	grep -avE '^(\[[^][]*\] ?)?[[:space:]]*(KTAP version [0-9]+|[0-9]+\.\.[0-9]+|(not )?ok [0-9]+([[:space:]]|$)|# )' \
		"$interval" | suite_dmesg_mask_release "$KUNIT_KERNEL_RELEASE" |
		grep -aiE "$SUITE_DMESG_FATAL_RE" > "$fatal" || :
	if [ -s "$fatal" ]; then
		status=fatal
	fi

	if [ -r "$KUNIT_DEBUG_LOCKS_FILE" ]; then
		lockdep_state=$(awk '
			NR == 1 && /^[01][[:space:]]*$/ { print $1; found = 1; exit }
			$1 == "debug_locks:" { print $2; found = 1; exit }
			END { if (!found) print "unavailable" }
		' "$KUNIT_DEBUG_LOCKS_FILE")
	fi
	if [ "$KUNIT_REQUIRE_LOCKDEP" = "1" ] &&
		[ "$lockdep_state" != "1" ]; then
		status=lockdep-disabled
	fi

	interval_lines=$(wc -l < "$interval" | tr -d '[:space:]')
	fatal_lines=$(wc -l < "$fatal" | tr -d '[:space:]')
	{
		printf "field\tvalue\n"
		printf "status\t%s\n" "$status"
		printf "interval_status\t%s\n" "$interval_status"
		printf "interval_lines\t%s\n" "$interval_lines"
		printf "fatal_lines\t%s\n" "$fatal_lines"
		printf "lockdep_state\t%s\n" "$lockdep_state"
		printf "kernel_release\t%s\n" "$KUNIT_KERNEL_RELEASE"
		printf "kernel_version\t%s\n" "$KUNIT_KERNEL_VERSION"
		printf "source_commit\t%s\n" "$KUNIT_SOURCE_COMMIT"
		printf "config_sha256\t%s\n" "$KUNIT_CONFIG_SHA256"
		printf "package_id\t%s\n" "$KUNIT_PACKAGE_ID"
		printf "fatal_regex\t%s\n" "$SUITE_DMESG_FATAL_RE"
	} > "$report"

	rm -rf "$tmp_root"
	if [ "$status" != clean ]; then
		printf "rewrite KUnit boot-log check failed: status=%s interval=%s fatal=%s lockdep=%s report=%s\n" \
			"$status" "$interval_lines" "$fatal_lines" "$lockdep_state" \
			"$KUNIT_DMESG_REPORT" >&2
		return 1
	fi
	printf "rewrite KUnit boot-log check passed: interval=%s lockdep=%s\n" \
		"$interval_lines" "$lockdep_state"
}

selftest()
{
	local tmp_root
	local suite
	local count
	local i
	local mpp_count
	local -a packaged

	tmp_root=$(mktemp -d "${TMPDIR:-$REPO_ROOT}/.rewrite-kunit-check.XXXXXX")
	trap 'rm -rf "$tmp_root"' RETURN
	KUNIT_DMESG_SOURCE="$tmp_root/boot-kernel.txt"
	KUNIT_DEBUG_LOCKS_FILE="$tmp_root/debug_locks"
	KUNIT_KERNEL_RELEASE=6.18.0-rewrite-g0123456789ab
	KUNIT_KERNEL_VERSION="#1 SMP selftest"
	KUNIT_SOURCE_COMMIT=0123456789abcdef0123456789abcdef01234567
	KUNIT_EXPECTED_SOURCE_COMMIT=0123456789ab
	KUNIT_CONFIG_FILE="$tmp_root/config"
	KUNIT_PACKAGE_ID=linux-image-test=1
	KUNIT_MANIFEST="$tmp_root/manifest.tsv"
	export KUNIT_DMESG_SOURCE KUNIT_DEBUG_LOCKS_FILE KUNIT_KERNEL_RELEASE
	export KUNIT_KERNEL_VERSION
	export KUNIT_SOURCE_COMMIT KUNIT_EXPECTED_SOURCE_COMMIT KUNIT_CONFIG_FILE
	export KUNIT_PACKAGE_ID KUNIT_MANIFEST
	printf "1\n" > "$KUNIT_DEBUG_LOCKS_FILE"
	printf "CONFIG_KUNIT=y\nCONFIG_LOCKDEP=y\n" > "$KUNIT_CONFIG_FILE"
	printf "# suite\tordinal\tcase_name\n" > "$KUNIT_MANIFEST"

	for spec in $KUNIT_REQUIRED_SUITES; do
		suite=${spec%%:*}
		# The selftest picks its own case count; the production manifest
		# derives it from the tracked case list.
		count=3
		if [ "$suite" = rk_mpp_rewrite ]; then
			mpp_count=$count
		fi
		mkdir -p "$tmp_root/$suite"
		names="$tmp_root/$suite/names"
		{
			printf "KTAP version 1\n1..1\n"
			printf "    KTAP version 1\n"
			printf "    # Subtest: %s\n" "$suite"
			printf "    1..%s\n" "$count"
			# Real KUnit KTAP result rows carry no "- " separator.
			for i in $(seq 1 "$count"); do
				printf "    ok %s case_%s\n" "$i" "$i"
				printf "case_%s\n" "$i" >> "$names"
				printf "%s\t%s\tcase_%s\n" "$suite" "$i" "$i" \
					>> "$KUNIT_MANIFEST"
			done
			printf "ok 1 %s\n" "$suite"
		} > "$tmp_root/$suite/results"
	done
	{
		printf "[    1.000000] KTAP version 1\n"
		printf "[    1.000001] 1..2\n"
		printf "[    1.000002] WARNING: suite init poisoned the boot\n"
		printf "[    1.000003]     # Subtest: rk_mpp_rewrite\n"
		printf "[    1.000004] ok 1 rk_mpp_rewrite\n"
		printf "[    1.000005]     # Subtest: rockchip-rga-rewrite\n"
		printf "[    1.000006] ok 2 rockchip-rga-rewrite\n"
	} > "$KUNIT_DMESG_SOURCE"

	if KUNIT_DEBUGFS_ROOT="$tmp_root" KUNIT_REPORT="$tmp_root/result.tsv" \
		"$0" >/dev/null 2>&1; then
		echo "pre-subtest fatal KUnit interval unexpectedly passed" >&2
		return 1
	fi
	sed -i '/WARNING: suite init poisoned the boot/d' "$KUNIT_DMESG_SOURCE"
	KUNIT_DEBUGFS_ROOT="$tmp_root" KUNIT_REPORT="$tmp_root/result.tsv" \
		"$0" >/dev/null
	if ! KUNIT_SOURCE_COMMIT='' \
		KUNIT_KERNEL_RELEASE=6.18.0-rewrite \
		KUNIT_KERNEL_VERSION='#1 SMP selftest (g0123456789ab)' \
		KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "parenthesized uname -v source identity unexpectedly failed" >&2
		return 1
	fi
	if ! KUNIT_SOURCE_COMMIT='' \
		KUNIT_KERNEL_RELEASE=6.18.0-rewrite \
		KUNIT_KERNEL_VERSION='#1 SMP selftest g0123456789ab' \
		KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "legacy uname -v source identity unexpectedly failed" >&2
		return 1
	fi

	# A PPA kernel: no commit in uname, bound through its package instead.
	printf 'KERNEL_X_COMMIT="${KERNEL_X_COMMIT:-0123456789abcdef0123456789abcdef01234567}"\n' \
		> "$tmp_root/pins"
	printf 'KERNEL_X_UPSTREAM_VERSION="${KERNEL_X_UPSTREAM_VERSION:-6.18.0+rk1}"\n' \
		>> "$tmp_root/pins"
	printf 'build\0id\n1' > "$tmp_root/notes"
	printf 'Image\0build\0id\n1\0end' > "$tmp_root/image"
	packaged=(env KUNIT_SOURCE_COMMIT='' KUNIT_KERNEL_RELEASE=6.18.0-ppa
		KUNIT_PACKAGE_ID=linux-image-ppa=6.18.0+rk1-0ubuntu1
		KUNIT_PACKAGE_PINS="$tmp_root/pins"
		KUNIT_RUNNING_NOTES="$tmp_root/notes"
		KUNIT_IMAGE_FILE="$tmp_root/image" KUNIT_DEBUGFS_ROOT="$tmp_root")
	if ! "${packaged[@]}" "$0" >/dev/null 2>&1; then
		echo "pinned PPA kernel identity unexpectedly failed" >&2
		return 1
	fi
	if "${packaged[@]}" KUNIT_PACKAGE_ID=linux-image-ppa=6.18.0+rk2-0ubuntu1 \
		"$0" >/dev/null 2>&1; then
		echo "unpinned PPA kernel version unexpectedly passed" >&2
		return 1
	fi
	if "${packaged[@]}" KUNIT_EXPECTED_SOURCE_COMMIT='' \
		KUNIT_SOURCE_COMMIT=fedcba9876543210 "$0" >/dev/null 2>&1; then
		echo "commit other than the PPA pin unexpectedly passed" >&2
		return 1
	fi
	printf 'Image\0build\0id\n2\0end' > "$tmp_root/image"
	if "${packaged[@]}" "$0" >/dev/null 2>&1; then
		echo "PPA kernel upgraded but not booted unexpectedly passed" >&2
		return 1
	fi

	for artifact in result.tsv result-journal.txt result-fatal.txt \
		result-dmesg-scan.tsv; do
		if [ ! -e "$tmp_root/$artifact" ]; then
			printf "missing persisted KUnit artifact: %s\n" "$artifact" >&2
			return 1
		fi
	done
	if ! grep -q $'^status\tclean$' "$tmp_root/result-dmesg-scan.tsv"; then
		echo "persisted KUnit boot-log report was not clean" >&2
		return 1
	fi

	sed -i '0,/    ok 1 case_1/s//    ok 1 - case_1/' \
		"$tmp_root/rk_mpp_rewrite/results"
	if ! KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "optional KTAP dash separator unexpectedly failed" >&2
		return 1
	fi
	sed -i '0,/    ok 1 - case_1/s//    ok 1 case_1/' \
		"$tmp_root/rk_mpp_rewrite/results"

	sed -i '/ok 1 rk_mpp_rewrite/i WARNING: fixture poisoned the boot' \
		"$KUNIT_DMESG_SOURCE"
	if KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "fatal KUnit interval unexpectedly passed" >&2
		return 1
	fi
	sed -i '/WARNING: fixture poisoned the boot/d' "$KUNIT_DMESG_SOURCE"

	# A release string carrying a fatal token (the KASAN debug slot) must
	# not trip the scan when a driver prints it, as the USB root hubs do
	# inside the KUnit interval; a real report beside it still must.
	sed -i '/ok 1 rk_mpp_rewrite/i [    1.000004] usb usb8: Manufacturer: Linux 6.18.0-rewrite-kasan-g0123456789ab ehci_hcd' \
		"$KUNIT_DMESG_SOURCE"
	if ! KUNIT_KERNEL_RELEASE=6.18.0-rewrite-kasan-g0123456789ab \
		KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "kernel release string tripped the fatal scan" >&2
		return 1
	fi
	sed -i '/ok 1 rk_mpp_rewrite/i [    1.000004] BUG: KASAN: use-after-free in rk_mpp_selftest' \
		"$KUNIT_DMESG_SOURCE"
	if KUNIT_KERNEL_RELEASE=6.18.0-rewrite-kasan-g0123456789ab \
		KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "KASAN report beside a masked release unexpectedly passed" >&2
		return 1
	fi
	sed -i '/Manufacturer: Linux 6.18.0-rewrite-kasan/d;/BUG: KASAN: use-after-free in rk_mpp_selftest/d' \
		"$KUNIT_DMESG_SOURCE"

	# Passing KTAP rows and diagnostics whose case names carry fatal-looking
	# tokens (the iommu-fault generation/match cases) must not trip the
	# fatal-signature scan.
	sed -i '/ok 1 rk_mpp_rewrite/i\\    ok 3 rk_mpp_iommu_fault_generation_kunit' \
		"$KUNIT_DMESG_SOURCE"
	sed -i '/ok 1 rk_mpp_rewrite/i\\    # Subtest: rk_rga_iommu_fault_matrix' \
		"$KUNIT_DMESG_SOURCE"
	if ! KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "iommu-fault case name tripped the fatal scan" >&2
		return 1
	fi
	sed -i '/rk_mpp_iommu_fault_generation_kunit/d;/rk_rga_iommu_fault_matrix/d' \
		"$KUNIT_DMESG_SOURCE"

	sed -i '/ok 1 rk_mpp_rewrite/i INFO: trying to register non-static key.' \
		"$KUNIT_DMESG_SOURCE"
	if KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "non-static lock key unexpectedly passed" >&2
		return 1
	fi
	sed -i '/INFO: trying to register non-static key./d' \
		"$KUNIT_DMESG_SOURCE"

	sed -i '/ok 2 rockchip-rga-rewrite/d' "$KUNIT_DMESG_SOURCE"
	if KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "incomplete KUnit interval unexpectedly passed" >&2
		return 1
	fi
	printf "ok 2 rockchip-rga-rewrite\n" >> "$KUNIT_DMESG_SOURCE"

	printf "0\n" > "$KUNIT_DEBUG_LOCKS_FILE"
	if KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "disabled lockdep unexpectedly passed" >&2
		return 1
	fi
	printf "1\n" > "$KUNIT_DEBUG_LOCKS_FILE"

	printf " lock-classes:  1000 [max: 8192]\n debug_locks:      1\n" \
		> "$KUNIT_DEBUG_LOCKS_FILE"
	if ! KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "lockdep_stats-format debug_locks unexpectedly failed" >&2
		return 1
	fi
	printf " lock-classes:  1000 [max: 8192]\n debug_locks:      0\n" \
		> "$KUNIT_DEBUG_LOCKS_FILE"
	if KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "disabled lockdep_stats debug_locks unexpectedly passed" >&2
		return 1
	fi

	# No lockdep at all is fine for a production config, never for KASAN.
	rm "$KUNIT_DEBUG_LOCKS_FILE"
	printf "CONFIG_KUNIT=y\n# CONFIG_LOCKDEP is not set\n" \
		> "$KUNIT_CONFIG_FILE"
	if ! KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "production config without lockdep unexpectedly failed" >&2
		return 1
	fi
	printf "CONFIG_KUNIT=y\nCONFIG_KASAN=y\n" > "$KUNIT_CONFIG_FILE"
	if KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "KASAN config without lockdep unexpectedly passed" >&2
		return 1
	fi
	printf "CONFIG_KUNIT=y\nCONFIG_LOCKDEP=y\n" > "$KUNIT_CONFIG_FILE"
	printf "1\n" > "$KUNIT_DEBUG_LOCKS_FILE"

	sed -i '0,/    ok 1 case_1/s//    not ok 1 case_1/' \
		"$tmp_root/rk_mpp_rewrite/results"
	if KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "failing KUnit case unexpectedly passed" >&2
		return 1
	fi
	sed -i '0,/    not ok 1 case_1/s//    ok 1 case_1/' \
		"$tmp_root/rk_mpp_rewrite/results"

	sed -i '0,/    ok 1 case_1/s//    ok 1 unexpected_case/' \
		"$tmp_root/rk_mpp_rewrite/results"
	if KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "wrong KUnit case manifest unexpectedly passed" >&2
		return 1
	fi
	sed -i '0,/    ok 1 unexpected_case/s//    ok 1 case_1/' \
		"$tmp_root/rk_mpp_rewrite/results"

	sed -i '/    ok 1 case_1/a\\        ok 1 parameter_row' \
		"$tmp_root/rk_mpp_rewrite/results"
	KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null
	sed -i '/        ok 1 parameter_row/d' \
		"$tmp_root/rk_mpp_rewrite/results"

	sed -i '0,/    ok 2 case_2/s//    ok 1 case_2/' \
		"$tmp_root/rk_mpp_rewrite/results"
	if KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "duplicate KUnit ordinal unexpectedly passed" >&2
		return 1
	fi
	sed -i '0,/    ok 1 case_2/s//    ok 2 case_2/' \
		"$tmp_root/rk_mpp_rewrite/results"

	sed -i "/    ok $mpp_count case_$mpp_count/d" \
		"$tmp_root/rk_mpp_rewrite/results"
	if KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" >/dev/null 2>&1; then
		echo "incomplete KUnit result set unexpectedly passed" >&2
		return 1
	fi

	# procfs, like debugfs, exposes readable generated files whose stat size is
	# zero. Ensure such a file reaches the parser instead of being called
	# missing. Its non-KTAP content must still fail the result check.
	mv "$tmp_root/rk_mpp_rewrite/results" \
		"$tmp_root/rk_mpp_rewrite/results.fixture"
	ln -s /proc/version "$tmp_root/rk_mpp_rewrite/results"
	if [ ! -r "$tmp_root/rk_mpp_rewrite/results" ] ||
		[ -s "$tmp_root/rk_mpp_rewrite/results" ]; then
		echo "zero-size readable pseudo-file fixture is unavailable" >&2
		return 1
	fi
	if KUNIT_DEBUGFS_ROOT="$tmp_root" "$0" \
		> "$tmp_root/zero-size-readable.out" 2>&1; then
		echo "malformed zero-size KUnit result unexpectedly passed" >&2
		return 1
	fi
	if grep -q "missing or unreadable KUnit results for rk_mpp_rewrite" \
		"$tmp_root/zero-size-readable.out"; then
		echo "readable zero-size KUnit result was incorrectly called missing" >&2
		return 1
	fi

	echo "rewrite KUnit log-check selftest passed"
}

case "${1:-}" in
--selftest)
	selftest
	exit 0
	;;
--help|-h)
	printf "Usage: %s [--selftest]\n" "${0##*/}"
	exit 0
	;;
"")
	;;
*)
	echo "unknown argument: $1" >&2
	exit 2
	;;
esac

if ! check_identity; then
	echo "rewrite KUnit identity check failed" >&2
	exit 1
fi

failed=0
header="suite\texpected_cases\tplan_cases\tresult_cases\tfailed_cases\tskipped_cases\tsummary\tverdict\tkernel_release\tsource_commit\tconfig_sha256\tpackage_id\tordered_case_names_sha256"
printf "%b\n" "$header"
if [ -n "$KUNIT_REPORT" ]; then
	mkdir -p "$(dirname "$KUNIT_REPORT")"
	printf "%b\n" "$header" > "$KUNIT_REPORT"
fi
for spec in $KUNIT_REQUIRED_SUITES; do
	check_suite "$spec" || failed=1
done
check_boot_log || failed=1

if [ "$failed" -ne 0 ]; then
	echo "rewrite KUnit compound result check failed" >&2
	exit 1
fi

echo "rewrite KUnit compound result check passed"
