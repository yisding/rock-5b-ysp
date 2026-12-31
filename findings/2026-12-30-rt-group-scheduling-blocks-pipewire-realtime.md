# The forward-port kernel refuses real-time priority to PipeWire

> Scope: kernel package configs in `packaging/ppa/` (forward port, 7.4 rewrite alpha, maxline)
> Source: board journal of 2026-12-19 to 2026-12-30; `/boot/config-*`; Linux 6.18.71
> `init/Kconfig` and `kernel/sched/core.c` `setup_rt_group_sched()`; Armbian build `eee9899a`
> Date: 2026-12-30
> Trust: MEASURED, CONFIG-INSPECTED, SOURCE-INSPECTED

## Result

With `CONFIG_RT_GROUP_SCHED=y` active, the control groups that systemd makes get no
real-time time. `rtkit` then cannot give PipeWire real-time priority, and audio can
drop out under load. Linux 6.16 added `CONFIG_RT_GROUP_SCHED_DEFAULT_DISABLED`, which
keeps the feature in the kernel but off unless `rt_group_sched=1` is on the command
line. Armbian sets it since 2026-11-18 (`eee9899a`). Our forward-port, 7.4 and maxline
configs were older copies and did not.

`rtkit-daemon` messages in the journal of this board, for each kernel:

| Kernel | `…_DEFAULT_DISABLED` | Boots | "Failed to make ourselves RT: Operation not permitted" | "Successfully made thread …" |
|---|---|---|---|---|
| `6.18.68-ysp-rockchip64` (forward port) | not set | 5 | 459 | 0 |
| `6.18.68-ysp-alpha-6.18-rockchip64` | `y` | 1 | 0 | 19 |
| `6.18.68-video-rewrite-kasan-rockchip64` | `y` | 4 | 0 | 21 |

On the 6.18 alpha the `data-loop` threads of PipeWire, WirePlumber and `pipewire-pulse`
run as `SCHED_RR` priority 20.

The forward-port and 7.4 configs set the option since today. It takes effect with the
next build of each package; the published `20261230` packages do not have it.

## Boundary

- Nobody has compared audio quality between the kernels. The table shows refused and
  granted requests, not dropouts.
- The new configs are resolved with `olddefconfig` only, not built or booted.
- On a kernel without the option, `rt_group_sched=0` on the command line should do the
  same. The parameter is in the 6.18.71 source; it has not been tried here.
- The maxline config still lacks the option. Its checksum is pinned in
  `kernel-versions/maxline/verification.md`, so it has to change there too.

## Reproduce

```sh
journalctl -b -t rtkit-daemon -o cat | grep -cE 'Failed to make ourselves RT'
ps -eLo cls,rtprio,comm | grep data-loop      # RR 20 when it works, TS when not
grep RT_GROUP_SCHED "/boot/config-$(uname -r)"
```
