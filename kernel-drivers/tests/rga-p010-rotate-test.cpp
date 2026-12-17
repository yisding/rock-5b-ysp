// SPDX-FileCopyrightText: 2026 Yi Ding
// SPDX-License-Identifier: Apache-2.0
//
// Content-checked P010 rotate and wide-copy probes through im2d, on CMA dma-bufs.
//
// Each rotate case fills a P010 source with a position-unique luma and chroma
// pattern, rotates it by 90 or 270 degrees with imrotate(), and compares every
// output sample with a CPU-computed rotation (ROT_90 is clockwise in im2d). A
// mismatch is scored against all four transposing orientations, so a result
// rotated the wrong way, or transposed without the flip, is named rather than
// reported as noise.
//
// Every case runs once per buffer path:
//   handle  importbuffer_fd() + wrapbuffer_handle(): the kernel's import path
//   fd      wrapbuffer_fd(): the raw dma-buf fd path, which the rewrite
//           driver's direct-fd preflight checks
// and once per scheduler core set given with --cores (default auto,rga3,rga2).
//
// The wide case copies a P010 image wider than 4096 pixels through both paths
// and requires a bit-exact result. librga hands the kernel a 10-bit vir_w in
// bytes, so above 4096 pixels it exceeds the 8192 pixel bound a preflight that
// treats it as pixels would apply.
//
// Exit 0 when every case passes, 1 when any case fails or is refused, 2 on a
// setup error.
#include <cerrno>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

#include <fcntl.h>
#include <linux/dma-buf.h>
#include <linux/dma-heap.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>

#include <im2d.hpp>
#include <RgaUtils.h>

#define FMT_P010 (0x40 << 8)	/* RK_FORMAT_P010 */

static const char *heap_path = "/dev/dma_heap/default_cma_region";

struct buf {
	int fd = -1;
	uint8_t *mem = nullptr;
	size_t size = 0;
};

static void buf_sync(const struct buf *b, uint64_t flags)
{
	struct dma_buf_sync s = {};

	s.flags = flags;
	if (ioctl(b->fd, DMA_BUF_IOCTL_SYNC, &s) < 0)
		perror("DMA_BUF_IOCTL_SYNC");
}

static int buf_alloc(struct buf *b, size_t size)
{
	struct dma_heap_allocation_data data = {};
	int heap = open(heap_path, O_RDWR | O_CLOEXEC);

	if (heap < 0) {
		fprintf(stderr, "open %s: %s\n", heap_path, strerror(errno));
		return -1;
	}
	data.len = size;
	data.fd_flags = O_RDWR | O_CLOEXEC;
	if (ioctl(heap, DMA_HEAP_IOCTL_ALLOC, &data) < 0) {
		fprintf(stderr, "heap alloc %zu: %s\n", size, strerror(errno));
		close(heap);
		return -1;
	}
	close(heap);
	b->fd = (int)data.fd;
	b->mem = (uint8_t *)mmap(nullptr, size, PROT_READ | PROT_WRITE,
				 MAP_SHARED, b->fd, 0);
	if (b->mem == MAP_FAILED) {
		perror("mmap");
		close(b->fd);
		b->fd = -1;
		b->mem = nullptr;
		return -1;
	}
	b->size = size;
	return 0;
}

static void buf_free(struct buf *b)
{
	if (b->mem)
		munmap(b->mem, b->size);
	if (b->fd >= 0)
		close(b->fd);
	*b = buf();
}

/* P010 geometry: w x h 16-bit luma, then (w/2 x h/2) interleaved 16-bit U,V. */
static size_t p010_size(int w, int h)
{
	return (size_t)w * h * 3;
}

static uint16_t *luma(const struct buf *b)
{
	return (uint16_t *)b->mem;
}

static uint16_t *chroma(const struct buf *b, int w, int h)
{
	return (uint16_t *)(b->mem + (size_t)w * h * 2);
}

/* 10-bit values, distinct under transposition and either flip. */
static uint16_t pat_y(int x, int y)
{
	return (uint16_t)((x * 37 + y * 101 + ((x * y) >> 3)) & 0x3ff);
}

static uint16_t pat_u(int bx, int by)
{
	return (uint16_t)((bx * 13 + by * 59 + 0x40) & 0x3ff);
}

static uint16_t pat_v(int bx, int by)
{
	return (uint16_t)(((bx * 71) ^ (by * 29)) & 0x3ff);
}

static void fill_p010(const struct buf *b, int w, int h)
{
	uint16_t *y = luma(b), *uv = chroma(b, w, h);

	for (int r = 0; r < h; r++)
		for (int c = 0; c < w; c++)
			y[(size_t)r * w + c] = (uint16_t)(pat_y(c, r) << 6);
	for (int r = 0; r < h / 2; r++)
		for (int c = 0; c < w / 2; c++) {
			uv[((size_t)r * (w / 2) + c) * 2] = (uint16_t)(pat_u(c, r) << 6);
			uv[((size_t)r * (w / 2) + c) * 2 + 1] = (uint16_t)(pat_v(c, r) << 6);
		}
}

/*
 * The four orientations that swap width and height. For a source of sw x sh
 * and a destination point (x, y) of the sh x sw result, give the source point.
 */
enum orient { CW, CCW, TRANSPOSE, ANTI_TRANSPOSE, ORIENT_COUNT };
static const char *orient_name[ORIENT_COUNT] = {
	"clockwise (ROT_90)", "counter-clockwise (ROT_270)",
	"transpose (no flip)", "anti-transpose (both flips)",
};

static void src_point(enum orient o, int sw, int sh, int x, int y,
		      int *sx, int *sy)
{
	switch (o) {
	case CW:		*sx = y;		*sy = sh - 1 - x;	break;
	case CCW:		*sx = sw - 1 - y;	*sy = x;		break;
	case TRANSPOSE:		*sx = y;		*sy = x;		break;
	case ANTI_TRANSPOSE:	*sx = sw - 1 - y;	*sy = sh - 1 - x;	break;
	default:		*sx = 0;		*sy = 0;		break;
	}
}

struct plane_score {
	long y_bad = 0, uv_bad = 0;
	int y_maxdiff = 0, uv_maxdiff = 0;
	int first_x = -1, first_y = -1;
	uint16_t first_want = 0, first_got = 0;
};

/* Compare a rotated P010 destination (dw x dh) with source orientation o. */
static plane_score score(const struct buf *src, int sw, int sh,
			 const struct buf *dst, enum orient o)
{
	const int dw = sh, dh = sw;
	const uint16_t *sy = luma(src), *suv = chroma(src, sw, sh);
	const uint16_t *dy = luma(dst), *duv = chroma(dst, dw, dh);
	plane_score s;

	for (int y = 0; y < dh; y++)
		for (int x = 0; x < dw; x++) {
			int px, py;

			src_point(o, sw, sh, x, y, &px, &py);
			uint16_t want = sy[(size_t)py * sw + px];
			uint16_t got = dy[(size_t)y * dw + x];
			if (want == got)
				continue;
			int diff = abs((int)(want >> 6) - (int)(got >> 6));
			if ((got & 0x3f) != 0)
				diff = 0x3ff;	/* low bits set: not a P010 sample */
			if (diff > s.y_maxdiff)
				s.y_maxdiff = diff;
			if (s.y_bad++ == 0) {
				s.first_x = x;
				s.first_y = y;
				s.first_want = want;
				s.first_got = got;
			}
		}
	for (int y = 0; y < dh / 2; y++)
		for (int x = 0; x < dw / 2; x++) {
			int px, py;

			src_point(o, sw / 2, sh / 2, x, y, &px, &py);
			for (int k = 0; k < 2; k++) {
				uint16_t want = suv[((size_t)py * (sw / 2) + px) * 2 + k];
				uint16_t got = duv[((size_t)y * (dw / 2) + x) * 2 + k];
				if (want == got)
					continue;
				int diff = abs((int)(want >> 6) - (int)(got >> 6));
				if ((got & 0x3f) != 0)
					diff = 0x3ff;
				if (diff > s.uv_maxdiff)
					s.uv_maxdiff = diff;
				s.uv_bad++;
			}
		}
	return s;
}

struct core_set {
	const char *name;
	uint64_t mask;
};

enum path { PATH_HANDLE, PATH_FD };
static const char *path_name[] = { "handle", "fd" };

struct imported {
	rga_buffer_handle_t src = 0, dst = 0;
};

static void release(struct imported *im)
{
	if (im->src)
		releasebuffer_handle(im->src);
	if (im->dst)
		releasebuffer_handle(im->dst);
	*im = imported();
}

/* Wrap src (sw x sh) and dst (dw x dh) for the chosen path. */
static int wrap(enum path p, const struct buf *src, int sw, int sh,
		const struct buf *dst, int dw, int dh, struct imported *im,
		rga_buffer_t *s, rga_buffer_t *d)
{
	if (p == PATH_FD) {
		*s = wrapbuffer_fd(src->fd, sw, sh, FMT_P010);
		*d = wrapbuffer_fd(dst->fd, dw, dh, FMT_P010);
		return 0;
	}
	im->src = importbuffer_fd(src->fd, (int)src->size);
	im->dst = importbuffer_fd(dst->fd, (int)dst->size);
	if (!im->src || !im->dst) {
		printf("    import failed: %s\n", imStrError());
		release(im);
		return -1;
	}
	*s = wrapbuffer_handle(im->src, sw, sh, FMT_P010);
	*d = wrapbuffer_handle(im->dst, dw, dh, FMT_P010);
	return 0;
}

static int poison_and_fill(struct buf *src, int sw, int sh, struct buf *dst)
{
	buf_sync(src, DMA_BUF_SYNC_START | DMA_BUF_SYNC_WRITE);
	buf_sync(dst, DMA_BUF_SYNC_START | DMA_BUF_SYNC_WRITE);
	fill_p010(src, sw, sh);
	memset(dst->mem, 0xa5, dst->size);	/* 0xa5a5: low bits set, never valid P010 */
	buf_sync(src, DMA_BUF_SYNC_END | DMA_BUF_SYNC_WRITE);
	buf_sync(dst, DMA_BUF_SYNC_END | DMA_BUF_SYNC_WRITE);
	return 0;
}

/* Returns 1 on pass, 0 on fail, -1 on setup error. */
static int rotate_case(const core_set &core, enum path p, int rotation,
		       int sw, int sh)
{
	const int dw = sh, dh = sw;
	const enum orient want = rotation == IM_HAL_TRANSFORM_ROT_90 ? CW : CCW;
	const char *rot = rotation == IM_HAL_TRANSFORM_ROT_90 ? "rot90" : "rot270";
	struct buf src, dst;
	struct imported im;
	rga_buffer_t s, d;
	int ok = 0;

	printf("case %s %s %s %dx%d -> %dx%d\n", core.name, path_name[p], rot,
	       sw, sh, dw, dh);
	if (buf_alloc(&src, p010_size(sw, sh)) || buf_alloc(&dst, p010_size(dw, dh))) {
		buf_free(&src);
		buf_free(&dst);
		return -1;
	}
	poison_and_fill(&src, sw, sh, &dst);
	if (wrap(p, &src, sw, sh, &dst, dw, dh, &im, &s, &d) < 0)
		goto out;

	{
		IM_STATUS ret = imrotate(s, d, rotation);

		if (ret != IM_STATUS_SUCCESS) {
			printf("    submit refused: %s\n", imStrError(ret));
			goto out;
		}
	}
	buf_sync(&dst, DMA_BUF_SYNC_START | DMA_BUF_SYNC_READ);
	{
		plane_score sc = score(&src, sw, sh, &dst, want);

		if (!sc.y_bad && !sc.uv_bad) {
			printf("    BIT-EXACT\n");
			ok = 1;
		} else {
			printf("    CORRUPT: luma %ld/%d samples differ (max %d), chroma %ld/%d (max %d)\n",
			       sc.y_bad, dw * dh, sc.y_maxdiff,
			       sc.uv_bad, dw * dh / 2, sc.uv_maxdiff);
			printf("    first luma mismatch at (%d,%d): want %04x got %04x\n",
			       sc.first_x, sc.first_y, sc.first_want, sc.first_got);
			for (int o = 0; o < ORIENT_COUNT; o++) {
				plane_score alt = score(&src, sw, sh, &dst, (enum orient)o);

				printf("      vs %-28s luma %ld differ, chroma %ld differ\n",
				       orient_name[o], alt.y_bad, alt.uv_bad);
			}
		}
	}
	buf_sync(&dst, DMA_BUF_SYNC_END | DMA_BUF_SYNC_READ);
out:
	release(&im);
	buf_free(&src);
	buf_free(&dst);
	return ok;
}

static int wide_copy_case(const core_set &core, enum path p, int w, int h)
{
	struct buf src, dst;
	struct imported im;
	rga_buffer_t s, d;
	int ok = 0;

	printf("case %s %s copy %dx%d (vir_w %d bytes)\n", core.name,
	       path_name[p], w, h, w * 2);
	if (buf_alloc(&src, p010_size(w, h)) || buf_alloc(&dst, p010_size(w, h))) {
		buf_free(&src);
		buf_free(&dst);
		return -1;
	}
	poison_and_fill(&src, w, h, &dst);
	if (wrap(p, &src, w, h, &dst, w, h, &im, &s, &d) < 0)
		goto out;
	{
		IM_STATUS ret = imcopy(s, d);

		if (ret != IM_STATUS_SUCCESS) {
			printf("    submit refused: %s\n", imStrError(ret));
			goto out;
		}
	}
	buf_sync(&dst, DMA_BUF_SYNC_START | DMA_BUF_SYNC_READ);
	if (memcmp(src.mem, dst.mem, src.size) == 0) {
		printf("    BIT-EXACT\n");
		ok = 1;
	} else {
		size_t first = 0;

		while (first < src.size && src.mem[first] == dst.mem[first])
			first++;
		printf("    CORRUPT: first differing byte %zu of %zu (luma plane is %zu bytes)\n",
		       first, src.size, (size_t)w * h * 2);
	}
	buf_sync(&dst, DMA_BUF_SYNC_END | DMA_BUF_SYNC_READ);
out:
	release(&im);
	buf_free(&src);
	buf_free(&dst);
	return ok;
}

/*
 * Device-free check of the reference: build each orientation on the CPU and
 * require the scorer to accept it exactly and reject the other three.
 */
static int self_test(int sw, int sh)
{
	const int dw = sh, dh = sw;
	std::vector<uint8_t> smem(p010_size(sw, sh)), dmem(p010_size(dw, dh));
	struct buf src, dst;
	int bad = 0;

	src.mem = smem.data();
	src.size = smem.size();
	dst.mem = dmem.data();
	dst.size = dmem.size();
	fill_p010(&src, sw, sh);
	for (int o = 0; o < ORIENT_COUNT; o++) {
		uint16_t *dy = luma(&dst), *duv = chroma(&dst, dw, dh);
		const uint16_t *sy = luma(&src), *suv = chroma(&src, sw, sh);

		for (int y = 0; y < dh; y++)
			for (int x = 0; x < dw; x++) {
				int px, py;

				src_point((enum orient)o, sw, sh, x, y, &px, &py);
				dy[(size_t)y * dw + x] = sy[(size_t)py * sw + px];
			}
		for (int y = 0; y < dh / 2; y++)
			for (int x = 0; x < dw / 2; x++) {
				int px, py;

				src_point((enum orient)o, sw / 2, sh / 2, x, y, &px, &py);
				for (int k = 0; k < 2; k++)
					duv[((size_t)y * (dw / 2) + x) * 2 + k] =
						suv[((size_t)py * (sw / 2) + px) * 2 + k];
			}
		for (int c = 0; c < ORIENT_COUNT; c++) {
			plane_score sc = score(&src, sw, sh, &dst, (enum orient)c);
			bool exact = !sc.y_bad && !sc.uv_bad;
			bool luma_distinct = sc.y_bad > 0;
			bool chroma_distinct = sc.uv_bad > 0;

			if (c == o ? !exact : !(luma_distinct && chroma_distinct)) {
				printf("self-test: built %s, scored as %s: luma %ld chroma %ld differ\n",
				       orient_name[o], orient_name[c], sc.y_bad, sc.uv_bad);
				bad++;
			}
		}
	}
	/* A poisoned destination must fail every orientation. */
	memset(dst.mem, 0xa5, dst.size);
	for (int c = 0; c < ORIENT_COUNT; c++) {
		plane_score sc = score(&src, sw, sh, &dst, (enum orient)c);

		if (sc.y_bad != (long)dw * dh || sc.uv_bad != (long)dw * dh / 2) {
			printf("self-test: poisoned destination not fully flagged for %s\n",
			       orient_name[c]);
			bad++;
		}
	}
	src.mem = dst.mem = nullptr;	/* vector-owned; buf_free must not unmap */
	printf("p010-rotate-test self-test %dx%d: %s\n", sw, sh, bad ? "FAIL" : "PASS");
	return bad ? 1 : 0;
}

static void usage(const char *argv0)
{
	fprintf(stderr,
		"usage: %s [--self-test] [--cores rga3,rga2,auto] [--size WxH] [--wide W] [--heap PATH]\n"
		"  --self-test  check the CPU reference and scorer without touching a device\n"
		"  --cores  scheduler core sets to run (default auto,rga3,rga2; auto first)\n"
		"  --size   rotate source size, both even (default 256x128)\n"
		"  --wide   width of the wide P010 copy; 0 skips it (default 4608)\n"
		"  --heap   dma-heap to allocate from (default %s)\n",
		argv0, heap_path);
}

int main(int argc, char **argv)
{
	std::string cores_arg = "auto,rga3,rga2";
	int sw = 256, sh = 128, wide = 4608;
	std::vector<core_set> cores;
	int passed = 0, failed = 0;
	bool selftest = false;

	for (int i = 1; i < argc; i++) {
		std::string a = argv[i];

		if (a == "--self-test") {
			selftest = true;
		} else if (a == "--cores" && i + 1 < argc) {
			cores_arg = argv[++i];
		} else if (a == "--size" && i + 1 < argc) {
			if (sscanf(argv[++i], "%dx%d", &sw, &sh) != 2) {
				usage(argv[0]);
				return 2;
			}
		} else if (a == "--wide" && i + 1 < argc) {
			wide = atoi(argv[++i]);
		} else if (a == "--heap" && i + 1 < argc) {
			heap_path = argv[++i];
		} else {
			usage(argv[0]);
			return a == "-h" || a == "--help" ? 0 : 2;
		}
	}
	if (sw <= 0 || sh <= 0 || (sw | sh) & 1 || wide < 0 || wide & 1) {
		fprintf(stderr, "sizes must be positive and even\n");
		return 2;
	}
	if (selftest)
		return self_test(sw, sh) | self_test(sh, sw) | self_test(64, 64);

	for (size_t pos = 0; pos <= cores_arg.size();) {
		size_t comma = cores_arg.find(',', pos);
		std::string name = cores_arg.substr(pos, comma == std::string::npos ?
						    std::string::npos : comma - pos);

		if (name == "rga3")
			cores.push_back({ "rga3", IM_SCHEDULER_RGA3_CORE0 | IM_SCHEDULER_RGA3_CORE1 });
		else if (name == "rga2")
			cores.push_back({ "rga2", IM_SCHEDULER_RGA2_CORE0 });
		else if (name == "auto") {
			/*
			 * librga refuses imconfig(..., 0) and keeps the last
			 * core per thread, so "auto" means never calling it:
			 * it must come before any explicit core set.
			 */
			if (!cores.empty()) {
				fprintf(stderr, "'auto' must be the first core set\n");
				return 2;
			}
			cores.push_back({ "auto", IM_SCHEDULER_DEFAULT });
		}
		else {
			fprintf(stderr, "unknown core set '%s'\n", name.c_str());
			return 2;
		}
		if (comma == std::string::npos)
			break;
		pos = comma + 1;
	}

	printf("p010-rotate-test: librga %s, heap %s\n",
	       querystring(RGA_VERSION), heap_path);
	for (const core_set &core : cores) {
		IM_STATUS cfg = core.mask == IM_SCHEDULER_DEFAULT ? IM_STATUS_SUCCESS :
				imconfig(IM_CONFIG_SCHEDULER_CORE, core.mask);

		if (cfg != IM_STATUS_SUCCESS) {
			printf("core set %s: imconfig refused: %s\n", core.name,
			       imStrError(cfg));
			failed++;
			continue;
		}
		for (int p = PATH_HANDLE; p <= PATH_FD; p++)
			for (int rot : { IM_HAL_TRANSFORM_ROT_90, IM_HAL_TRANSFORM_ROT_270 }) {
				int r = rotate_case(core, (enum path)p, rot, sw, sh);

				if (r < 0)
					return 2;
				r ? passed++ : failed++;
			}
		if (wide)
			for (int p = PATH_HANDLE; p <= PATH_FD; p++) {
				int r = wide_copy_case(core, (enum path)p, wide, 16);

				if (r < 0)
					return 2;
				r ? passed++ : failed++;
			}
	}

	printf("p010-rotate-test: %s (%d passed, %d failed)\n",
	       failed ? "FAIL" : "PASS", passed, failed);
	return failed ? 1 : 0;
}
