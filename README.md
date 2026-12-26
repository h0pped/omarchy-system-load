# Omarchy System Load

CPU, memory and power draw in the [Omarchy](https://omarchy.org) bar, with a card for the details.

## Looks

| Mode | Shows |
|---|---|
| `bars` | A level for each metric (default) |
| `numbers` | `23%`, `74%`, `9W` |
| `graphs` | The last minute of each |

Pick one in the card, or with:

```bash
omarchy bar set h0pped.system-load mode graphs
```

A metric turns into a filled chip when it stays high for three samples: CPU at 85%, memory at 88%, power at 24 W. Those limits are at the top of `src/sampler.c`. A full power level stands for 30 W, set in `src/Logic.qml`.

## Use

Left click opens the card, right click opens btop. In the card: `1` `2` `3` or `←` `→` change the look, `B` opens btop, `Esc` closes.

## Install

```bash
git clone git@github.com:h0pped/omarchy-system-load.git ~/.config/omarchy/plugins/h0pped.system-load
omarchy bar put h0pped.system-load --before omarchy.agents
```

The folder has to be called `h0pped.system-load`, the plugin's id. It needs `gcc`, for the sampler below, and `gawk`.

After changing the code, run `omarchy restart shell`: the running shell keeps the old version of a plugin it has already loaded.

## How it stays light

Reading files and drawing inside the shell are what cost, so it does little of either.

- `src/sampler.c` reads `/proc/stat`, `/proc/meminfo` and one power sensor every two seconds, outside the shell. It prints a line only when the bar should change, so the shell sleeps through the rest. It is built on first use into `~/.cache/h0pped.system-load`, takes about 0.005% of one core and 0.2 MB, and ends with the shell.
- Changes under 4% CPU, 2% memory or 2 W aren't drawn, and small ones wait up to eight seconds. Large ones show at the next sample. The open card has the exact numbers.
- Nothing runs while the bar is hidden, locked or under a fullscreen window.
- `src/collect.awk` gathers the card's details and only runs while the card is open or the pointer rests on the widget.

All in all about 0.05% of one core on an M1 Air with bars or numbers. Graphs cost about twice that, as they have to be drawn again to move.

Power needs a sensor named "Total System Power", as on Apple silicon Macs. Without one, it is left out.

## Tests

```bash
tests/run
```

Checks the logic, then both helpers against the machine it runs on. It needs `qt6-declarative`.

## Licence

[MIT](LICENSE)
