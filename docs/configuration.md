# Project configuration

`mqvhdl init` creates `.mqvhdl` in the project root. Values are simple `key=value` pairs; lines beginning with `#` are comments.

| Key | Default | Purpose |
| --- | --- | --- |
| `source_dir` | `src` | Design source directory |
| `testbench_dir` | `tb` | Testbench directory |
| `std` | `93` | VHDL standard: `87`, `93`, `00`, `02`, `08`, or `19` |
| `ieee` | `standard` | IEEE library mode: `standard`, `synopsys`, or `none` |
| `relaxed` | `no` | Enable GHDL relaxed rules |
| `fexplicit` | `no` | Enable explicit component binding |
| `wave_format` | `ghw` | Waveform format: `ghw`, `vcd`, or `fst` |
| `wave_open` | `yes` | Open GTKWave after simulation |
| `wave_keep` | `20` | Number of newest captures to retain; `0` disables pruning |

Changing analysis settings invalidates cached analysis as required. `mqvhdl clean` removes generated cache and build state.
