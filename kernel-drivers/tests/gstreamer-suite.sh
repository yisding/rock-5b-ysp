#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yi Ding
# SPDX-License-Identifier: LGPL-2.1-or-later
set -euo pipefail

TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd "$TEST_DIR/../.." && pwd)
# shellcheck source=suite-common.sh disable=SC1091
source "$TEST_DIR/suite-common.sh"
# shellcheck source=debugfs-counters.sh disable=SC1091
source "$TEST_DIR/debugfs-counters.sh"
ROCK5B_WORKSPACE=${ROCK5B_WORKSPACE:-"$REPO_ROOT/../rock-5b"}
CONFORMANCE_ROOT=${CONFORMANCE_ROOT:-"$ROCK5B_WORKSPACE/build/rockchip-conformance"}
PROFILE=${PROFILE:-${1:-rewrite}}
GST_PREFIX=${GST_PREFIX:-"$CONFORMANCE_ROOT/out/gstreamer-rockchip"}
GST_PLUGIN_DIR=${GST_PLUGIN_DIR:-"$GST_PREFIX/lib/gstreamer-1.0"}
GST_EVENT_HARNESS=${GST_EVENT_HARNESS:-"$GST_PREFIX/bin/gstreamer-event-harness"}
# Empty means use the installed MPP/librga through the system dynamic loader.
# Set either directory only for an explicit staged or legacy comparison.
MPP_LIBDIR=${MPP_LIBDIR:-}
LIBRGA_LIBDIR=${LIBRGA_LIBDIR:-}
GST_GENERATOR=${GST_GENERATOR:-ffmpeg}
GST_VALIDATE_CASES=${GST_VALIDATE_CASES:-0}
OUT=${OUT:-"$CONFORMANCE_ROOT/logs/$PROFILE/$(date +%Y%m%d-%H%M%S)-gstreamer-suite"}
GST_GENERATED_INPUT_CACHE=${GST_GENERATED_INPUT_CACHE:-"$CONFORMANCE_ROOT/assets/gstreamer-generated"}
GST_CAPTURE_ARTIFACTS=${GST_CAPTURE_ARTIFACTS:-1}
GST_TIMEOUT=${GST_TIMEOUT:-120}
GST_NUM_BUFFERS=${GST_NUM_BUFFERS:-60}
GST_STATE_LOOPS=${GST_STATE_LOOPS:-4}
GST_STATE_LOOP_BUFFERS=${GST_STATE_LOOP_BUFFERS:-8}
GST_EOS_LOOPS=${GST_EOS_LOOPS:-4}
GST_EVENT_TRIGGER_BUFFERS=${GST_EVENT_TRIGGER_BUFFERS:-1}
GST_EVENT_POST_BUFFERS=${GST_EVENT_POST_BUFFERS:-1}
GST_EVENT_TIMEOUT_MS=${GST_EVENT_TIMEOUT_MS:-30000}
GST_EVENT_SLEEP_US=${GST_EVENT_SLEEP_US:-20000}
GST_CAPS_RENEGOTIATE_BUFFERS=${GST_CAPS_RENEGOTIATE_BUFFERS:-8}
GST_FORMAT_MATRIX_BUFFERS=${GST_FORMAT_MATRIX_BUFFERS:-16}
GST_GENERATED_INPUT_BUFFERS=${GST_GENERATED_INPUT_BUFFERS:-30}
GST_WIDTH=${GST_WIDTH:-320}
GST_HEIGHT=${GST_HEIGHT:-240}
GST_UNALIGNED_HEIGHT=${GST_UNALIGNED_HEIGHT:-242}
GST_ENC_MAX_PENDING=${GST_ENC_MAX_PENDING:-2}
GST_SCALE_WIDTH=${GST_SCALE_WIDTH:-256}
GST_SCALE_HEIGHT=${GST_SCALE_HEIGHT:-144}
GST_FRAMERATE=${GST_FRAMERATE:-30/1}
# 10-bit chroma content check (2026-07-24).  The 10-bit RGA cases used to be
# scored on "did the pipeline run", which let a UV plane read from the wrong
# offset pass as green -- see
# findings/2026-07-24-rga-10bit-uv-plane-offset-still-pixel-scaled.md, where the
# 0072 kernel produced silently wrong chroma yet both NV12_10 cases reported
# pass.  These compare the captured output against a software reference and
# require a per-plane chroma PSNR floor.  Wrong-offset chroma lands around
# 4-5 dB; a legitimate RGA-vs-swscale scaler difference stays far above the
# floor, so the two are trivially separable.
GST_CHROMA_CHECK=${GST_CHROMA_CHECK:-1}
GST_CHROMA_MIN_PSNR=${GST_CHROMA_MIN_PSNR:-20}
GST_ENABLE_DISPLAY_CASES=${GST_ENABLE_DISPLAY_CASES:-0}
GST_REQUIRE_DISPLAY_CASES=${GST_REQUIRE_DISPLAY_CASES:-0}
GST_ENABLE_KMS_CASES=${GST_ENABLE_KMS_CASES:-0}
GST_REQUIRE_KMS_CASES=${GST_REQUIRE_KMS_CASES:-0}
GST_KMS_CAPTURE_BUFFERS=${GST_KMS_CAPTURE_BUFFERS:-8}
GST_KMS_SRC_ARGS=${GST_KMS_SRC_ARGS:-}
GST_ENABLE_VP9_CASES=${GST_ENABLE_VP9_CASES:-1}
GST_REQUIRE_VP9_CASES=${GST_REQUIRE_VP9_CASES:-1}
GST_ENABLE_AV1_CASES=${GST_ENABLE_AV1_CASES:-0}
GST_REQUIRE_AV1_CASES=${GST_REQUIRE_AV1_CASES:-0}
GST_ENABLE_LEGACY_DECODE_CASES=${GST_ENABLE_LEGACY_DECODE_CASES:-0}
GST_REQUIRE_LEGACY_DECODE_CASES=${GST_REQUIRE_LEGACY_DECODE_CASES:-0}
GST_ENABLE_PARALLEL_CASES=${GST_ENABLE_PARALLEL_CASES:-1}
GST_REQUIRE_PARALLEL_CASES=${GST_REQUIRE_PARALLEL_CASES:-1}
GST_ENABLE_CONTAINER_CASES=${GST_ENABLE_CONTAINER_CASES:-1}
GST_REQUIRE_CONTAINER_CASES=${GST_REQUIRE_CONTAINER_CASES:-1}
GST_ENABLE_FBC_CASES=${GST_ENABLE_FBC_CASES:-1}
GST_REQUIRE_FBC_CASES=${GST_REQUIRE_FBC_CASES:-1}
GST_ENABLE_H265_10_CASES=${GST_ENABLE_H265_10_CASES:-1}
GST_REQUIRE_H265_10_CASES=${GST_REQUIRE_H265_10_CASES:-1}
GST_ENABLE_H265_422_10_CASES=${GST_ENABLE_H265_422_10_CASES:-0}
GST_REQUIRE_H265_422_10_CASES=${GST_REQUIRE_H265_422_10_CASES:-0}
GST_ENABLE_VIDEOFLIP_RGA_CASES=${GST_ENABLE_VIDEOFLIP_RGA_CASES:-0}
GST_REQUIRE_VIDEOFLIP_RGA_CASES=${GST_REQUIRE_VIDEOFLIP_RGA_CASES:-0}
GST_ENABLE_RGACONVERT_CASES=${GST_ENABLE_RGACONVERT_CASES:-0}
GST_REQUIRE_RGACONVERT_CASES=${GST_REQUIRE_RGACONVERT_CASES:-0}
GST_RGACONVERT_ELEMENT=${GST_RGACONVERT_ELEMENT:-rgavideoconvert}
GST_DISPLAY_SINK=${GST_DISPLAY_SINK:-rkximagesink}
GST_DISPLAY_SINK_ARGS=${GST_DISPLAY_SINK_ARGS:-}

required_cases_default="
gst_inspect_rockchipmpp
gst_inspect_mppvideodec
gst_inspect_mpph264enc
gst_inspect_mpph265enc
enc_h264_nv12
enc_h265_nv12
enc_h264_control_props
enc_h265_control_props
enc_h264_rc_cbr
enc_h264_rc_fixqp
enc_h265_rc_cbr
enc_h265_rc_fixqp
enc_h264_qp_profile_props
enc_h265_qp_props
enc_h264_env_no_rga
enc_h264_env_max_pending
enc_h264_env_unaligned_vstride
enc_h264_bgrx_rga_rotate
enc_h264_bgrx_rga_rotate_180
enc_h264_bgrx_rga_rotate_270
enc_h265_rgba_rga_scale
enc_h264_i420
enc_h264_yuy2
enc_h264_uyvy
enc_h264_rgb16
enc_h264_argb
enc_h264_abgr
enc_h264_xrgb
enc_h264_xbgr
enc_h265_i420
enc_h265_yuy2
enc_h265_uyvy
enc_h265_rgb16
enc_h265_argb
enc_h265_abgr
enc_h265_xrgb
enc_h265_xbgr
roundtrip_h264_nv12
roundtrip_h265_nv12
roundtrip_h264_rga_rotate
roundtrip_h264_rga_rotate_270
generated_dec_h264_fakesink
generated_dec_h265_fakesink
generated_dec_h264_dmabuf
generated_dec_h264_env_dmabuf
generated_dec_h264_env_no_rga
generated_dec_h265_dmabuf
generated_dec_h264_strict_props
generated_dec_h265_strict_props
generated_dec_h264_env_strict_props
generated_dec_h264_env_format_nv21
generated_dec_h264_renegotiate
generated_dec_h265_renegotiate
generated_dec_h264_rga_rotate
generated_dec_h264_rga_rotate_180
generated_dec_h264_rga_rotate_270
generated_dec_h264_crop_meta
generated_dec_h264_rga_rgba_scale
generated_dec_h264_rga_bgra_scale
generated_dec_h264_rga_rgbx_scale
generated_dec_h264_rga_bgrx_scale
generated_dec_h265_rga_scale
generated_transcode_h264_to_h265
generated_transcode_h265_to_h264
generated_transcode_h264_rga_to_h265
generated_transcode_h264_dmabuf_to_h265
generated_transcode_h265_dmabuf_to_h264
caps_renegotiate_h264_nv12
caps_renegotiate_h265_nv12
event_flush_enc_h264
event_flush_enc_h265
event_force_key_enc_h264
event_force_key_enc_h265
event_flush_dec_h264
event_flush_dec_h265
eos_loop_enc_h264
eos_loop_enc_h265
eos_loop_dec_h264
eos_loop_dec_h265
state_loop_h264_nv12
state_loop_roundtrip_h264
"

vp9_cases_default="
generated_dec_vp9_fakesink
generated_dec_vp9_dmabuf
"

vp9_diagnostic_cases_default="
generated_dec_vp9_rga_scale
generated_transcode_vp9_to_h264
"

av1_cases_default="
generated_dec_av1_fakesink
generated_dec_av1_dmabuf
"

av1_diagnostic_cases_default="
generated_dec_av1_rga_scale
generated_transcode_av1_to_h264
"

legacy_decode_cases_default="
generated_dec_vp8_fakesink
generated_dec_vp8_dmabuf
generated_dec_h263_fakesink
generated_dec_mpeg2_fakesink
generated_dec_mpeg4_fakesink
"

legacy_decode_diagnostic_cases_default="
generated_dec_vp8_rga_scale
generated_transcode_vp8_to_h264
generated_dec_h263_rga_scale
generated_transcode_h263_to_h264
generated_dec_mpeg2_rga_scale
generated_transcode_mpeg2_to_h264
generated_dec_mpeg4_rga_scale
generated_transcode_mpeg4_to_h264
"

parallel_cases_default="
parallel_enc_h264
parallel_roundtrip_h264
parallel_dec_h264
parallel_dec_h265
parallel_dec_mixed_h264_h265
parallel_transcode_mixed_h264_h265
"

container_cases_default="
generated_dec_h264_mp4_codec_data
generated_dec_h265_mp4_codec_data
generated_transcode_h264_mp4_to_h265
generated_transcode_h265_mp4_to_h264
"

fbc_cases_default="
generated_dec_h264_afbc_fakesink
generated_dec_h265_afbc_fakesink
generated_dec_h264_env_fbc
generated_dec_h264_env_arm_afbc
generated_transcode_h264_afbc_to_h265
generated_transcode_h265_afbc_to_h264
generated_transcode_h264_env_arm_afbc_to_h265
"

h265_10_cases_default="
generated_dec_h265_10_fakesink
generated_dec_h265_10_rga_scale
generated_dec_h265_10_env_disable_nv12_10
"

h265_422_10_cases_default="
generated_dec_h265_422_10_fakesink
generated_dec_h265_422_10_rga_scale
generated_dec_h265_422_10_env_disable_nv16_10
"

diagnostic_cases_default="
gst_inspect_mppvp8enc
gst_inspect_vp8enc_alias
gst_inspect_mppjpegenc
gst_inspect_mppjpegdec
gst_inspect_mppvpxalphadecodebin
event_seek_enc_h264
event_seek_enc_h265
event_seek_dec_h264
event_seek_dec_h265
generated_dec_h264_env_rfbc
enc_vp8_nv12
enc_vp8_qp_props
enc_jpeg_nv12
enc_jpeg_qf_props
roundtrip_jpeg_nv12
enc_h264_nv24
enc_h264_y444
enc_h265_nv24
enc_h265_y444
enc_h264_nv21_rga_scale
enc_h264_i420_rga_scale
enc_h264_yv12_rga_scale
enc_h264_bgr16_rga_scale
enc_h264_rgb_rga_scale
enc_h264_bgr_rga_scale
enc_h264_bgra_rga_scale
enc_h264_rgbx_rga_scale
enc_h264_nv16_rga_scale
enc_h264_nv61_rga_scale
roundtrip_h264_rga_bgr16
roundtrip_h264_rga_rgb
roundtrip_h264_rga_bgr
roundtrip_h264_rga_nv21
roundtrip_h264_rga_nv16
roundtrip_h264_rga_nv61
roundtrip_h264_rga_i420
roundtrip_h264_rga_yv12
roundtrip_jpeg_format_bgrx
roundtrip_jpeg_env_format_bgrx
"

videoflip_rga_cases_default="
gst_inspect_videoflip
videoflip_rga_nv12_clockwise
videoflip_rga_bgrx_clockwise
videoflip_rga_bgrx_horizontal
"

rgaconvert_cases_default="
gst_inspect_rgaconvert
rgaconvert_bgrx_to_nv12
rgaconvert_nv12_to_bgrx
rgaconvert_bgrx_scale
"

if [ "$GST_ENABLE_VP9_CASES" = "1" ]; then
	diagnostic_cases_default="$diagnostic_cases_default
$vp9_diagnostic_cases_default"
	if [ "$GST_REQUIRE_VP9_CASES" = "1" ]; then
		required_cases_default="$required_cases_default
$vp9_cases_default"
	else
		diagnostic_cases_default="$diagnostic_cases_default
$vp9_cases_default"
	fi
fi

if [ "$GST_ENABLE_AV1_CASES" = "1" ]; then
	diagnostic_cases_default="$diagnostic_cases_default
$av1_diagnostic_cases_default"
	if [ "$GST_REQUIRE_AV1_CASES" = "1" ]; then
		required_cases_default="$required_cases_default
$av1_cases_default"
	else
		diagnostic_cases_default="$diagnostic_cases_default
$av1_cases_default"
	fi
fi

if [ "$GST_ENABLE_LEGACY_DECODE_CASES" = "1" ]; then
	diagnostic_cases_default="$diagnostic_cases_default
$legacy_decode_diagnostic_cases_default"
	if [ "$GST_REQUIRE_LEGACY_DECODE_CASES" = "1" ]; then
		required_cases_default="$required_cases_default
$legacy_decode_cases_default"
	else
		diagnostic_cases_default="$diagnostic_cases_default
$legacy_decode_cases_default"
	fi
fi

if [ "$GST_ENABLE_PARALLEL_CASES" = "1" ] ||
	[ "$GST_REQUIRE_PARALLEL_CASES" = "1" ]; then
	if [ "$GST_REQUIRE_PARALLEL_CASES" = "1" ]; then
		required_cases_default="$required_cases_default
$parallel_cases_default"
	else
		diagnostic_cases_default="$diagnostic_cases_default
$parallel_cases_default"
	fi
fi

if [ "$GST_ENABLE_CONTAINER_CASES" = "1" ] ||
	[ "$GST_REQUIRE_CONTAINER_CASES" = "1" ]; then
	if [ "$GST_REQUIRE_CONTAINER_CASES" = "1" ]; then
		required_cases_default="$required_cases_default
$container_cases_default"
	else
		diagnostic_cases_default="$diagnostic_cases_default
$container_cases_default"
	fi
fi

if [ "$GST_ENABLE_FBC_CASES" = "1" ] ||
	[ "$GST_REQUIRE_FBC_CASES" = "1" ]; then
	if [ "$GST_REQUIRE_FBC_CASES" = "1" ]; then
		required_cases_default="$required_cases_default
$fbc_cases_default"
	else
		diagnostic_cases_default="$diagnostic_cases_default
$fbc_cases_default"
	fi
fi

if [ "$GST_ENABLE_H265_10_CASES" = "1" ] ||
	[ "$GST_REQUIRE_H265_10_CASES" = "1" ]; then
	if [ "$GST_REQUIRE_H265_10_CASES" = "1" ]; then
		required_cases_default="$required_cases_default
$h265_10_cases_default"
	else
		diagnostic_cases_default="$diagnostic_cases_default
$h265_10_cases_default"
	fi
fi

if [ "$GST_ENABLE_H265_422_10_CASES" = "1" ] ||
	[ "$GST_REQUIRE_H265_422_10_CASES" = "1" ]; then
	if [ "$GST_REQUIRE_H265_422_10_CASES" = "1" ]; then
		required_cases_default="$required_cases_default
$h265_422_10_cases_default"
	else
		diagnostic_cases_default="$diagnostic_cases_default
$h265_422_10_cases_default"
	fi
fi

if [ "$GST_ENABLE_VIDEOFLIP_RGA_CASES" = "1" ] ||
	[ "$GST_REQUIRE_VIDEOFLIP_RGA_CASES" = "1" ]; then
	if [ "$GST_REQUIRE_VIDEOFLIP_RGA_CASES" = "1" ]; then
		required_cases_default="$required_cases_default
$videoflip_rga_cases_default"
	else
		diagnostic_cases_default="$diagnostic_cases_default
$videoflip_rga_cases_default"
	fi
fi

if [ "$GST_ENABLE_RGACONVERT_CASES" = "1" ] ||
	[ "$GST_REQUIRE_RGACONVERT_CASES" = "1" ]; then
	if [ "$GST_REQUIRE_RGACONVERT_CASES" = "1" ]; then
		required_cases_default="$required_cases_default
$rgaconvert_cases_default"
	else
		diagnostic_cases_default="$diagnostic_cases_default
$rgaconvert_cases_default"
	fi
fi

display_cases_default="
gst_inspect_display_sink
generated_dec_h264_display_dmabuf
generated_dec_h265_display_dmabuf
generated_dec_h264_display_afbc
generated_dec_h265_display_afbc
generated_dec_h264_display_env_no_vsync
generated_dec_h264_display_env_colorkey
"

if [ "$GST_ENABLE_DISPLAY_CASES" = "1" ] ||
	[ "$GST_REQUIRE_DISPLAY_CASES" = "1" ]; then
	if [ "$GST_REQUIRE_DISPLAY_CASES" = "1" ]; then
		required_cases_default="$required_cases_default
$display_cases_default"
	else
		diagnostic_cases_default="$diagnostic_cases_default
$display_cases_default"
	fi
fi

kms_cases_default="
gst_inspect_kmssrc
kms_capture_dmabuf_fakesink
kms_capture_dmabuf_encode_h264
kms_capture_env_dmabuf_encode_h264
kms_capture_dmabuf_display
"

if [ "$GST_ENABLE_KMS_CASES" = "1" ] ||
	[ "$GST_REQUIRE_KMS_CASES" = "1" ]; then
	if [ "$GST_REQUIRE_KMS_CASES" = "1" ]; then
		required_cases_default="$required_cases_default
$kms_cases_default"
	else
		diagnostic_cases_default="$diagnostic_cases_default
$kms_cases_default"
	fi
fi

if [ -n "${GST_H264_INPUT:-}" ]; then
	required_cases_default="$required_cases_default
dec_h264_fakesink
dec_h264_rga_rotate
transcode_h264_to_h265
transcode_h264_rga_to_h265
"
	diagnostic_cases_default="$diagnostic_cases_default
dec_h264_afbc_fakesink
"
fi

if [ -n "${GST_H265_INPUT:-}" ]; then
	required_cases_default="$required_cases_default
dec_h265_fakesink
dec_h265_rga_scale
transcode_h265_to_h264
"
	diagnostic_cases_default="$diagnostic_cases_default
dec_h265_afbc_fakesink
"
fi

if [ -n "${GST_H265_10_INPUT:-}" ]; then
	required_cases_default="$required_cases_default
dec_h265_10_fakesink
dec_h265_10_rga_scale
dec_h265_10_env_disable_nv12_10
"
fi

if [ -n "${GST_H265_422_10_INPUT:-}" ]; then
	required_cases_default="$required_cases_default
dec_h265_422_10_fakesink
dec_h265_422_10_rga_scale
dec_h265_422_10_env_disable_nv16_10
"
fi

required_cases=${GST_REQUIRED_CASES:-$required_cases_default}
diagnostic_cases=${GST_DIAGNOSTIC_CASES:-$diagnostic_cases_default}
failed=0

if [ "$GST_VALIDATE_CASES" = "1" ]; then
	GST_CAPTURE_ARTIFACTS=0
else
	if [ ! -e /dev/mpp_service ]; then
		echo "SKIP: /dev/mpp_service is absent on this boot"
		exit 77
	fi

	if [ ! -e /dev/rga ]; then
		echo "SKIP: /dev/rga is absent on this boot"
		exit 77
	fi

	if ! command -v gst-launch-1.0 >/dev/null 2>&1; then
		echo "Missing gst-launch-1.0. Install GStreamer runtime tools first." >&2
		exit 2
	fi

	if ! command -v gst-inspect-1.0 >/dev/null 2>&1; then
		echo "Missing gst-inspect-1.0. Install GStreamer runtime tools first." >&2
		exit 2
	fi

	if [ ! -d "$GST_PLUGIN_DIR" ]; then
		echo "Missing $GST_PLUGIN_DIR. Run kernel-drivers/tests/build-gstreamer-rockchip.sh from the ysp tree first." >&2
		exit 2
	fi

	mkdir -p "$OUT"
	summary="$OUT/summary.tsv"
	artifact_dir="$OUT/artifacts"
	artifact_summary="$OUT/artifacts.tsv"
	printf "profile\tclass\tcase\tstatus\telapsed_s\tresult\n" > "$summary"
	printf "profile\tclass\tcase\tkind\tbytes\tsha256\tpath\n" > "$artifact_summary"
	mkdir -p "$artifact_dir"
	if [ -n "$GST_GENERATED_INPUT_CACHE" ]; then
		mkdir -p "$GST_GENERATED_INPUT_CACHE"
	fi

	export GST_PLUGIN_PATH="$GST_PLUGIN_DIR:${GST_PLUGIN_PATH:-}"
	export GST_REGISTRY="${GST_REGISTRY:-"$OUT/gstreamer-registry.bin"}"
	suite_library_path=${LD_LIBRARY_PATH:-}
	if [ -n "$LIBRGA_LIBDIR" ]; then
		suite_library_path="$LIBRGA_LIBDIR${suite_library_path:+:$suite_library_path}"
	fi
	if [ -n "$MPP_LIBDIR" ]; then
		suite_library_path="$MPP_LIBDIR${suite_library_path:+:$suite_library_path}"
	fi
	if [ -n "$suite_library_path" ]; then
		export LD_LIBRARY_PATH="$suite_library_path"
	fi
fi

CMD=()
BUILD_ERROR=
CURRENT_CLASS=
CURRENT_CASE=
CASE_ARTIFACT_KINDS=()
CASE_ARTIFACT_PATHS=()
GENERATED_INPUT_PATH=
GENERATED_ENCODER=
GENERATED_ENCODER_ARGS=()
GENERATED_MUXER=
GENERATED_PARSER=
GENERATED_SUFFIX=
GENERATED_WIDTH=$GST_WIDTH
GENERATED_HEIGHT=$GST_HEIGHT

safe_token()
{
	printf "%s" "$1" | tr -c 'A-Za-z0-9_.-' '_'
}

generated_cache_path()
{
	local kind=$1
	local codec=$2
	local ext=$3
	local framerate
	local name
	local width=${GENERATED_WIDTH:-$GST_WIDTH}
	local height=${GENERATED_HEIGHT:-$GST_HEIGHT}

	framerate=$(safe_token "$GST_FRAMERATE")
	name="$kind-$codec-${width}x${height}-${framerate}-${GST_GENERATED_INPUT_BUFFERS}"
	if [ "$kind" = "generated-renegotiate" ]; then
		name="$name-to-${GST_SCALE_WIDTH}x${GST_SCALE_HEIGHT}-${GST_CAPS_RENEGOTIATE_BUFFERS}"
	fi
	name="$name.$ext"

	if [ -n "$GST_GENERATED_INPUT_CACHE" ]; then
		printf "%s/%s" "$GST_GENERATED_INPUT_CACHE" "$name"
	else
		printf "%s/%s" "$OUT" "$name"
	fi
}

artifact_capture_enabled()
{
	[ "$GST_CAPTURE_ARTIFACTS" = "1" ] && [ -n "$CURRENT_CASE" ]
}

register_artifact()
{
	local kind=$1
	local path=$2

	CASE_ARTIFACT_KINDS+=("$kind")
	CASE_ARTIFACT_PATHS+=("$path")
}

append_artifact_or_fake_sink()
{
	local kind=$1
	local ext=$2
	local path

	if artifact_capture_enabled; then
		path="$artifact_dir/$(safe_token "$CURRENT_CASE").$(safe_token "$kind").$ext"
		CMD+=("!" filesink "location=$path")
		register_artifact "$kind" "$path"
	else
		CMD+=("!" fakesink sync=false)
	fi
}

append_fake_sink()
{
	CMD+=("!" fakesink sync=false)
}

artifact_path_for_kind()
{
	local want=$1
	local i

	for i in "${!CASE_ARTIFACT_KINDS[@]}"; do
		if [ "${CASE_ARTIFACT_KINDS[$i]}" = "$want" ]; then
			printf "%s" "${CASE_ARTIFACT_PATHS[$i]}"
			return 0
		fi
	done
	return 1
}

psnr_plane_from_log()
{
	local log=$1
	local plane=$2

	grep -Eo "${plane}:([0-9.]+|inf)" "$log" | tail -n 1 | cut -d: -f2
}

# verify_10bit_chroma <raw_pix_fmt> <planar_pix_fmt> <width> <height>
#
# Decodes the same generated H.265 input in software, scales it to the same
# geometry, and requires the captured hardware output's U and V planes to match
# within GST_CHROMA_MIN_PSNR.  Luma is reported but not gated here: a
# wrong-offset UV read leaves luma clean, which is exactly how this defect class
# hides from a luma-only or run-only check.
verify_10bit_chroma()
{
	local raw_fmt=$1
	local planar_fmt=$2
	local w=$3
	local h=$4
	local hw ref stats frames frame_bytes hw_bytes u v ok=0

	[ "$GST_CHROMA_CHECK" = "1" ] || return 0

	if ! command -v ffmpeg >/dev/null 2>&1; then
		printf "chroma check: FAIL (ffmpeg absent; install it or set GST_CHROMA_CHECK=0)\n" >&2
		return 1
	fi

	if ! hw=$(artifact_path_for_kind decoded) || [ ! -s "$hw" ]; then
		printf "chroma check: FAIL (no captured output to verify; enable GST_CAPTURE_ARTIFACTS=1 or set GST_CHROMA_CHECK=0)\n" >&2
		return 1
	fi

	case "$raw_fmt" in
	nv12) frame_bytes=$((w * h * 3 / 2)) ;;
	nv16) frame_bytes=$((w * h * 2)) ;;
	*)
		printf "chroma check: FAIL (unhandled raw format %s)\n" "$raw_fmt" >&2
		return 1
		;;
	esac

	hw_bytes=$(wc -c < "$hw")
	frames=$((hw_bytes / frame_bytes))
	if [ "$frames" -lt 1 ]; then
		printf "chroma check: FAIL (captured %s B < one %sx%s %s frame of %s B)\n" \
			"$hw_bytes" "$w" "$h" "$raw_fmt" "$frame_bytes" >&2
		return 1
	fi

	ref="$artifact_dir/$(safe_token "$CURRENT_CASE").chroma-ref.$raw_fmt"
	stats="$artifact_dir/$(safe_token "$CURRENT_CASE").chroma-psnr.log"

	if ! ffmpeg -hide_banner -loglevel error -y \
		-i "$GENERATED_INPUT_PATH" \
		-frames:v "$frames" \
		-vf "scale=${w}:${h}" -pix_fmt "$raw_fmt" \
		-f rawvideo "$ref" 2>>"$stats"; then
		printf "chroma check: FAIL (software reference decode failed; see %s)\n" \
			"$stats" >&2
		return 1
	fi

	if ! ffmpeg -hide_banner -y \
		-f rawvideo -pix_fmt "$raw_fmt" -s "${w}x${h}" -i "$ref" \
		-f rawvideo -pix_fmt "$raw_fmt" -s "${w}x${h}" -i "$hw" \
		-filter_complex "[0:v]format=${planar_fmt}[ref];[1:v]format=${planar_fmt}[test];[ref][test]psnr" \
		-f null - >>"$stats" 2>&1; then
		printf "chroma check: FAIL (PSNR comparison failed; see %s)\n" "$stats" >&2
		return 1
	fi

	u=$(psnr_plane_from_log "$stats" u)
	v=$(psnr_plane_from_log "$stats" v)
	if [ -z "$u" ] || [ -z "$v" ]; then
		printf "chroma check: FAIL (no per-plane PSNR in %s)\n" "$stats" >&2
		return 1
	fi

	printf "chroma check: %s frames, y=%s u=%s v=%s (floor %s dB)\n" \
		"$frames" "$(psnr_plane_from_log "$stats" y)" "$u" "$v" \
		"$GST_CHROMA_MIN_PSNR"

	ok=$(awk -v u="$u" -v v="$v" -v f="$GST_CHROMA_MIN_PSNR" \
		'BEGIN {
			if (u == "inf") u = 1e9
			if (v == "inf") v = 1e9
			print (u + 0 >= f + 0 && v + 0 >= f + 0) ? 1 : 0
		}')
	if [ "$ok" != "1" ]; then
		printf "chroma check: FAIL (u=%s v=%s below the %s dB floor -- chroma read from the wrong plane offset?)\n" \
			"$u" "$v" "$GST_CHROMA_MIN_PSNR" >&2
		return 1
	fi
	return 0
}

# Which 10-bit cases carry a CPU-readable output worth content-checking.  The
# plain fakesink cases emit the decoder's native compact NV12_10/NV16_10, which
# is not a raw format ffmpeg can read back, so they stay liveness-only.
verify_10bit_chroma_for_case()
{
	case "$CURRENT_CASE" in
	generated_dec_h265_10_rga_scale)
		verify_10bit_chroma nv12 yuv420p "$GST_SCALE_WIDTH" "$GST_SCALE_HEIGHT"
		;;
	generated_dec_h265_10_env_disable_nv12_10)
		verify_10bit_chroma nv12 yuv420p "$GST_WIDTH" "$GST_HEIGHT"
		;;
	generated_dec_h265_422_10_rga_scale)
		verify_10bit_chroma nv16 yuv422p "$GST_SCALE_WIDTH" "$GST_SCALE_HEIGHT"
		;;
	generated_dec_h265_422_10_env_disable_nv16_10)
		verify_10bit_chroma nv16 yuv422p "$GST_WIDTH" "$GST_HEIGHT"
		;;
	*)
		return 0
		;;
	esac
}

get_var()
{
	local name=$1
	printf "%s" "${!name:-}"
}

require_var()
{
	local name=$1
	local value

	value=$(get_var "$name")
	if [ -z "$value" ]; then
		BUILD_ERROR="missing required env var $name"
		return 3
	fi

	printf "%s" "$value"
}

encoded_artifact_ext()
{
	case "$1" in
	mpph264enc)
		printf "h264"
		;;
	mpph265enc)
		printf "h265"
		;;
	*)
		printf "bin"
		;;
	esac
}

build_videotest_encode_base()
{
	local encoder=$1
	local format=$2
	local buffers=$3
	shift 3

	CMD=(
		gst-launch-1.0 -q
		videotestsrc "num-buffers=$buffers" is-live=false pattern=smpte
		"!" "video/x-raw,format=$format,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE"
		"!" "$encoder"
	)

	while [ "$#" -gt 0 ]; do
		CMD+=("$1")
		shift
	done
}

build_videotest_encode()
{
	build_videotest_encode_base "$@"

	CMD+=("!" fakesink sync=false)
}

build_videotest_encode_artifact()
{
	local encoder=$1
	local ext

	build_videotest_encode_base "$@"
	ext=$(encoded_artifact_ext "$encoder")
	append_artifact_or_fake_sink encoded "$ext"
}

build_videotest_roundtrip()
{
	local encoder=$1
	local parser=$2
	local buffers=$3
	shift 3

	CMD=(
		gst-launch-1.0 -q
		videotestsrc "num-buffers=$buffers" is-live=false pattern=smpte
		"!" "video/x-raw,format=NV12,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE"
		"!" "$encoder" zero-copy-pkt=true
		"!" "$parser"
		"!" mppvideodec
	)

	while [ "$#" -gt 0 ]; do
		CMD+=("$1")
		shift
	done

	CMD+=("!" fakesink sync=false)
}

run_videotest_encode_env_unaligned_vstride()
{
	CMD=(
		env
		GST_MPP_ENC_UNALIGNED_VSTRIDE=1
		gst-launch-1.0 -q
		videotestsrc "num-buffers=$GST_FORMAT_MATRIX_BUFFERS" is-live=false pattern=smpte
		"!" "video/x-raw,format=NV12,width=$GST_WIDTH,height=$GST_UNALIGNED_HEIGHT,framerate=$GST_FRAMERATE"
		"!" mpph264enc zero-copy-pkt=true
		"!" fakesink sync=false
	)
	printf "encoding H.264 with unaligned vstride env default: "
	print_current_command
	run_current_command
}

run_videotest_encode_env_max_pending()
{
	CMD=(
		env
		"GST_MPP_ENC_MAX_PENDING=$GST_ENC_MAX_PENDING"
		gst-launch-1.0 -q
		videotestsrc "num-buffers=$GST_NUM_BUFFERS" is-live=false pattern=smpte
		"!" "video/x-raw,format=NV12,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE"
		"!" mpph264enc zero-copy-pkt=true
		"!" fakesink sync=false
	)
	printf "encoding H.264 with max-pending env default (%s): " "$GST_ENC_MAX_PENDING"
	print_current_command
	run_current_command
}

run_videotest_encode_env_no_rga()
{
	CMD=(
		env
		GST_MPP_NO_RGA=1
		gst-launch-1.0 -q
		videotestsrc "num-buffers=$GST_NUM_BUFFERS" is-live=false pattern=smpte
		"!" "video/x-raw,format=NV12,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE"
		"!" mpph264enc zero-copy-pkt=true
		"!" fakesink sync=false
	)
	printf "encoding H.264 with RGA disabled by env: "
	print_current_command
	run_current_command
}

run_gst_inspect_vp8enc_alias()
{
	local output

	CMD=(env GST_MPP_VP8ENC_FAKE_VP8ENC=1 gst-inspect-1.0 vp8enc)
	printf "inspecting vp8enc alias with GST_MPP_VP8ENC_FAKE_VP8ENC=1: "
	print_current_command

	if [ "$GST_TIMEOUT" = "0" ]; then
		output=$("${CMD[@]}")
	else
		output=$(timeout "$GST_TIMEOUT" "${CMD[@]}")
	fi

	printf "%s\n" "$output"
	case "$output" in
	*"Rockchip Mpp VP8 Encoder"*)
		return 0
		;;
	*)
		printf "vp8enc alias did not resolve to Rockchip MPP VP8 encoder\n" >&2
		return 1
		;;
	esac
}

append_videotest_jpeg_roundtrip_pipeline()
{
	CMD+=(
		videotestsrc "num-buffers=$GST_FORMAT_MATRIX_BUFFERS" is-live=false pattern=smpte
		"!" "video/x-raw,format=NV12,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE"
		"!" mppjpegenc
		"!" jpegparse
		"!" mppjpegdec
	)

	while [ "$#" -gt 0 ]; do
		CMD+=("$1")
		shift
	done

	CMD+=("!" fakesink sync=false)
}

build_videotest_jpeg_roundtrip()
{
	CMD=(gst-launch-1.0 -q)
	append_videotest_jpeg_roundtrip_pipeline "$@"
}

build_videotest_jpeg_roundtrip_env_format()
{
	local format=$1

	CMD=(env "GST_MPP_JPEGDEC_DEFAULT_FORMAT=$format" gst-launch-1.0 -q)
	append_videotest_jpeg_roundtrip_pipeline
}

build_videoflip_rga()
{
	local format=$1
	local method=$2

	CMD=(
		env
		GST_VIDEO_FLIP_USE_RGA=1
		gst-launch-1.0 -q
		videotestsrc "num-buffers=$GST_FORMAT_MATRIX_BUFFERS" is-live=false pattern=smpte
		"!" "video/x-raw,format=$format,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE"
		"!" videoflip "method=$method"
		"!" fakesink sync=false
	)
}

build_rgaconvert()
{
	local src_format=$1
	local dst_format=$2
	local dst_width=$3
	local dst_height=$4

	CMD=(
		gst-launch-1.0 -q
		videotestsrc "num-buffers=$GST_FORMAT_MATRIX_BUFFERS" is-live=false pattern=smpte
		"!" "video/x-raw,format=$src_format,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE"
		"!" "$GST_RGACONVERT_ELEMENT"
		"!" "video/x-raw,format=$dst_format,width=$dst_width,height=$dst_height"
		"!" fakesink sync=false
	)
}

build_decode()
{
	local input_var=$1
	local parser=$2
	local input
	shift 2

	input=$(require_var "$input_var") || return $?
	CMD=(gst-launch-1.0 -q filesrc "location=$input" "!" "$parser" "!" mppvideodec)

	while [ "$#" -gt 0 ]; do
		CMD+=("$1")
		shift
	done

	append_artifact_or_fake_sink decoded raw
}

build_decode_env()
{
	local input_var=$1
	local parser=$2
	local env_name=$3
	local env_value=$4
	local input
	shift 4

	input=$(require_var "$input_var") || return $?
	CMD=(
		env
		"$env_name=$env_value"
		gst-launch-1.0 -q
		filesrc "location=$input"
		"!" "$parser"
		"!" mppvideodec
	)

	while [ "$#" -gt 0 ]; do
		CMD+=("$1")
		shift
	done

	append_artifact_or_fake_sink decoded raw
}

build_transcode()
{
	local input_var=$1
	local parser=$2
	local encoder=$3
	local ext
	local input
	shift 3

	input=$(require_var "$input_var") || return $?
	CMD=(gst-launch-1.0 -q filesrc "location=$input" "!" "$parser" "!" mppvideodec)

	while [ "$#" -gt 0 ]; do
		CMD+=("$1")
		shift
	done

	ext=$(encoded_artifact_ext "$encoder")
	CMD+=("!" "$encoder" zero-copy-pkt=true)
	append_artifact_or_fake_sink encoded "$ext"
}

select_generated_codec()
{
	local codec=$1

	GENERATED_WIDTH=$GST_WIDTH
	GENERATED_HEIGHT=$GST_HEIGHT

	case "$codec" in
	h264)
		GENERATED_ENCODER=mpph264enc
		GENERATED_ENCODER_ARGS=(zero-copy-pkt=true)
		GENERATED_MUXER=
		GENERATED_PARSER=h264parse
		GENERATED_SUFFIX=h264
		;;
	h265)
		GENERATED_ENCODER=mpph265enc
		GENERATED_ENCODER_ARGS=(zero-copy-pkt=true)
		GENERATED_MUXER=
		GENERATED_PARSER=h265parse
		GENERATED_SUFFIX=h265
		;;
	vp8)
		GENERATED_ENCODER=vp8enc
		GENERATED_ENCODER_ARGS=()
		GENERATED_MUXER=ivfmux
		GENERATED_PARSER=ivfparse
		GENERATED_SUFFIX=ivf
		;;
	vp9)
		# GStreamer has no ivfmux element, so package the VP9 elementary
		# stream into IVF with the ffmpeg generator (mirrors av1 below).
		GENERATED_ENCODER=__ffmpeg_libvpx_vp9
		GENERATED_ENCODER_ARGS=()
		GENERATED_MUXER=
		GENERATED_PARSER=ivfparse
		GENERATED_SUFFIX=ivf
		;;
	av1)
		GENERATED_ENCODER=__ffmpeg_libaom_av1
		GENERATED_ENCODER_ARGS=()
		GENERATED_MUXER=
		GENERATED_PARSER=ivfparse
		GENERATED_SUFFIX=ivf
		;;
	h263)
		GENERATED_ENCODER=__ffmpeg_h263
		GENERATED_ENCODER_ARGS=()
		GENERATED_MUXER=
		GENERATED_PARSER=h263parse
		GENERATED_SUFFIX=h263
		GENERATED_WIDTH=352
		GENERATED_HEIGHT=288
		;;
	mpeg2)
		GENERATED_ENCODER=__ffmpeg_mpeg2video
		GENERATED_ENCODER_ARGS=()
		GENERATED_MUXER=
		GENERATED_PARSER=mpegvideoparse
		GENERATED_SUFFIX=m2v
		;;
	mpeg4)
		GENERATED_ENCODER=__ffmpeg_mpeg4
		GENERATED_ENCODER_ARGS=()
		GENERATED_MUXER=
		GENERATED_PARSER=mpeg4videoparse
		GENERATED_SUFFIX=m4v
		;;
	*)
		printf "unknown generated codec: %s\n" "$codec" >&2
		return 4
		;;
	esac
}

ensure_generated_input()
{
	local codec=$1
	local ffmpeg_codec
	local ffmpeg_format

	select_generated_codec "$codec" || return $?
	GENERATED_INPUT_PATH=$(generated_cache_path generated-input "$codec" "$GENERATED_SUFFIX")
	if [ -s "$GENERATED_INPUT_PATH" ]; then
		return 0
	fi

	if [ "$GENERATED_ENCODER" = "__ffmpeg_libaom_av1" ] ||
		[ "$GENERATED_ENCODER" = "__ffmpeg_libvpx_vp9" ]; then
		if [ "$GENERATED_ENCODER" = "__ffmpeg_libvpx_vp9" ]; then
			CMD=(
				"$GST_GENERATOR"
				-y
				-f lavfi
				-i "testsrc2=size=${GENERATED_WIDTH}x${GENERATED_HEIGHT}:rate=${GST_FRAMERATE}"
				-frames:v "$GST_GENERATED_INPUT_BUFFERS"
				-pix_fmt yuv420p
				-c:v libvpx-vp9
				-cpu-used 8
				-row-mt 1
				-crf 42
				-b:v 0
				-f ivf
				"$GENERATED_INPUT_PATH"
			)
		else
		CMD=(
			"$GST_GENERATOR"
			-y
			-f lavfi
			-i "testsrc2=size=${GENERATED_WIDTH}x${GENERATED_HEIGHT}:rate=${GST_FRAMERATE}"
			-frames:v "$GST_GENERATED_INPUT_BUFFERS"
			-pix_fmt yuv420p
			-c:v libaom-av1
			-cpu-used 8
			-row-mt 1
			-crf 42
			-b:v 0
			-f ivf
			"$GENERATED_INPUT_PATH"
		)
		fi
		printf "generating %s input: " "$codec"
		print_current_command
		run_current_command || return $?
		if [ ! -s "$GENERATED_INPUT_PATH" ]; then
			printf "generated %s input is empty: %s\n" "$codec" \
				"$GENERATED_INPUT_PATH" >&2
			return 1
		fi
		return 0
	fi

	if [[ "$GENERATED_ENCODER" == __ffmpeg_* ]]; then
		case "$GENERATED_ENCODER" in
		__ffmpeg_h263)
			ffmpeg_codec=h263
			ffmpeg_format=h263
			;;
		__ffmpeg_mpeg2video)
			ffmpeg_codec=mpeg2video
			ffmpeg_format=mpeg2video
			;;
		__ffmpeg_mpeg4)
			ffmpeg_codec=mpeg4
			ffmpeg_format=m4v
			;;
		*)
			printf "unknown ffmpeg generated encoder: %s\n" \
				"$GENERATED_ENCODER" >&2
			return 4
			;;
		esac

		CMD=(
			"$GST_GENERATOR"
			-hide_banner
			-loglevel error
			-y
			-f lavfi
			-i "testsrc2=size=${GENERATED_WIDTH}x${GENERATED_HEIGHT}:rate=${GST_FRAMERATE}"
			-frames:v "$GST_GENERATED_INPUT_BUFFERS"
			-pix_fmt yuv420p
			-c:v "$ffmpeg_codec"
			-f "$ffmpeg_format"
			"$GENERATED_INPUT_PATH"
		)
		printf "generating %s input: " "$codec"
		print_current_command
		run_current_command || return $?
		if [ ! -s "$GENERATED_INPUT_PATH" ]; then
			printf "generated %s input is empty: %s\n" "$codec" \
				"$GENERATED_INPUT_PATH" >&2
			return 1
		fi
		return 0
	fi

	CMD=(
		gst-launch-1.0 -q
		videotestsrc "num-buffers=$GST_GENERATED_INPUT_BUFFERS" is-live=false pattern=smpte
		"!" "video/x-raw,format=NV12,width=$GENERATED_WIDTH,height=$GENERATED_HEIGHT,framerate=$GST_FRAMERATE"
		"!" "$GENERATED_ENCODER" "${GENERATED_ENCODER_ARGS[@]}"
	)
	if [ -n "$GENERATED_MUXER" ]; then
		CMD+=("!" "$GENERATED_MUXER")
	else
		CMD+=("!" "$GENERATED_PARSER")
	fi
	CMD+=("!" filesink "location=$GENERATED_INPUT_PATH")
	printf "generating %s input: " "$codec"
	print_current_command
	run_current_command || return $?
	if [ ! -s "$GENERATED_INPUT_PATH" ]; then
		printf "generated %s input is empty: %s\n" "$codec" \
			"$GENERATED_INPUT_PATH" >&2
		return 1
	fi
}

generated_h265_10_cache_path()
{
	local variant=$1
	local pix_fmt=$2
	local framerate

	framerate=$(safe_token "$GST_FRAMERATE")
	printf "%s/generated-input-h265-%s-%s-%sx%s-%s-%sframes.%s" \
		"$GST_GENERATED_INPUT_CACHE" "$variant" "$pix_fmt" \
		"$GST_WIDTH" "$GST_HEIGHT" "$framerate" \
		"$GST_GENERATED_INPUT_BUFFERS" h265
}

ensure_generated_h265_10_input()
{
	local variant=$1
	local pix_fmt=$2
	local profile=$3

	GENERATED_INPUT_PATH=$(generated_h265_10_cache_path "$variant" "$pix_fmt")
	if [ -s "$GENERATED_INPUT_PATH" ]; then
		return 0
	fi

	if ! command -v "$GST_GENERATOR" >/dev/null 2>&1; then
		BUILD_ERROR="missing $GST_GENERATOR to generate $variant H.265 input"
		printf "%s\n" "$BUILD_ERROR" >&2
		return 3
	fi

	mkdir -p "$GST_GENERATED_INPUT_CACHE"
	CMD=(
		"$GST_GENERATOR" -hide_banner -loglevel error -y
		-f lavfi
		-i "testsrc2=size=${GST_WIDTH}x${GST_HEIGHT}:rate=${GST_FRAMERATE}"
		-frames:v "$GST_GENERATED_INPUT_BUFFERS"
		-vf "format=$pix_fmt"
		-c:v libx265
		-preset ultrafast
		-profile:v "$profile"
		-pix_fmt "$pix_fmt"
		-x265-params log-level=error:keyint=30:min-keyint=30:scenecut=0
		-f hevc
		"$GENERATED_INPUT_PATH"
	)
	printf "generating %s H.265 input: " "$variant"
	print_current_command
	run_current_command || return $?
	if [ ! -s "$GENERATED_INPUT_PATH" ]; then
		printf "generated %s H.265 input is empty: %s\n" "$variant" \
			"$GENERATED_INPUT_PATH" >&2
		return 1
	fi
}

select_generated_mp4_codec()
{
	local codec=$1

	select_generated_codec "$codec" || return $?
	GENERATED_MP4_SUFFIX=mp4

	case "$codec" in
	h264)
		GENERATED_MP4_PARSER=h264parse
		GENERATED_MP4_CAPS=video/x-h264,stream-format=avc,alignment=au
		;;
	h265)
		GENERATED_MP4_PARSER=h265parse
		GENERATED_MP4_CAPS=video/x-h265,stream-format=hvc1,alignment=au
		;;
	*)
		printf "no generated MP4 profile for codec: %s\n" "$codec" >&2
		return 4
		;;
	esac
}

ensure_generated_mp4_input()
{
	local codec=$1

	select_generated_mp4_codec "$codec" || return $?
	GENERATED_MP4_INPUT_PATH=$(generated_cache_path generated-mp4 "$codec" \
		"$GENERATED_MP4_SUFFIX")
	if [ -s "$GENERATED_MP4_INPUT_PATH" ]; then
		return 0
	fi

	CMD=(
		gst-launch-1.0 -q
		videotestsrc "num-buffers=$GST_GENERATED_INPUT_BUFFERS" is-live=false pattern=smpte
		"!" "video/x-raw,format=NV12,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE"
		"!" "$GENERATED_ENCODER" "${GENERATED_ENCODER_ARGS[@]}"
		"!" "$GENERATED_MP4_PARSER" config-interval=-1
		"!" "$GENERATED_MP4_CAPS"
		"!" mp4mux
		"!" filesink "location=$GENERATED_MP4_INPUT_PATH"
	)
	printf "generating %s MP4 input: " "$codec"
	print_current_command
	run_current_command || return $?
	if [ ! -s "$GENERATED_MP4_INPUT_PATH" ]; then
		printf "generated %s MP4 input is empty: %s\n" "$codec" \
			"$GENERATED_MP4_INPUT_PATH" >&2
		return 1
	fi
}

generate_encoded_segment()
{
	local codec=$1
	local path=$2
	local width=$3
	local height=$4
	local pattern=$5
	local buffers=$6

	select_generated_codec "$codec" || return $?
	CMD=(
		gst-launch-1.0 -q
		videotestsrc "num-buffers=$buffers" is-live=false "pattern=$pattern"
		"!" "video/x-raw,format=NV12,width=$width,height=$height,framerate=$GST_FRAMERATE"
		"!" "$GENERATED_ENCODER" "${GENERATED_ENCODER_ARGS[@]}"
	)
	if [ -n "$GENERATED_MUXER" ]; then
		CMD+=("!" "$GENERATED_MUXER")
	else
		CMD+=("!" "$GENERATED_PARSER")
	fi
	CMD+=("!" filesink "location=$path")
	printf "generating %s segment %s: " "$codec" "$path"
	print_current_command
	run_current_command || return $?
	if [ ! -s "$path" ]; then
		printf "generated %s segment is empty: %s\n" "$codec" "$path" >&2
		return 1
	fi
}

ensure_generated_renegotiate_input()
{
	local codec=$1
	local first_path
	local second_path

	select_generated_codec "$codec" || return $?
	GENERATED_INPUT_PATH=$(generated_cache_path generated-renegotiate "$codec" "$GENERATED_SUFFIX")
	first_path="$OUT/generated-renegotiate-a.$GENERATED_SUFFIX"
	second_path="$OUT/generated-renegotiate-b.$GENERATED_SUFFIX"
	if [ -s "$GENERATED_INPUT_PATH" ]; then
		return 0
	fi

	generate_encoded_segment "$codec" "$first_path" "$GST_WIDTH" "$GST_HEIGHT" \
		smpte "$GST_CAPS_RENEGOTIATE_BUFFERS" || return $?
	generate_encoded_segment "$codec" "$second_path" "$GST_SCALE_WIDTH" \
		"$GST_SCALE_HEIGHT" ball "$GST_CAPS_RENEGOTIATE_BUFFERS" || return $?
	cat "$first_path" "$second_path" > "$GENERATED_INPUT_PATH"
	if [ ! -s "$GENERATED_INPUT_PATH" ]; then
		printf "generated %s renegotiation input is empty: %s\n" "$codec" \
			"$GENERATED_INPUT_PATH" >&2
		return 1
	fi
}

run_generated_decode()
{
	local codec=$1
	shift

	ensure_generated_input "$codec" || return $?
	CMD=(gst-launch-1.0 -q filesrc "location=$GENERATED_INPUT_PATH" "!" "$GENERATED_PARSER" "!" mppvideodec)

	while [ "$#" -gt 0 ]; do
		CMD+=("$1")
		shift
	done

	append_artifact_or_fake_sink decoded raw
	printf "decoding generated %s input: " "$codec"
	print_current_command
	run_current_command
}

run_generated_decode_fakesink()
{
	local codec=$1
	shift

	ensure_generated_input "$codec" || return $?
	CMD=(gst-launch-1.0 -q filesrc "location=$GENERATED_INPUT_PATH" "!" "$GENERATED_PARSER" "!" mppvideodec)

	while [ "$#" -gt 0 ]; do
		CMD+=("$1")
		shift
	done

	append_fake_sink
	printf "decoding generated %s input to fakesink: " "$codec"
	print_current_command
	run_current_command
}

run_generated_mp4_decode()
{
	local codec=$1

	ensure_generated_mp4_input "$codec" || return $?
	CMD=(
		gst-launch-1.0 -q
		filesrc "location=$GENERATED_MP4_INPUT_PATH"
		"!" qtdemux name=demux
		demux.video_0
		"!" queue
		"!" "$GENERATED_MP4_PARSER"
		"!" mppvideodec
	)
	append_artifact_or_fake_sink decoded-mp4 raw
	printf "decoding generated %s MP4 input with codec_data: " "$codec"
	print_current_command
	run_current_command
}

run_generated_mp4_transcode()
{
	local codec=$1
	local encoder=$2
	local ext

	ensure_generated_mp4_input "$codec" || return $?
	ext=$(encoded_artifact_ext "$encoder")
	CMD=(
		gst-launch-1.0 -q
		filesrc "location=$GENERATED_MP4_INPUT_PATH"
		"!" qtdemux name=demux
		demux.video_0
		"!" queue
		"!" "$GENERATED_MP4_PARSER"
		"!" mppvideodec
		"!" "$encoder" zero-copy-pkt=true
	)
	append_artifact_or_fake_sink encoded-mp4-transcode "$ext"
	printf "transcoding generated %s MP4 input with codec_data: " "$codec"
	print_current_command
	run_current_command
}

run_generated_decode_env_strict()
{
	local codec=$1

	ensure_generated_input "$codec" || return $?
	CMD=(
		env
		GST_MPP_DEC_DEFAULT_IGNORE_ERROR=0
		GST_MPP_DEC_DEFAULT_FAST_MODE=0
		gst-launch-1.0 -q
		filesrc "location=$GENERATED_INPUT_PATH"
		"!" "$GENERATED_PARSER"
		"!" mppvideodec
	)
	append_artifact_or_fake_sink decoded raw
	printf "decoding generated %s input with strict env defaults: " "$codec"
	print_current_command
	run_current_command
}

run_generated_decode_env_dmabuf()
{
	local codec=$1

	ensure_generated_input "$codec" || return $?
	CMD=(
		env
		GST_MPP_DEC_DMA_FEATURE=1
		gst-launch-1.0 -q
		filesrc "location=$GENERATED_INPUT_PATH"
		"!" "$GENERATED_PARSER"
		"!" mppvideodec
	)
	append_artifact_or_fake_sink decoded raw
	printf "decoding generated %s input with DMA env default: " "$codec"
	print_current_command
	run_current_command
}

run_generated_decode_env_no_rga()
{
	local codec=$1

	ensure_generated_input "$codec" || return $?
	CMD=(
		env
		GST_MPP_NO_RGA=1
		gst-launch-1.0 -q
		filesrc "location=$GENERATED_INPUT_PATH"
		"!" "$GENERATED_PARSER"
		"!" mppvideodec
	)
	append_artifact_or_fake_sink decoded raw
	printf "decoding generated %s input with RGA disabled by env: " "$codec"
	print_current_command
	run_current_command
}

run_generated_decode_env_format()
{
	local codec=$1
	local format=$2

	ensure_generated_input "$codec" || return $?
	CMD=(
		env
		"GST_MPP_VIDEODEC_DEFAULT_FORMAT=$format"
		gst-launch-1.0 -q
		filesrc "location=$GENERATED_INPUT_PATH"
		"!" "$GENERATED_PARSER"
		"!" mppvideodec
	)
	append_artifact_or_fake_sink decoded raw
	printf "decoding generated %s input with %s env default format: " \
		"$codec" "$format"
	print_current_command
	run_current_command
}

run_generated_decode_env_fbc()
{
	local codec=$1
	local env_name=${2:-GST_MPP_VIDEODEC_DEFAULT_FBC}

	ensure_generated_input "$codec" || return $?
	CMD=(
		env
		"$env_name=1"
		gst-launch-1.0 -q
		filesrc "location=$GENERATED_INPUT_PATH"
		"!" "$GENERATED_PARSER"
		"!" mppvideodec
	)
	append_fake_sink
	printf "decoding generated %s input with %s env default: " "$codec" "$env_name"
	print_current_command
	run_current_command
}

run_generated_h265_10_decode()
{
	local variant=$1
	local pix_fmt=$2
	local profile=$3
	shift 3

	ensure_generated_h265_10_input "$variant" "$pix_fmt" "$profile" ||
		return $?
	CMD=(gst-launch-1.0 -q filesrc "location=$GENERATED_INPUT_PATH" "!" h265parse "!" mppvideodec)

	while [ "$#" -gt 0 ]; do
		CMD+=("$1")
		shift
	done

	append_artifact_or_fake_sink decoded raw
	printf "decoding generated %s H.265 input: " "$variant"
	print_current_command
	run_current_command || return $?
	verify_10bit_chroma_for_case
}

run_generated_h265_10_decode_env()
{
	local variant=$1
	local pix_fmt=$2
	local profile=$3
	local env_name=$4
	local env_value=$5

	ensure_generated_h265_10_input "$variant" "$pix_fmt" "$profile" ||
		return $?
	CMD=(
		env
		"$env_name=$env_value"
		gst-launch-1.0 -q
		filesrc "location=$GENERATED_INPUT_PATH"
		"!" h265parse
		"!" mppvideodec
	)
	append_artifact_or_fake_sink decoded raw
	printf "decoding generated %s H.265 input with %s=%s: " \
		"$variant" "$env_name" "$env_value"
	print_current_command
	run_current_command || return $?
	verify_10bit_chroma_for_case
}

run_generated_decode_env_rfbc()
{
	local codec=$1

	ensure_generated_input "$codec" || return $?
	CMD=(
		env
		GST_MPP_DEC_FBC_IS_RFBC=1
		gst-launch-1.0 -q
		filesrc "location=$GENERATED_INPUT_PATH"
		"!" "$GENERATED_PARSER"
		"!" mppvideodec fbc=true
	)
	append_fake_sink
	printf "decoding generated %s FBC input as RFBC with env override: " "$codec"
	print_current_command
	run_current_command
}

run_generated_renegotiate_decode()
{
	local codec=$1
	shift

	ensure_generated_renegotiate_input "$codec" || return $?
	CMD=(gst-launch-1.0 -q filesrc "location=$GENERATED_INPUT_PATH" "!" "$GENERATED_PARSER" "!" mppvideodec)

	while [ "$#" -gt 0 ]; do
		CMD+=("$1")
		shift
	done

	append_artifact_or_fake_sink decoded-renegotiate raw
	printf "decoding generated renegotiating %s input: " "$codec"
	print_current_command
	run_current_command
}

run_event_generated_decode()
{
	local codec=$1
	local action=$2

	ensure_generated_input "$codec" || return $?
	build_event_generated_decode "$action"
	printf "event-driving generated %s decode (%s): " "$codec" "$action"
	print_current_command
	run_current_command
}

run_generated_transcode()
{
	local codec=$1
	local encoder=$2
	local ext
	shift 2

	ensure_generated_input "$codec" || return $?
	CMD=(gst-launch-1.0 -q filesrc "location=$GENERATED_INPUT_PATH" "!" "$GENERATED_PARSER" "!" mppvideodec)

	while [ "$#" -gt 0 ]; do
		CMD+=("$1")
		shift
	done

	ext=$(encoded_artifact_ext "$encoder")
	CMD+=("!" "$encoder" zero-copy-pkt=true)
	append_artifact_or_fake_sink encoded "$ext"
	printf "transcoding generated %s input: " "$codec"
	print_current_command
	run_current_command
}

run_generated_afbc_transcode()
{
	local codec=$1
	local encoder=$2
	local env_name=${3:-}
	local ext

	ensure_generated_input "$codec" || return $?
	ext=$(encoded_artifact_ext "$encoder")

	if [ -n "$env_name" ]; then
		CMD=(env "$env_name=1" gst-launch-1.0 -q)
	else
		CMD=(gst-launch-1.0 -q)
	fi
	CMD+=(
		filesrc "location=$GENERATED_INPUT_PATH"
		"!" "$GENERATED_PARSER"
		"!" mppvideodec fbc=true
		"!" "$encoder" zero-copy-pkt=true
	)
	if [ -z "$env_name" ]; then
		CMD+=(arm-afbc=true)
	fi
	append_artifact_or_fake_sink encoded-afbc "$ext"

	if [ -n "$env_name" ]; then
		printf "transcoding generated %s AFBC input with %s default: " \
			"$codec" "$env_name"
	else
		printf "transcoding generated %s AFBC input: " "$codec"
	fi
	print_current_command
	run_current_command
}

append_display_sink()
{
	local -a sink_args=()

	CMD+=("!" "$GST_DISPLAY_SINK")
	if [ -n "$GST_DISPLAY_SINK_ARGS" ]; then
		read -r -a sink_args <<< "$GST_DISPLAY_SINK_ARGS"
		CMD+=("${sink_args[@]}")
	fi
	CMD+=(sync=false)
}

append_kmssrc()
{
	local dma_feature=${1:-true}
	local -a source_args=()

	CMD+=(
		kmssrc
		"num-buffers=$GST_KMS_CAPTURE_BUFFERS"
		sync-fb=false
		sync-vblank=false
		framerate-limit=30
	)
	if [ "$dma_feature" = "true" ]; then
		CMD+=(dma-feature=true)
	fi
	if [ -n "$GST_KMS_SRC_ARGS" ]; then
		read -r -a source_args <<< "$GST_KMS_SRC_ARGS"
		CMD+=("${source_args[@]}")
	fi
}

build_kms_capture()
{
	CMD=(gst-launch-1.0 -q)
	append_kmssrc
	CMD+=("!" fakesink sync=false)
}

build_kms_capture_encode()
{
	local encoder=$1

	CMD=(gst-launch-1.0 -q)
	append_kmssrc
	CMD+=("!" "$encoder" zero-copy-pkt=true "!" fakesink sync=false)
}

build_kms_capture_env_dmabuf_encode()
{
	local encoder=$1

	CMD=(env GST_KMSSRC_DMA_FEATURE=1 gst-launch-1.0 -q)
	append_kmssrc false
	CMD+=("!" "$encoder" zero-copy-pkt=true "!" fakesink sync=false)
}

build_kms_capture_display()
{
	CMD=(gst-launch-1.0 -q)
	append_kmssrc
	append_display_sink
}

run_generated_display_decode()
{
	local codec=$1
	local mode=$2
	local env_name=${3:-}

	ensure_generated_input "$codec" || return $?
	if [ -n "$env_name" ]; then
		CMD=(env "$env_name=1" gst-launch-1.0 -q)
	else
		CMD=(gst-launch-1.0 -q)
	fi
	CMD+=(
		filesrc "location=$GENERATED_INPUT_PATH"
		"!" "$GENERATED_PARSER"
		"!" mppvideodec dma-feature=true
	)
	if [ "$mode" = "afbc" ]; then
		CMD+=(fbc=true)
	fi
	append_display_sink
	if [ -n "$env_name" ]; then
		printf "displaying generated %s %s input through %s with %s=1: " \
			"$codec" "$mode" "$GST_DISPLAY_SINK" "$env_name"
	else
		printf "displaying generated %s %s input through %s: " \
			"$codec" "$mode" "$GST_DISPLAY_SINK"
	fi
	print_current_command
	run_current_command
}

run_generated_parallel_decode()
{
	local first_codec=$1
	local second_codec=$2
	local first_path
	local first_parser
	local second_path
	local second_parser

	ensure_generated_input "$first_codec" || return $?
	first_path=$GENERATED_INPUT_PATH
	first_parser=$GENERATED_PARSER
	ensure_generated_input "$second_codec" || return $?
	second_path=$GENERATED_INPUT_PATH
	second_parser=$GENERATED_PARSER

	CMD=(
		gst-launch-1.0 -q
		filesrc "location=$first_path" "!" "$first_parser" "!" mppvideodec "!" fakesink sync=false
		filesrc "location=$second_path" "!" "$second_parser" "!" mppvideodec "!" fakesink sync=false
	)
	printf "parallel decoding generated %s/%s inputs: " \
		"$first_codec" "$second_codec"
	print_current_command
	run_current_command
}

run_generated_parallel_transcode()
{
	local first_codec=$1
	local first_encoder=$2
	local second_codec=$3
	local second_encoder=$4
	local first_path
	local first_parser
	local second_path
	local second_parser

	ensure_generated_input "$first_codec" || return $?
	first_path=$GENERATED_INPUT_PATH
	first_parser=$GENERATED_PARSER
	ensure_generated_input "$second_codec" || return $?
	second_path=$GENERATED_INPUT_PATH
	second_parser=$GENERATED_PARSER

	CMD=(
		gst-launch-1.0 -q
		filesrc "location=$first_path" "!" "$first_parser" "!" mppvideodec "!" "$first_encoder" zero-copy-pkt=true "!" fakesink sync=false
		filesrc "location=$second_path" "!" "$second_parser" "!" mppvideodec "!" "$second_encoder" zero-copy-pkt=true "!" fakesink sync=false
	)
	printf "parallel transcoding generated %s/%s inputs: " \
		"$first_codec" "$second_codec"
	print_current_command
	run_current_command
}

build_parallel_encode()
{
	CMD=(
		gst-launch-1.0 -q
		videotestsrc "num-buffers=$GST_NUM_BUFFERS" is-live=false pattern=ball
		"!" "video/x-raw,format=NV12,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE"
		"!" tee name=t
		t. "!" queue "!" mpph264enc zero-copy-pkt=true "!" fakesink sync=false
		t. "!" queue "!" mpph264enc zero-copy-pkt=true "!" fakesink sync=false
	)
}

build_parallel_roundtrip()
{
	CMD=(
		gst-launch-1.0 -q
		videotestsrc "num-buffers=$GST_NUM_BUFFERS" is-live=false pattern=ball
		"!" "video/x-raw,format=NV12,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE"
		"!" tee name=t
		t. "!" queue "!" mpph264enc zero-copy-pkt=true "!" h264parse "!" mppvideodec "!" fakesink sync=false
		t. "!" queue "!" mpph264enc zero-copy-pkt=true "!" h264parse "!" mppvideodec "!" fakesink sync=false
	)
}

build_caps_renegotiate_encode()
{
	local encoder=$1

	CMD=(
		gst-launch-1.0 -q
		concat name=c
		"!" "$encoder" zero-copy-pkt=true
		"!" fakesink sync=false
		videotestsrc "num-buffers=$GST_CAPS_RENEGOTIATE_BUFFERS" is-live=false pattern=smpte
		"!" "video/x-raw,format=NV12,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE"
		"!" queue
		"!" c.
		videotestsrc "num-buffers=$GST_CAPS_RENEGOTIATE_BUFFERS" is-live=false pattern=ball
		"!" "video/x-raw,format=NV12,width=$GST_SCALE_WIDTH,height=$GST_SCALE_HEIGHT,framerate=$GST_FRAMERATE"
		"!" queue
		"!" c.
	)
}

build_event_harness()
{
	local action=$1
	local target=$2
	local pipeline=$3

	CMD=(
		"$GST_EVENT_HARNESS"
		"--action=$action"
		"--target=$target"
		"--trigger-buffers=$GST_EVENT_TRIGGER_BUFFERS"
		"--post-buffers=$GST_EVENT_POST_BUFFERS"
		"--timeout-ms=$GST_EVENT_TIMEOUT_MS"
		"--pipeline=$pipeline"
	)
}

build_eos_loop_harness()
{
	local pipeline=$1

	CMD=(
		"$GST_EVENT_HARNESS"
		"--action=eos-loop"
		"--loops=$GST_EOS_LOOPS"
		"--timeout-ms=$GST_EVENT_TIMEOUT_MS"
		"--pipeline=$pipeline"
	)
}

build_event_encode()
{
	local action=$1
	local encoder=$2
	local pipeline

	pipeline="videotestsrc num-buffers=$GST_NUM_BUFFERS is-live=false pattern=smpte "
	pipeline+="! video/x-raw,format=NV12,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE "
	pipeline+="! identity sleep-time=$GST_EVENT_SLEEP_US "
	pipeline+="! $encoder name=target zero-copy-pkt=true "
	pipeline+="! fakesink sync=false"
	build_event_harness "$action" target "$pipeline"
}

build_event_generated_decode()
{
	local action=$1
	local pipeline

	pipeline="filesrc location=$GENERATED_INPUT_PATH "
	pipeline+="! $GENERATED_PARSER "
	pipeline+="! identity sleep-time=$GST_EVENT_SLEEP_US "
	pipeline+="! mppvideodec name=target "
	pipeline+="! fakesink sync=false"
	build_event_harness "$action" target "$pipeline"
}

build_eos_loop_encode()
{
	local encoder=$1
	local pipeline

	pipeline="videotestsrc num-buffers=$GST_STATE_LOOP_BUFFERS is-live=false pattern=smpte "
	pipeline+="! video/x-raw,format=NV12,width=$GST_WIDTH,height=$GST_HEIGHT,framerate=$GST_FRAMERATE "
	pipeline+="! $encoder zero-copy-pkt=true "
	pipeline+="! fakesink sync=false"
	build_eos_loop_harness "$pipeline"
}

build_eos_loop_generated_decode()
{
	local pipeline

	pipeline="filesrc location=$GENERATED_INPUT_PATH "
	pipeline+="! $GENERATED_PARSER "
	pipeline+="! mppvideodec "
	pipeline+="! fakesink sync=false"
	build_eos_loop_harness "$pipeline"
}

build_case_command()
{
	local case_name=$1

	BUILD_ERROR=
	CMD=()

	case "$case_name" in
	gst_inspect_rockchipmpp)
		CMD=(gst-inspect-1.0 rockchipmpp)
		;;
	gst_inspect_mppvideodec)
		CMD=(gst-inspect-1.0 mppvideodec)
		;;
	gst_inspect_mpph264enc)
		CMD=(gst-inspect-1.0 mpph264enc)
		;;
	gst_inspect_mpph265enc)
		CMD=(gst-inspect-1.0 mpph265enc)
		;;
	gst_inspect_mppvp8enc)
		CMD=(gst-inspect-1.0 mppvp8enc)
		;;
	gst_inspect_vp8enc_alias)
		CMD=(__builtin_gst_inspect_vp8enc_alias)
		;;
	gst_inspect_mppjpegenc)
		CMD=(gst-inspect-1.0 mppjpegenc)
		;;
	gst_inspect_mppjpegdec)
		CMD=(gst-inspect-1.0 mppjpegdec)
		;;
	gst_inspect_mppvpxalphadecodebin)
		CMD=(gst-inspect-1.0 mppvpxalphadecodebin)
		;;
	gst_inspect_videoflip)
		CMD=(gst-inspect-1.0 videoflip)
		;;
	gst_inspect_rgaconvert)
		CMD=(gst-inspect-1.0 "$GST_RGACONVERT_ELEMENT")
		;;
	gst_inspect_display_sink)
		CMD=(gst-inspect-1.0 "$GST_DISPLAY_SINK")
		;;
	gst_inspect_kmssrc)
		CMD=(gst-inspect-1.0 kmssrc)
		;;
	enc_h264_nv12)
		build_videotest_encode mpph264enc NV12 "$GST_NUM_BUFFERS" zero-copy-pkt=true
		;;
	enc_h265_nv12)
		build_videotest_encode mpph265enc NV12 "$GST_NUM_BUFFERS" zero-copy-pkt=true
		;;
	enc_h264_control_props)
		build_videotest_encode mpph264enc NV12 "$GST_FORMAT_MATRIX_BUFFERS" \
			header-mode=each-idr sei-mode=one-frame rc-mode=vbr \
			gop=12 max-reenc=2 bps=250000 bps-min=100000 bps-max=500000 \
			max-pending=2 zero-copy-pkt=false
		;;
	enc_h265_control_props)
		build_videotest_encode mpph265enc NV12 "$GST_FORMAT_MATRIX_BUFFERS" \
			header-mode=each-idr sei-mode=one-frame rc-mode=vbr \
			gop=12 max-reenc=2 bps=250000 bps-min=100000 bps-max=500000 \
			max-pending=2 zero-copy-pkt=false
		;;
	enc_h264_rc_cbr)
		build_videotest_encode_artifact mpph264enc NV12 "$GST_FORMAT_MATRIX_BUFFERS" \
			rc-mode=cbr bps=250000 bps-min=230000 bps-max=270000 \
			qp-init=28 zero-copy-pkt=true
		;;
	enc_h264_rc_fixqp)
		build_videotest_encode_artifact mpph264enc NV12 "$GST_FORMAT_MATRIX_BUFFERS" \
			rc-mode=fixqp qp-init=30 zero-copy-pkt=true
		;;
	enc_h265_rc_cbr)
		build_videotest_encode_artifact mpph265enc NV12 "$GST_FORMAT_MATRIX_BUFFERS" \
			rc-mode=cbr bps=250000 bps-min=230000 bps-max=270000 \
			qp-init=28 zero-copy-pkt=true
		;;
	enc_h265_rc_fixqp)
		build_videotest_encode_artifact mpph265enc NV12 "$GST_FORMAT_MATRIX_BUFFERS" \
			rc-mode=fixqp qp-init=30 zero-copy-pkt=true
		;;
	enc_h264_qp_profile_props)
		build_videotest_encode mpph264enc NV12 "$GST_FORMAT_MATRIX_BUFFERS" \
			profile=main level=4.1 rc-mode=vbr qp-init=28 \
			qp-min=18 qp-max=42 qp-min-i=18 qp-max-i=38 \
			qp-delta-ip=3 zero-copy-pkt=true
		;;
	enc_h265_qp_props)
		build_videotest_encode mpph265enc NV12 "$GST_FORMAT_MATRIX_BUFFERS" \
			rc-mode=vbr qp-init=28 qp-min=18 qp-max=42 \
			qp-min-i=18 qp-max-i=38 qp-delta-ip=3 \
			zero-copy-pkt=true
		;;
	enc_h264_env_no_rga)
		CMD=(__builtin_encode_env_no_rga)
		;;
	enc_h264_env_max_pending)
		CMD=(__builtin_encode_env_max_pending)
		;;
	enc_h264_env_unaligned_vstride)
		CMD=(__builtin_encode_env_unaligned_vstride)
		;;
	enc_vp8_nv12)
		build_videotest_encode mppvp8enc NV12 "$GST_FORMAT_MATRIX_BUFFERS"
		;;
	enc_vp8_qp_props)
		build_videotest_encode mppvp8enc NV12 "$GST_FORMAT_MATRIX_BUFFERS" \
			qp-init=36 qp-min=10 qp-max=80 qp-min-i=8 qp-max-i=70 \
			qp-delta-ip=4
		;;
	enc_jpeg_nv12)
		build_videotest_encode mppjpegenc NV12 "$GST_FORMAT_MATRIX_BUFFERS"
		;;
	enc_jpeg_qf_props)
		build_videotest_encode mppjpegenc NV12 "$GST_FORMAT_MATRIX_BUFFERS" \
			q-factor=72 qf-min=50 qf-max=90
		;;
	enc_h264_i420)
		build_videotest_encode mpph264enc I420 "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h264_yuy2)
		build_videotest_encode mpph264enc YUY2 "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h264_uyvy)
		build_videotest_encode mpph264enc UYVY "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h264_rgb16)
		build_videotest_encode mpph264enc RGB16 "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h264_argb)
		build_videotest_encode mpph264enc ARGB "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h264_abgr)
		build_videotest_encode mpph264enc ABGR "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h264_xrgb)
		build_videotest_encode mpph264enc xRGB "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h264_xbgr)
		build_videotest_encode mpph264enc xBGR "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h265_i420)
		build_videotest_encode mpph265enc I420 "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h265_yuy2)
		build_videotest_encode mpph265enc YUY2 "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h265_uyvy)
		build_videotest_encode mpph265enc UYVY "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h265_rgb16)
		build_videotest_encode mpph265enc RGB16 "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h265_argb)
		build_videotest_encode mpph265enc ARGB "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h265_abgr)
		build_videotest_encode mpph265enc ABGR "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h265_xrgb)
		build_videotest_encode mpph265enc xRGB "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h265_xbgr)
		build_videotest_encode mpph265enc xBGR "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h264_nv24)
		build_videotest_encode mpph264enc NV24 "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h264_y444)
		build_videotest_encode mpph264enc Y444 "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h265_nv24)
		build_videotest_encode mpph265enc NV24 "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h265_y444)
		build_videotest_encode mpph265enc Y444 "$GST_FORMAT_MATRIX_BUFFERS" \
			zero-copy-pkt=true
		;;
	enc_h264_bgrx_rga_rotate)
		build_videotest_encode mpph264enc BGRx "$GST_NUM_BUFFERS" \
			rotation=90 "width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h264_bgrx_rga_rotate_180)
		build_videotest_encode mpph264enc BGRx "$GST_NUM_BUFFERS" \
			rotation=180 "width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h264_bgrx_rga_rotate_270)
		build_videotest_encode mpph264enc BGRx "$GST_NUM_BUFFERS" \
			rotation=270 "width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h265_rgba_rga_scale)
		build_videotest_encode mpph265enc RGBA "$GST_NUM_BUFFERS" \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h264_nv21_rga_scale)
		build_videotest_encode mpph264enc NV21 "$GST_FORMAT_MATRIX_BUFFERS" \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h264_i420_rga_scale)
		build_videotest_encode mpph264enc I420 "$GST_FORMAT_MATRIX_BUFFERS" \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h264_yv12_rga_scale)
		build_videotest_encode mpph264enc YV12 "$GST_FORMAT_MATRIX_BUFFERS" \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h264_bgr16_rga_scale)
		build_videotest_encode mpph264enc BGR16 "$GST_FORMAT_MATRIX_BUFFERS" \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h264_rgb_rga_scale)
		build_videotest_encode mpph264enc RGB "$GST_FORMAT_MATRIX_BUFFERS" \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h264_bgr_rga_scale)
		build_videotest_encode mpph264enc BGR "$GST_FORMAT_MATRIX_BUFFERS" \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h264_bgra_rga_scale)
		build_videotest_encode mpph264enc BGRA "$GST_FORMAT_MATRIX_BUFFERS" \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h264_rgbx_rga_scale)
		build_videotest_encode mpph264enc RGBx "$GST_FORMAT_MATRIX_BUFFERS" \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h264_nv16_rga_scale)
		build_videotest_encode mpph264enc NV16 "$GST_FORMAT_MATRIX_BUFFERS" \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	enc_h264_nv61_rga_scale)
		build_videotest_encode mpph264enc NV61 "$GST_FORMAT_MATRIX_BUFFERS" \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" \
			zero-copy-pkt=true
		;;
	roundtrip_h264_nv12)
		build_videotest_roundtrip mpph264enc h264parse "$GST_NUM_BUFFERS"
		;;
	roundtrip_h265_nv12)
		build_videotest_roundtrip mpph265enc h265parse "$GST_NUM_BUFFERS"
		;;
	roundtrip_h264_rga_rotate)
		build_videotest_roundtrip mpph264enc h264parse "$GST_NUM_BUFFERS" \
			rotation=90 "width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=BGRx
		;;
	roundtrip_h264_rga_rotate_270)
		build_videotest_roundtrip mpph264enc h264parse "$GST_NUM_BUFFERS" \
			rotation=270 "width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=BGRx
		;;
	roundtrip_jpeg_nv12)
		build_videotest_jpeg_roundtrip
		;;
	roundtrip_jpeg_format_bgrx)
		build_videotest_jpeg_roundtrip format=BGRx
		;;
	roundtrip_jpeg_env_format_bgrx)
		build_videotest_jpeg_roundtrip_env_format BGRx
		;;
	videoflip_rga_nv12_clockwise)
		build_videoflip_rga NV12 clockwise
		;;
	videoflip_rga_bgrx_clockwise)
		build_videoflip_rga BGRx clockwise
		;;
	videoflip_rga_bgrx_horizontal)
		build_videoflip_rga BGRx horizontal-flip
		;;
	rgaconvert_bgrx_to_nv12)
		build_rgaconvert BGRx NV12 "$GST_SCALE_WIDTH" "$GST_SCALE_HEIGHT"
		;;
	rgaconvert_nv12_to_bgrx)
		build_rgaconvert NV12 BGRx "$GST_SCALE_WIDTH" "$GST_SCALE_HEIGHT"
		;;
	rgaconvert_bgrx_scale)
		build_rgaconvert BGRx BGRx "$GST_SCALE_WIDTH" "$GST_SCALE_HEIGHT"
		;;
	generated_dec_h264_fakesink)
		CMD=(__builtin_generated_decode h264)
		;;
	generated_dec_h265_fakesink)
		CMD=(__builtin_generated_decode h265)
		;;
	generated_dec_h264_dmabuf)
		CMD=(__builtin_generated_decode h264 dma-feature=true)
		;;
	generated_dec_h264_env_dmabuf)
		CMD=(__builtin_generated_decode_env_dmabuf h264)
		;;
	generated_dec_h264_env_no_rga)
		CMD=(__builtin_generated_decode_env_no_rga h264)
		;;
	generated_dec_h265_dmabuf)
		CMD=(__builtin_generated_decode h265 dma-feature=true)
		;;
	generated_dec_h264_mp4_codec_data)
		CMD=(__builtin_generated_mp4_decode h264)
		;;
	generated_dec_h265_mp4_codec_data)
		CMD=(__builtin_generated_mp4_decode h265)
		;;
	generated_dec_h264_strict_props)
		CMD=(__builtin_generated_decode h264 fast-mode=false ignore-error=false)
		;;
	generated_dec_h265_strict_props)
		CMD=(__builtin_generated_decode h265 fast-mode=false ignore-error=false)
		;;
	generated_dec_h264_env_strict_props)
		CMD=(__builtin_generated_decode_env_strict h264)
		;;
	generated_dec_h264_env_format_nv21)
		CMD=(__builtin_generated_decode_env_format h264 NV21)
		;;
	generated_dec_vp8_fakesink)
		CMD=(__builtin_generated_decode vp8)
		;;
	generated_dec_vp8_dmabuf)
		CMD=(__builtin_generated_decode vp8 dma-feature=true)
		;;
	generated_dec_vp9_fakesink)
		CMD=(__builtin_generated_decode vp9)
		;;
	generated_dec_vp9_dmabuf)
		CMD=(__builtin_generated_decode vp9 dma-feature=true)
		;;
	generated_dec_av1_fakesink)
		CMD=(__builtin_generated_decode av1)
		;;
	generated_dec_av1_dmabuf)
		CMD=(__builtin_generated_decode av1 dma-feature=true)
		;;
	generated_dec_h263_fakesink)
		CMD=(__builtin_generated_decode h263)
		;;
	generated_dec_mpeg2_fakesink)
		CMD=(__builtin_generated_decode mpeg2)
		;;
	generated_dec_mpeg4_fakesink)
		CMD=(__builtin_generated_decode mpeg4)
		;;
	generated_dec_h264_renegotiate)
		CMD=(__builtin_generated_renegotiate_decode h264)
		;;
	generated_dec_h265_renegotiate)
		CMD=(__builtin_generated_renegotiate_decode h265)
		;;
	generated_dec_h264_rga_rotate)
		CMD=(__builtin_generated_decode h264 \
			rotation=90 "width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=BGRx)
		;;
	generated_dec_h264_rga_rotate_180)
		CMD=(__builtin_generated_decode h264 \
			rotation=180 "width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=BGRx)
		;;
	generated_dec_h264_rga_rotate_270)
		CMD=(__builtin_generated_decode h264 \
			rotation=270 "width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=BGRx)
		;;
	generated_dec_h265_rga_scale)
		CMD=(__builtin_generated_decode h265 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV21)
		;;
	generated_dec_vp9_rga_scale)
		CMD=(__builtin_generated_decode vp9 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV12)
		;;
	generated_dec_av1_rga_scale)
		CMD=(__builtin_generated_decode av1 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV12)
		;;
	generated_dec_vp8_rga_scale)
		CMD=(__builtin_generated_decode vp8 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV12)
		;;
	generated_dec_h263_rga_scale)
		CMD=(__builtin_generated_decode h263 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV12)
		;;
	generated_dec_mpeg2_rga_scale)
		CMD=(__builtin_generated_decode mpeg2 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV12)
		;;
	generated_dec_mpeg4_rga_scale)
		CMD=(__builtin_generated_decode mpeg4 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV12)
		;;
	generated_transcode_h264_to_h265)
		CMD=(__builtin_generated_transcode h264 mpph265enc)
		;;
	generated_transcode_h265_to_h264)
		CMD=(__builtin_generated_transcode h265 mpph264enc)
		;;
	generated_transcode_h264_mp4_to_h265)
		CMD=(__builtin_generated_mp4_transcode h264 mpph265enc)
		;;
	generated_transcode_h265_mp4_to_h264)
		CMD=(__builtin_generated_mp4_transcode h265 mpph264enc)
		;;
	generated_transcode_vp9_to_h264)
		CMD=(__builtin_generated_transcode vp9 mpph264enc)
		;;
	generated_transcode_av1_to_h264)
		CMD=(__builtin_generated_transcode av1 mpph264enc)
		;;
	generated_transcode_vp8_to_h264)
		CMD=(__builtin_generated_transcode vp8 mpph264enc)
		;;
	generated_transcode_h263_to_h264)
		CMD=(__builtin_generated_transcode h263 mpph264enc)
		;;
	generated_transcode_mpeg2_to_h264)
		CMD=(__builtin_generated_transcode mpeg2 mpph264enc)
		;;
	generated_transcode_mpeg4_to_h264)
		CMD=(__builtin_generated_transcode mpeg4 mpph264enc)
		;;
	generated_transcode_h264_rga_to_h265)
		CMD=(__builtin_generated_transcode h264 mpph265enc \
			rotation=90 "width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV12)
		;;
	generated_transcode_h264_dmabuf_to_h265)
		CMD=(__builtin_generated_transcode h264 mpph265enc dma-feature=true)
		;;
	generated_transcode_h265_dmabuf_to_h264)
		CMD=(__builtin_generated_transcode h265 mpph264enc dma-feature=true)
		;;
	generated_dec_h264_display_dmabuf)
		CMD=(__builtin_generated_display_decode h264 dmabuf)
		;;
	generated_dec_h265_display_dmabuf)
		CMD=(__builtin_generated_display_decode h265 dmabuf)
		;;
	generated_dec_h264_display_afbc)
		CMD=(__builtin_generated_display_decode h264 afbc)
		;;
	generated_dec_h265_display_afbc)
		CMD=(__builtin_generated_display_decode h265 afbc)
		;;
	generated_dec_h264_display_env_no_vsync)
		CMD=(__builtin_generated_display_decode h264 dmabuf KMSSINK_DISABLE_VSYNC)
		;;
	generated_dec_h264_display_env_colorkey)
		CMD=(__builtin_generated_display_decode h264 dmabuf GST_RKXIMAGE_USE_COLORKEY)
		;;
	kms_capture_dmabuf_fakesink)
		build_kms_capture
		;;
	kms_capture_dmabuf_encode_h264)
		build_kms_capture_encode mpph264enc
		;;
	kms_capture_env_dmabuf_encode_h264)
		build_kms_capture_env_dmabuf_encode mpph264enc
		;;
	kms_capture_dmabuf_display)
		build_kms_capture_display
		;;
	caps_renegotiate_h264_nv12)
		build_caps_renegotiate_encode mpph264enc
		;;
	caps_renegotiate_h265_nv12)
		build_caps_renegotiate_encode mpph265enc
		;;
	event_flush_enc_h264)
		build_event_encode flush mpph264enc
		;;
	event_flush_enc_h265)
		build_event_encode flush mpph265enc
		;;
	event_force_key_enc_h264)
		build_event_encode force-key-unit mpph264enc
		;;
	event_force_key_enc_h265)
		build_event_encode force-key-unit mpph265enc
		;;
	event_flush_dec_h264)
		CMD=(__builtin_event_generated_decode h264 flush-seek)
		;;
	event_flush_dec_h265)
		CMD=(__builtin_event_generated_decode h265 flush-seek)
		;;
	eos_loop_enc_h264)
		build_eos_loop_encode mpph264enc
		;;
	eos_loop_enc_h265)
		build_eos_loop_encode mpph265enc
		;;
	eos_loop_dec_h264)
		CMD=(__builtin_eos_loop_generated_decode h264)
		;;
	eos_loop_dec_h265)
		CMD=(__builtin_eos_loop_generated_decode h265)
		;;
	event_seek_enc_h264)
		build_event_encode seek mpph264enc
		;;
	event_seek_enc_h265)
		build_event_encode seek mpph265enc
		;;
	event_seek_dec_h264)
		CMD=(__builtin_event_generated_decode h264 seek)
		;;
	event_seek_dec_h265)
		CMD=(__builtin_event_generated_decode h265 seek)
		;;
	generated_dec_h264_afbc_fakesink)
		CMD=(__builtin_generated_decode h264 fbc=true)
		;;
	generated_dec_h265_afbc_fakesink)
		CMD=(__builtin_generated_decode h265 fbc=true)
		;;
	generated_dec_h264_env_fbc)
		CMD=(__builtin_generated_decode_env_fbc h264)
		;;
	generated_dec_h264_env_arm_afbc)
		CMD=(__builtin_generated_decode_env_fbc h264 GST_MPP_VIDEODEC_DEFAULT_ARM_AFBC)
		;;
	generated_dec_h264_env_rfbc)
		CMD=(__builtin_generated_decode_env_rfbc h264)
		;;
	generated_dec_h265_10_fakesink)
		CMD=(__builtin_generated_h265_10_decode main10 yuv420p10le main10)
		;;
	generated_dec_h265_10_rga_scale)
		CMD=(__builtin_generated_h265_10_decode main10 yuv420p10le main10 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV12)
		;;
	generated_dec_h265_10_env_disable_nv12_10)
		CMD=(__builtin_generated_h265_10_decode_env main10 yuv420p10le main10 \
			GST_MPP_DEC_DISABLE_NV12_10 1)
		;;
	generated_dec_h265_422_10_fakesink)
		CMD=(__builtin_generated_h265_10_decode main422_10 yuv422p10le main422-10)
		;;
	generated_dec_h265_422_10_rga_scale)
		CMD=(__builtin_generated_h265_10_decode main422_10 yuv422p10le main422-10 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV16)
		;;
	generated_dec_h265_422_10_env_disable_nv16_10)
		CMD=(__builtin_generated_h265_10_decode_env main422_10 yuv422p10le main422-10 \
			GST_MPP_DEC_DISABLE_NV16_10 1)
		;;
	generated_transcode_h264_afbc_to_h265)
		CMD=(__builtin_generated_afbc_transcode h264 mpph265enc)
		;;
	generated_transcode_h265_afbc_to_h264)
		CMD=(__builtin_generated_afbc_transcode h265 mpph264enc)
		;;
	generated_transcode_h264_env_arm_afbc_to_h265)
		CMD=(__builtin_generated_afbc_transcode h264 mpph265enc GST_MPP_ENC_DEFAULT_ARM_AFBC)
		;;
	generated_dec_h264_crop_meta)
		CMD=(__builtin_generated_decode h264 "crop-rectangle=<16,16,160,120>")
		;;
	generated_dec_h264_rga_rgba_scale)
		CMD=(__builtin_generated_decode h264 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=RGBA)
		;;
	generated_dec_h264_rga_bgra_scale)
		CMD=(__builtin_generated_decode h264 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=BGRA)
		;;
	generated_dec_h264_rga_rgbx_scale)
		CMD=(__builtin_generated_decode h264 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=RGBx)
		;;
	generated_dec_h264_rga_bgrx_scale)
		CMD=(__builtin_generated_decode h264 \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=BGRx)
		;;
	roundtrip_h264_rga_bgr16)
		build_videotest_roundtrip mpph264enc h264parse \
			"$GST_FORMAT_MATRIX_BUFFERS" format=BGR16
		;;
	roundtrip_h264_rga_rgb)
		build_videotest_roundtrip mpph264enc h264parse \
			"$GST_FORMAT_MATRIX_BUFFERS" format=RGB
		;;
	roundtrip_h264_rga_bgr)
		build_videotest_roundtrip mpph264enc h264parse \
			"$GST_FORMAT_MATRIX_BUFFERS" format=BGR
		;;
	roundtrip_h264_rga_nv21)
		build_videotest_roundtrip mpph264enc h264parse \
			"$GST_FORMAT_MATRIX_BUFFERS" format=NV21
		;;
	roundtrip_h264_rga_nv16)
		build_videotest_roundtrip mpph264enc h264parse \
			"$GST_FORMAT_MATRIX_BUFFERS" format=NV16
		;;
	roundtrip_h264_rga_nv61)
		build_videotest_roundtrip mpph264enc h264parse \
			"$GST_FORMAT_MATRIX_BUFFERS" format=NV61
		;;
	roundtrip_h264_rga_i420)
		build_videotest_roundtrip mpph264enc h264parse \
			"$GST_FORMAT_MATRIX_BUFFERS" format=I420
		;;
	roundtrip_h264_rga_yv12)
		build_videotest_roundtrip mpph264enc h264parse \
			"$GST_FORMAT_MATRIX_BUFFERS" format=YV12
		;;
	state_loop_h264_nv12)
		CMD=(__builtin_state_loop enc_h264_nv12 "loops=$GST_STATE_LOOPS")
		;;
	state_loop_roundtrip_h264)
		CMD=(__builtin_state_loop roundtrip_h264_nv12 "loops=$GST_STATE_LOOPS")
		;;
	parallel_enc_h264)
		build_parallel_encode
		;;
	parallel_roundtrip_h264)
		build_parallel_roundtrip
		;;
	parallel_dec_h264)
		CMD=(__builtin_generated_parallel_decode h264 h264)
		;;
	parallel_dec_h265)
		CMD=(__builtin_generated_parallel_decode h265 h265)
		;;
	parallel_dec_mixed_h264_h265)
		CMD=(__builtin_generated_parallel_decode h264 h265)
		;;
	parallel_transcode_mixed_h264_h265)
		CMD=(__builtin_generated_parallel_transcode h264 mpph265enc h265 mpph264enc)
		;;
	dec_h264_fakesink)
		build_decode GST_H264_INPUT h264parse
		;;
	dec_h265_fakesink)
		build_decode GST_H265_INPUT h265parse
		;;
	dec_h264_rga_rotate)
		build_decode GST_H264_INPUT h264parse \
			rotation=90 "width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=BGRx
		;;
	dec_h265_rga_scale)
		build_decode GST_H265_INPUT h265parse \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV21
		;;
	dec_h264_afbc_fakesink)
		build_decode GST_H264_INPUT h264parse fbc=true
		;;
	dec_h265_afbc_fakesink)
		build_decode GST_H265_INPUT h265parse fbc=true
		;;
	dec_h265_10_fakesink)
		build_decode GST_H265_10_INPUT h265parse
		;;
	dec_h265_10_rga_scale)
		build_decode GST_H265_10_INPUT h265parse \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV12
		;;
	dec_h265_10_env_disable_nv12_10)
		build_decode_env GST_H265_10_INPUT h265parse \
			GST_MPP_DEC_DISABLE_NV12_10 1
		;;
	dec_h265_422_10_fakesink)
		build_decode GST_H265_422_10_INPUT h265parse
		;;
	dec_h265_422_10_rga_scale)
		build_decode GST_H265_422_10_INPUT h265parse \
			"width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV16
		;;
	dec_h265_422_10_env_disable_nv16_10)
		build_decode_env GST_H265_422_10_INPUT h265parse \
			GST_MPP_DEC_DISABLE_NV16_10 1
		;;
	transcode_h264_to_h265)
		build_transcode GST_H264_INPUT h264parse mpph265enc
		;;
	transcode_h265_to_h264)
		build_transcode GST_H265_INPUT h265parse mpph264enc
		;;
	transcode_h264_rga_to_h265)
		build_transcode GST_H264_INPUT h264parse mpph265enc \
			rotation=90 "width=$GST_SCALE_WIDTH" "height=$GST_SCALE_HEIGHT" format=NV12
		;;
	*)
		BUILD_ERROR="unknown case $case_name"
		return 4
		;;
	esac
}

snapshot_state()
{
	local label=$1
	local target="$OUT/driver-state-$label.txt"
	local path

	: > "$target"
	for path in /proc/mpp_service /sys/kernel/debug/rk_mpp_rewrite \
		/sys/kernel/debug/rk_rga_rewrite /sys/kernel/debug/rkrga \
		/sys/kernel/debug/mpp_service; do
		if [ -f "$path" ]; then
			{
				printf "== %s ==\n" "$path"
				cat "$path" 2>/dev/null || true
			} >> "$target" 2>/dev/null || true
		elif [ -d "$path" ]; then
			{
				printf "== %s ==\n" "$path"
				find "$path" -maxdepth 2 -type f -print | sort |
					while IFS= read -r file; do
						printf -- "-- %s --\n" "$file"
						cat "$file" 2>/dev/null || true
					done
			} >> "$target" 2>/dev/null || true
		fi
	done
}

record_summary()
{
	local class=$1
	local case_name=$2
	local status=$3
	local elapsed=$4
	local result=$5

	printf "%s\t%s\t%s\t%s\t%s\t%s\n" \
		"$PROFILE" "$class" "$case_name" "$status" "$elapsed" "$result" \
		>> "$summary"
}

record_case_artifacts()
{
	local idx
	local kind
	local path
	local bytes
	local sha
	local metadata
	local invalid=0

	for idx in "${!CASE_ARTIFACT_PATHS[@]}"; do
		kind=${CASE_ARTIFACT_KINDS[$idx]}
		path=${CASE_ARTIFACT_PATHS[$idx]}
		if ! metadata=$(suite_artifact_metadata "$path"); then
			invalid=1
			continue
		fi
		IFS=$'\t' read -r bytes sha <<< "$metadata"

		printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\n" \
			"$PROFILE" "$CURRENT_CLASS" "$CURRENT_CASE" "$kind" \
			"$bytes" "$sha" "$path" >> "$artifact_summary"
	done

	return "$invalid"
}

write_command_file()
{
	local target=$1
	local arg

	: > "$target"
	for arg in "${CMD[@]}"; do
		printf "%q " "$arg" >> "$target"
	done
	printf "\n" >> "$target"
}

print_current_command()
{
	local arg

	for arg in "${CMD[@]}"; do
		printf "%q " "$arg"
	done
	printf "\n"
}

run_current_command()
{
	if [ "$GST_TIMEOUT" = "0" ]; then
		"${CMD[@]}"
	else
		timeout "$GST_TIMEOUT" "${CMD[@]}"
	fi
}

run_case_payload()
{
	local case_name=$1
	local i

	case "$case_name" in
	state_loop_h264_nv12)
		for i in $(seq 1 "$GST_STATE_LOOPS"); do
			printf "state-loop iteration %s/%s\n" "$i" "$GST_STATE_LOOPS"
			build_videotest_encode mpph264enc NV12 "$GST_STATE_LOOP_BUFFERS" zero-copy-pkt=true
			run_current_command || return $?
		done
		;;
	state_loop_roundtrip_h264)
		for i in $(seq 1 "$GST_STATE_LOOPS"); do
			printf "roundtrip state-loop iteration %s/%s\n" "$i" "$GST_STATE_LOOPS"
			build_videotest_roundtrip mpph264enc h264parse "$GST_STATE_LOOP_BUFFERS"
			run_current_command || return $?
		done
		;;
	enc_h264_env_unaligned_vstride)
		run_videotest_encode_env_unaligned_vstride
		;;
	enc_h264_env_max_pending)
		run_videotest_encode_env_max_pending
		;;
	enc_h264_env_no_rga)
		run_videotest_encode_env_no_rga
		;;
	gst_inspect_vp8enc_alias)
		run_gst_inspect_vp8enc_alias
		;;
	generated_dec_h264_env_strict_props)
		run_generated_decode_env_strict "${CMD[1]}"
		;;
	generated_dec_h264_env_dmabuf)
		run_generated_decode_env_dmabuf "${CMD[1]}"
		;;
	generated_dec_h264_env_no_rga)
		run_generated_decode_env_no_rga "${CMD[1]}"
		;;
	generated_dec_h264_env_format_nv21)
		run_generated_decode_env_format "${CMD[1]}" "${CMD[2]}"
		;;
	generated_dec_h264_env_fbc | generated_dec_h264_env_arm_afbc)
		run_generated_decode_env_fbc "${CMD[1]}" "${CMD[2]:-}"
		;;
	generated_dec_h264_env_rfbc)
		run_generated_decode_env_rfbc "${CMD[1]}"
		;;
	generated_dec_h265_10_fakesink | generated_dec_h265_10_rga_scale | \
	generated_dec_h265_422_10_fakesink | generated_dec_h265_422_10_rga_scale)
		run_generated_h265_10_decode "${CMD[1]}" "${CMD[2]}" \
			"${CMD[3]}" "${CMD[@]:4}"
		;;
	generated_dec_h265_10_env_disable_nv12_10 | \
	generated_dec_h265_422_10_env_disable_nv16_10)
		run_generated_h265_10_decode_env "${CMD[1]}" "${CMD[2]}" \
			"${CMD[3]}" "${CMD[4]}" "${CMD[5]}"
		;;
	generated_transcode_h264_afbc_to_h265 | \
	generated_transcode_h265_afbc_to_h264 | \
	generated_transcode_h264_env_arm_afbc_to_h265)
		run_generated_afbc_transcode "${CMD[1]}" "${CMD[2]}" "${CMD[3]:-}"
		;;
	generated_dec_h264_mp4_codec_data | generated_dec_h265_mp4_codec_data)
		run_generated_mp4_decode "${CMD[1]}"
		;;
	generated_dec_h264_fakesink | generated_dec_h265_fakesink | \
	generated_dec_h264_dmabuf | generated_dec_h265_dmabuf | \
	generated_dec_h264_strict_props | generated_dec_h265_strict_props | \
	generated_dec_vp8_fakesink | generated_dec_vp8_dmabuf | \
	generated_dec_vp9_fakesink | generated_dec_vp9_dmabuf | \
	generated_dec_av1_fakesink | generated_dec_av1_dmabuf | \
	generated_dec_h263_fakesink | generated_dec_mpeg2_fakesink | \
	generated_dec_mpeg4_fakesink | \
	generated_dec_h264_rga_rotate | generated_dec_h264_rga_rotate_180 | \
	generated_dec_h264_rga_rotate_270 | generated_dec_h265_rga_scale | \
	generated_dec_vp8_rga_scale | generated_dec_h263_rga_scale | \
	generated_dec_mpeg2_rga_scale | generated_dec_mpeg4_rga_scale | \
	generated_dec_vp9_rga_scale | generated_dec_av1_rga_scale | \
	generated_dec_h264_rga_rgba_scale | generated_dec_h264_rga_bgra_scale | \
	generated_dec_h264_rga_rgbx_scale | generated_dec_h264_rga_bgrx_scale | \
	generated_dec_h264_crop_meta)
		run_generated_decode "${CMD[1]}" "${CMD[@]:2}"
		;;
	generated_dec_h264_afbc_fakesink | generated_dec_h265_afbc_fakesink)
		run_generated_decode_fakesink "${CMD[1]}" "${CMD[@]:2}"
		;;
	generated_dec_h264_renegotiate | generated_dec_h265_renegotiate)
		run_generated_renegotiate_decode "${CMD[1]}" "${CMD[@]:2}"
		;;
	event_flush_dec_h264 | event_flush_dec_h265 | \
	event_seek_dec_h264 | event_seek_dec_h265)
		run_event_generated_decode "${CMD[1]}" "${CMD[2]}"
		;;
	eos_loop_dec_h264 | eos_loop_dec_h265)
		ensure_generated_input "${CMD[1]}" || return $?
		build_eos_loop_generated_decode
		run_current_command
		;;
	generated_transcode_h264_to_h265 | generated_transcode_h265_to_h264 | \
	generated_transcode_h264_rga_to_h265 | \
	generated_transcode_h264_dmabuf_to_h265 | \
	generated_transcode_h265_dmabuf_to_h264 | generated_transcode_vp9_to_h264 | \
	generated_transcode_av1_to_h264 | generated_transcode_vp8_to_h264 | \
	generated_transcode_h263_to_h264 | generated_transcode_mpeg2_to_h264 | \
	generated_transcode_mpeg4_to_h264)
		run_generated_transcode "${CMD[1]}" "${CMD[2]}" "${CMD[@]:3}"
		;;
	generated_transcode_h264_mp4_to_h265 | generated_transcode_h265_mp4_to_h264)
		run_generated_mp4_transcode "${CMD[1]}" "${CMD[2]}"
		;;
	generated_dec_h264_display_dmabuf | generated_dec_h265_display_dmabuf | \
	generated_dec_h264_display_afbc | generated_dec_h265_display_afbc | \
	generated_dec_h264_display_env_no_vsync | generated_dec_h264_display_env_colorkey)
		run_generated_display_decode "${CMD[1]}" "${CMD[2]}" "${CMD[3]:-}"
		;;
	parallel_dec_h264 | parallel_dec_h265 | parallel_dec_mixed_h264_h265)
		run_generated_parallel_decode "${CMD[1]}" "${CMD[2]}" "${CMD[3]:-}"
		;;
	parallel_transcode_mixed_h264_h265)
		run_generated_parallel_transcode "${CMD[1]}" "${CMD[2]}" \
			"${CMD[3]}" "${CMD[4]}"
		;;
	*)
		case "${CMD[0]:-}" in
		__builtin_*)
			printf "internal error: unhandled builtin case %s (%s)\n" \
				"$case_name" "${CMD[0]}" >&2
			return 4
			;;
		esac
		run_current_command
		;;
	esac
}

command_exists()
{
	local exe=$1

	case "$exe" in
	__builtin_*)
		return 0
		;;
	*/*)
		[ -x "$exe" ]
		;;
	*)
		command -v "$exe" >/dev/null 2>&1
		;;
	esac
}

runtime_dispatch_validated()
{
	local case_name=$1

	case "$case_name" in
	state_loop_h264_nv12 | state_loop_roundtrip_h264 | \
	enc_h264_env_unaligned_vstride | enc_h264_env_max_pending | \
	enc_h264_env_no_rga | gst_inspect_vp8enc_alias | \
	generated_dec_h264_env_strict_props | \
	generated_dec_h264_env_dmabuf | generated_dec_h264_env_no_rga | \
	generated_dec_h264_env_format_nv21 | generated_dec_h264_env_fbc | \
	generated_dec_h264_env_arm_afbc | generated_dec_h264_env_rfbc | \
	generated_dec_h265_10_fakesink | generated_dec_h265_10_rga_scale | \
	generated_dec_h265_10_env_disable_nv12_10 | \
	generated_dec_h265_422_10_fakesink | generated_dec_h265_422_10_rga_scale | \
	generated_dec_h265_422_10_env_disable_nv16_10 | \
	generated_transcode_h264_afbc_to_h265 | \
	generated_transcode_h265_afbc_to_h264 | \
	generated_transcode_h264_env_arm_afbc_to_h265 | \
	generated_dec_h264_mp4_codec_data | generated_dec_h265_mp4_codec_data | \
	generated_dec_h264_fakesink | generated_dec_h265_fakesink | \
	generated_dec_h264_dmabuf | generated_dec_h265_dmabuf | \
	generated_dec_h264_strict_props | generated_dec_h265_strict_props | \
	generated_dec_vp8_fakesink | generated_dec_vp8_dmabuf | \
	generated_dec_vp9_fakesink | generated_dec_vp9_dmabuf | \
	generated_dec_av1_fakesink | generated_dec_av1_dmabuf | \
	generated_dec_h263_fakesink | generated_dec_mpeg2_fakesink | \
	generated_dec_mpeg4_fakesink | \
	generated_dec_h264_rga_rotate | generated_dec_h264_rga_rotate_180 | \
	generated_dec_h264_rga_rotate_270 | generated_dec_h265_rga_scale | \
	generated_dec_vp8_rga_scale | generated_dec_h263_rga_scale | \
	generated_dec_mpeg2_rga_scale | generated_dec_mpeg4_rga_scale | \
	generated_dec_vp9_rga_scale | generated_dec_av1_rga_scale | \
	generated_dec_h264_rga_rgba_scale | generated_dec_h264_rga_bgra_scale | \
	generated_dec_h264_rga_rgbx_scale | generated_dec_h264_rga_bgrx_scale | \
	generated_dec_h264_crop_meta | \
	generated_dec_h264_afbc_fakesink | generated_dec_h265_afbc_fakesink | \
	generated_dec_h264_renegotiate | generated_dec_h265_renegotiate | \
	event_flush_dec_h264 | event_flush_dec_h265 | \
	event_seek_dec_h264 | event_seek_dec_h265 | \
	eos_loop_dec_h264 | eos_loop_dec_h265 | \
	generated_transcode_h264_to_h265 | generated_transcode_h265_to_h264 | \
	generated_transcode_h264_rga_to_h265 | \
	generated_transcode_h264_dmabuf_to_h265 | \
	generated_transcode_h265_dmabuf_to_h264 | generated_transcode_vp9_to_h264 | \
	generated_transcode_av1_to_h264 | generated_transcode_vp8_to_h264 | \
	generated_transcode_h263_to_h264 | generated_transcode_mpeg2_to_h264 | \
	generated_transcode_mpeg4_to_h264 | \
	generated_transcode_h264_mp4_to_h265 | \
	generated_transcode_h265_mp4_to_h264 | \
	generated_dec_h264_display_dmabuf | generated_dec_h265_display_dmabuf | \
	generated_dec_h264_display_afbc | generated_dec_h265_display_afbc | \
	generated_dec_h264_display_env_no_vsync | \
	generated_dec_h264_display_env_colorkey | \
	parallel_dec_h264 | parallel_dec_h265 | parallel_dec_mixed_h264_h265 | \
	parallel_transcode_mixed_h264_h265)
		return 0
		;;
	esac

	case "${CMD[0]:-}" in
	__builtin_*)
		return 1
		;;
	esac

	return 0
}

validate_case_build()
{
	local class=$1
	local case_name=$2
	local build_status

	if [ -z "$case_name" ]; then
		return 0
	fi

	CURRENT_CLASS=$class
	CURRENT_CASE=$case_name
	CASE_ARTIFACT_KINDS=()
	CASE_ARTIFACT_PATHS=()

	set +e
	build_case_command "$case_name"
	build_status=$?
	set -e
	if [ "$build_status" -ne 0 ]; then
		printf "invalid\t%s\t%s\t%s\n" "$class" "$case_name" "$BUILD_ERROR" >&2
		return 1
	fi

	if ! runtime_dispatch_validated "$case_name"; then
		printf "invalid\t%s\t%s\tunhandled builtin dispatch %s\n" \
			"$class" "$case_name" "${CMD[0]}" >&2
		return 1
	fi

	printf "valid\t%s\t%s\t%s\n" "$class" "$case_name" "${CMD[0]:-payload}"
}

validate_case_builders()
{
	local case_name
	local validation_failed=0
	local total=0
	local old_capture=$GST_CAPTURE_ARTIFACTS

	GST_CAPTURE_ARTIFACTS=0

	for case_name in $required_cases; do
		total=$((total + 1))
		if ! validate_case_build required "$case_name"; then
			validation_failed=1
		fi
	done

	for case_name in $diagnostic_cases; do
		total=$((total + 1))
		if ! validate_case_build diagnostic "$case_name"; then
			validation_failed=1
		fi
	done

	GST_CAPTURE_ARTIFACTS=$old_capture

	if [ "$validation_failed" -ne 0 ]; then
		return 1
	fi

	printf "validated %s GStreamer case builders\n" "$total"
}

# Print a case's last log lines to the terminal so a failure is readable in
# the run log without opening the per-case file.
show_case_log_tail()
{
	local log=$1
	local lines=${GST_FAIL_LOG_LINES:-15}

	[ "$lines" -gt 0 ] 2>/dev/null || return 0
	[ -s "$log" ] || return 0
	printf '  --- last %s lines of %s ---\n' "$lines" "$log"
	tail -n "$lines" "$log" | sed 's/^/  | /'
}

run_case()
{
	local class=$1
	local case_name=$2
	local log="$OUT/$case_name.log"
	local status_file="$OUT/$case_name.status"
	local command_file="$OUT/$case_name.cmd"
	local start
	local end
	local elapsed
	local status
	local result
	local build_status

	CURRENT_CLASS=$class
	CURRENT_CASE=$case_name
	CASE_ARTIFACT_KINDS=()
	CASE_ARTIFACT_PATHS=()

	if [ -z "$case_name" ]; then
		return
	fi
	case_index=$((case_index + 1))
	suite_progress "case [$case_index/$case_total] $class/$case_name: start"

	set +e
	build_case_command "$case_name"
	build_status=$?
	set -e
	if [ "$build_status" -ne 0 ]; then
		printf "%s\n" "$BUILD_ERROR" > "$log"
		printf "%s\n" "$BUILD_ERROR" > "$status_file"
		if [ "$build_status" -eq 3 ]; then
			status=missing-env
			result=missing-env
		else
			status=unknown
			result=unknown
		fi
		record_summary "$class" "$case_name" "$status" 0 "$result"
		suite_progress "case [$case_index/$case_total] $class/$case_name: done result=$result ($BUILD_ERROR)"
		if [ "$class" = "required" ]; then
			failed=1
		fi
		return
	fi

	if ! command_exists "${CMD[0]}"; then
		printf "missing\n" > "$status_file"
		printf "missing executable: %s\n" "${CMD[0]}" > "$log"
		record_summary "$class" "$case_name" missing 0 missing
		suite_progress "case [$case_index/$case_total] $class/$case_name: done result=missing (${CMD[0]})"
		if [ "$class" = "required" ]; then
			failed=1
		fi
		return
	fi

	write_command_file "$command_file"
	# Persist the rows written so far before the hardware touch: after a
	# hard wedge, the last summary row plus the last PROGRESS line on the
	# terminal name the killer case.
	sync
	start=$(suite_now_ns)
	set +e
	suite_run_strict "$log" run_case_payload "$case_name"
	status=$?
	set -e
	end=$(suite_now_ns)
	elapsed=$(suite_elapsed_s "$start" "$end")

	if [ "$status" -eq 0 ]; then
		if record_case_artifacts 2>> "$log"; then
			result=pass
		else
			status=1
			if [ "$class" = "diagnostic" ]; then
				result=diagnostic-fail
			else
				result=fail
				failed=1
			fi
		fi
	elif [ "$status" -eq 124 ]; then
		result="timeout"
		if [ "$class" = "required" ]; then
			failed=1
		fi
	elif [ "$class" = "diagnostic" ]; then
		result=diagnostic-fail
	else
		result=fail
		failed=1
	fi
	printf "%s\n" "$status" > "$status_file"

	record_summary "$class" "$case_name" "$status" "$elapsed" "$result"
	suite_progress "case [$case_index/$case_total] $class/$case_name: done result=$result status=$status elapsed=${elapsed}s"
	if [ "$result" != pass ]; then
		show_case_log_tail "$log"
	fi
}

if [ "$GST_VALIDATE_CASES" = "1" ]; then
	validate_case_builders
	exit $?
fi

case_index=0
case_total=0
for case_name in $required_cases $diagnostic_cases; do
	case_total=$((case_total + 1))
done
suite_progress "gstreamer: $case_total cases (required + diagnostic); per-case logs in $OUT"

suite_progress "preflight: state snapshot and dmesg baseline"
snapshot_state before
if ! suite_dmesg_start "$OUT"; then
	echo "FAIL: dmesg is required but unreadable" >&2
	exit 1
fi
debugfs_counter_snapshot "$OUT/debugfs-counters-before.tsv" \
	mpp /sys/kernel/debug/rk_mpp_rewrite \
	rga /sys/kernel/debug/rk_rga_rewrite

for case_name in $required_cases; do
	run_case required "$case_name"
done

for case_name in $diagnostic_cases; do
	run_case diagnostic "$case_name"
done

suite_progress "postflight: state snapshot, debugfs counters and dmesg scan"
snapshot_state after
debugfs_counter_snapshot "$OUT/debugfs-counters-after.tsv" \
	mpp /sys/kernel/debug/rk_mpp_rewrite \
	rga /sys/kernel/debug/rk_rga_rewrite
debugfs_counter_delta "$OUT/debugfs-counters-before.tsv" \
	"$OUT/debugfs-counters-after.tsv" \
	"$OUT/debugfs-counters-delta.tsv"
if ! suite_dmesg_finish "$OUT"; then
	echo "FAIL: new fatal kernel-log signature or unavailable required dmesg; see $OUT/dmesg-scan.tsv" >&2
	failed=1
fi
tail -n 500 "$OUT/dmesg-after.txt" > "$OUT/dmesg-tail.txt" 2>/dev/null || true
suite_reown_to_invoking_user "$OUT" "$GST_GENERATED_INPUT_CACHE"

echo "$OUT"

if [ "$failed" -ne 0 ]; then
	echo "FAIL: one or more required GStreamer cases failed; see $summary" >&2
	exit 1
fi

exit 0
