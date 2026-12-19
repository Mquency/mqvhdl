# Waveform management

Simulation captures are stored under `build/wave/`. GHW is the default format; VCD and FST are also supported.

```bash
mqvhdl wave list
mqvhdl wave info latest
mqvhdl wave open latest
mqvhdl wave compare previous latest
```

## GTKWave sessions

```bash
mqvhdl wave session list
mqvhdl wave session create latest --name counter-debug --signal counter_tb.clk
mqvhdl wave session open counter-debug
mqvhdl wave session remove counter-debug
```

## Signal profiles

```bash
mqvhdl wave options counter_tb
mqvhdl wave options counter_tb --edit
mqvhdl wave options counter_tb --reset
```

Signal profiles are stored in `build/wave/options/` and can be reused by later simulations.

## Retention

```bash
mqvhdl wave prune --keep 20
mqvhdl wave prune --keep 20 --yes
```

The first command previews the captures that would be removed. Add `--yes` to perform the cleanup.
