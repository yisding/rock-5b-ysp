#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2027 Yi Ding
# SPDX-License-Identifier: GPL-2.0-only
# Does AV1 decoding survive a damaged video?
#
# After an error, a timeout or an IOMMU fault the rewrite driver resets the AV1
# decoder, cannot tell whether that has stopped it, and cuts it off from memory
# until the next reboot. Nobody has seen yet what the hardware does with a broken
# frame: it may report an error, hang, or finish as if nothing were wrong. This
# script finds out. For each kind of damage it
#
#   1. decodes one damaged clip (rewrite-corrupt-av1.py) and notes which driver
#      counters moved,
#   2. asks the driver whether it still offers AV1,
#   3. decodes the good clip again and compares the pictures with those from the
#      start of the run.
#
# It stops as soon as AV1 is lost, because nothing after that means anything.
#
#   sudo AV1_MAY_BE_LOST=1 bash rewrite-av1-recovery.sh
#
# THE PRICE: with the current driver AV1 may be gone for every program until you
# reboot. The reset may also hit a busy bus, and in August that froze the board
# for a decoder of the other kind. Save your work first. The step under way is
# written to disk before it starts, so progress.tsv names it after a freeze.
#
# EXPECT=report  (default) say what happened
# EXPECT=lost    pass if AV1 was lost: shows the problem before a fix
# EXPECT=kept    pass if an error was provoked and AV1 survived all of them
#
# Exit codes: 0 pass, 1 fail, 77 skipped, 78 the damage provoked nothing.
set -uo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$TEST_DIR/../.." && pwd)"
# shellcheck source=suite-common.sh disable=SC1091
source "$TEST_DIR/suite-common.sh"
: "${SUITE_DMESG_FATAL_RE:?suite-common.sh did not load; the kernel log would not be checked}"
# An IOMMU fault is one of the answers here. It is counted, and no kernel bug.
SUITE_DMESG_BENIGN_RE+='|failed on IOMMU fault|iommu: Page fault at|iommu: .*[Ff]ault'

ROCK5B_WORKSPACE=${ROCK5B_WORKSPACE:-"$REPO_ROOT/../rock-5b"}
CONFORMANCE_ROOT=${CONFORMANCE_ROOT:-"$ROCK5B_WORKSPACE/build/rockchip-conformance"}
RUN_ID=${RUN_ID:-$(date +%Y%m%d-%H%M%S)}
OUT=${OUT:-"$CONFORMANCE_ROOT/logs/rewrite/$RUN_ID-av1-recovery"}
AV1_INPUT=${AV1_INPUT:-"$CONFORMANCE_ROOT/assets/ffmpeg-generated/ffmpeg-av1-1920x1080-30fps-2s.ivf"}
AV1_REPEAT=${AV1_REPEAT:-3}	# decode each damaged clip this often
AV1_TIMEOUT_S=${AV1_TIMEOUT_S:-60}
DEC_BIN=${DEC_BIN:-/usr/bin/mpi_dec_test}
DEBUGFS_DIR=${DEBUGFS_DIR:-/sys/kernel/debug/rk_mpp_rewrite}
EXPECT=${EXPECT:-report}
AV1_CODING=16777224
AV1_CLIENT=4			# its bit in hw_support
DAMAGER="$TEST_DIR/rewrite-corrupt-av1.py"

# From mild to severe, so that the mild ones have run if AV1 is lost later.
KINDS=(
	"noise-one-in-ten --mode noise --stride 101 --every 10"
	"noise --mode noise --stride 7"
	"cut-one-in-ten --mode cut --keep 90 --every 10"
	"cut-half --mode cut --keep 50"
	"cut-all --mode cut --keep 0"
)

COUNTERS=(started_job_count completed_job_count failed_job_count irq_count
	timeout_count iommu_fault_count reset_count recovery_failure_count
	av1_reset_idle_unproven_count)

log() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*"; }
skip() { log "SKIP: $*"; exit 77; }

read_counters()	# into the array that $1 names
{
	local -n values=$1
	local i

	for i in "${!COUNTERS[@]}"; do
		# shellcheck disable=SC2034  # it is the caller's array
		values[i]=0
		read -r "values[i]" 2>/dev/null < "$DEBUGFS_DIR/${COUNTERS[i]}"
	done
}

# Set what to the counters that moved from earlier to later, as "name+2 other+1",
# and add the signs of trouble among them to provoked, and the jobs to started.
note_moves()
{
	local i by

	what=
	for i in "${!COUNTERS[@]}"; do
		by=$((later[i] - earlier[i]))
		[ "$by" != 0 ] || continue
		what+="${what:+ }${COUNTERS[i]}+$by"
		case "${COUNTERS[i]}" in
		started_job_count)
			started=$((started + by)) ;;
		failed_job_count | timeout_count | iommu_fault_count | reset_count)
			provoked=$((provoked + by)) ;;
		esac
	done
	what=${what:-nothing}
}

av1_offered()
{
	local clients=0

	read -r clients 2>/dev/null < "$DEBUGFS_DIR/hw_support"
	(( clients >> AV1_CLIENT & 1 ))
}

# The step that is about to start must be on the disk if the board freezes in it.
step()
{
	printf '%s\t%s\n' "$(date +%H:%M:%S.%N)" "$*" >> "$OUT/progress.tsv"
	sync "$OUT/progress.tsv"
}

decode()	# clip, name for the output; prints the exit status
{
	timeout -k 5 "$AV1_TIMEOUT_S" "$DEC_BIN" -i "$1" -t "$AV1_CODING" \
		-v q -slt "$OUT/$2.frames" > "$OUT/$2.log" 2>&1
	echo $?
}

[ "${AV1_MAY_BE_LOST:-0}" = 1 ] ||
	skip "this can cost AV1 decoding until the next reboot, or freeze the board." \
		"Set AV1_MAY_BE_LOST=1 if that is all right now."
[ -r "$DEBUGFS_DIR/reset_count" ] ||
	skip "cannot read $DEBUGFS_DIR: needs root and a rewrite kernel"
[ -x "$DEC_BIN" ] || skip "$DEC_BIN is not there"
[ -r "$AV1_INPUT" ] || skip "cannot read $AV1_INPUT"
case "$EXPECT" in report | lost | kept) ;; *) skip "EXPECT=$EXPECT is unknown" ;; esac
av1_offered || skip "the driver does not offer AV1: lost earlier on this boot?"

mkdir -p "$OUT"
trap 'suite_reown_to_invoking_user "$OUT"' EXIT
log "kernel: $(uname -r), $(uname -v)"
log "logs:   $OUT"

# Everything that can go wrong without the hardware goes wrong here.
for kind in "${KINDS[@]}"; do
	read -ra words <<< "$kind"
	python3 "$DAMAGER" --input "$AV1_INPUT" --output "$OUT/${words[0]}.ivf" \
		"${words[@]:1}" > "$OUT/${words[0]}.damage" 2>&1 || {
		log "FAIL: $(cat "$OUT/${words[0]}.damage")"
		exit 1
	}
done

earlier=()
later=()
provoked=0
started=0
suite_dmesg_start "$OUT"
step "good clip, before"
read_counters earlier
for name in good-before good-again; do
	rc=$(decode "$AV1_INPUT" "$name")
	if [ "$rc" != 0 ] || [ ! -s "$OUT/$name.frames" ]; then
		log "FAIL: the good clip does not decode (status $rc, see $name.log)"
		exit 1
	fi
done
cmp -s "$OUT/good-before.frames" "$OUT/good-again.frames" || {
	log "FAIL: the good clip decodes differently each time, so it proves nothing"
	exit 1
}

read_counters later
note_moves
good_jobs=$((started / 2))
log "good clip: $good_jobs jobs, twice the same pictures"

provoked=0
started=0
runs=0
lost=
wrong=0
printf 'damage\trun\tstatus\tav1_after\tgood_clip_after\tmoved\n' > "$OUT/summary.tsv"
for kind in "${KINDS[@]}"; do
	name=${kind%% *}
	for run in $(seq 1 "$AV1_REPEAT"); do
		step "$name, run $run"
		read_counters earlier
		rc=$(decode "$OUT/$name.ivf" "$name-$run")
		read_counters later
		note_moves
		runs=$((runs + 1))
		cat "$DEBUGFS_DIR/events" > "$OUT/$name-$run.events" 2>/dev/null

		offered=yes
		av1_offered || offered=no
		step "$name, run $run: good clip"
		good=right
		if [ "$(decode "$AV1_INPUT" "$name-$run-good")" != 0 ] ||
			! cmp -s "$OUT/good-before.frames" "$OUT/$name-$run-good.frames"; then
			good=WRONG
		fi
		printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$run" "$rc" "$offered" \
			"$good" "$what" >> "$OUT/summary.tsv"
		log "$name, run $run: decoder status $rc, AV1 still offered: $offered," \
			"good clip afterwards: $good"
		log "    moved: $what"
		if [ "$offered" = no ]; then
			lost="$name, run $run"
			break 2
		fi
		[ "$good" = right ] || wrong=1
	done
done
step "done"

status=0
if ! suite_dmesg_finish "$OUT"; then
	log "the kernel log has a fatal pattern, see $OUT/dmesg-fatal.txt"
	status=1
fi
log "================= result ================="
if [ -n "$lost" ]; then
	log "AV1 was LOST after: $lost. Reboot to get it back."
elif [ "$provoked" = 0 ]; then
	log "AV1 survived, but the driver saw no error in $started jobs. The good clip"
	log "would have taken $((good_jobs * runs)): if far fewer arrived, MPP kept the damaged"
	log "frames back, else the hardware finished them. This run says nothing about"
	log "recovery."
else
	log "AV1 SURVIVED $provoked failed jobs, resets, timeouts and faults."
fi
[ "$wrong" = 0 ] || log "The good clip decoded wrongly while AV1 was still offered."

case "$EXPECT" in
lost)
	[ -n "$lost" ] || status=1
	;;
kept)
	if [ -n "$lost" ] || [ "$wrong" = 1 ]; then
		status=1
	elif [ "$provoked" = 0 ] && [ "$status" = 0 ]; then
		status=78
	fi
	;;
esac
log "logs: $OUT"
exit "$status"
