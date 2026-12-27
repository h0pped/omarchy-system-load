# Omarchy System Load

CPU, memory and power draw in the [Omarchy](https://omarchy.org) bar, with a card for the details.

## Looks

| Mode | In the bar |
|---|---|
| `bars` (default) | <img src="screenshots/bars.png" width="450" alt="An icon and a level each for CPU, memory and power"> |
| `numbers` | <img src="screenshots/numbers.png" width="450" alt="CPU 23%, memory 64%, power 9W"> |
| `graphs`, the last minute | <img src="screenshots/graphs.png" width="450" alt="A small column graph each for CPU, memory and power"> |
| Under high load | <img src="screenshots/high.png" width="450" alt="The three metrics as filled chips"> |

Pick one in the card, or with:

```bash
omarchy bar set h0pped.system-load mode graphs
```

## Settings

| Setting | Default | What it does |
|---|---|---|
| `mode` | `bars` | The look, as above |
| `cpuHigh` | 85 | CPU counts as high from this many percent |
| `memoryHigh` | 88 | Memory counts as high from this many percent |
| `powerHigh` | 24 | Power counts as high from this many watts |
| `powerFull` | 30 | The watts a full power level or graph stands for |

A metric that stays high for three samples turns into a filled chip. The power defaults suit an M1 Air; for a machine that draws more, raise both:

```bash
omarchy bar set h0pped.system-load powerHigh 60
omarchy bar set h0pped.system-load powerFull 90
```

## Use

<img src="screenshots/card.png" width="400" alt="The card: CPU with a graph and a level for each core, memory, power, load, swap, disk, network, temperatures, the busiest apps, and the choice of look">

Left click opens the card, right click opens btop. In the card: `1` `2` `3` or `←` `→` change the look, `B` opens btop, `Esc` closes.

## Install

```bash
omarchy plugin add https://github.com/h0pped/omarchy-system-load.git --enable
```

It asks where to put the widget. To move it later: `omarchy bar move h0pped.system-load --before omarchy.agents`. To update it: `omarchy plugin update h0pped.system-load`, then `omarchy restart shell`.

It needs `gcc`, for the sampler below, and `gawk`. Without `gcc` the bar shows `–` and says so when you point at it.

After changing the code, run `omarchy restart shell`: the running shell keeps the old version of a plugin it has already loaded.

## How it stays light

Reading files and drawing inside the shell are what cost, so it does little of either.

- `src/sampler.c` reads `/proc/stat`, `/proc/meminfo` and a power sensor every two seconds, outside the shell. It prints a line only when the bar should change, so the shell sleeps through the rest. `src/sampler.sh` builds it at each start, in a private temporary folder that is deleted before it runs, so no built program is kept or reused. That takes a fraction of a second. If the build fails, nothing runs. The sampler takes about 0.005% of one core and 0.2 MB, and ends with the shell.
- Changes under 4% CPU, 2% memory or 2 W aren't drawn, and small ones wait up to eight seconds. Large ones show at the next sample. The open card has the exact numbers.
- Nothing runs while the screen is locked, nor while the bar is hidden or under a fullscreen window, unless the card is open there.
- `src/collect.awk` gathers the card's details and only runs while the card is open or the pointer rests on the widget.

All in all about 0.05% of one core on an M1 Air with bars or numbers. Graphs cost about twice that, as they have to be drawn again to move.

## Power

- **Apple silicon Macs** measure everything they draw, plugged in or not.
- **Other laptops** only know what the battery gives, so power shows while they run on battery and goes away when they are plugged in. It is read every six seconds.
- **Desktops** have nothing that measures it, so power is left out.

It has been used on an M1 Air only. The battery part is tested with made-up batteries.

## Remove

```bash
omarchy plugin remove h0pped.system-load
```

Nothing is left behind, unless you had a version before 1.1.1. Those kept the built sampler, which is no longer used: `rm -r ~/.cache/h0pped.system-load` deletes it.

## Tests

```bash
tests/run
```

Checks the logic, the widget on an invisible screen, then both helpers against the machine it runs on. It needs `qt6-declarative` and `sway`. `tests/screenshots` retakes the pictures above on an invisible screen, with made-up numbers; it also needs ImageMagick.

## Licence

[MIT](LICENSE)
