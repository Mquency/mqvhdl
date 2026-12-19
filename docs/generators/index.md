# VHDL generators

Generated files are written under the configured source or testbench directory. Existing files are protected unless `--force` is provided.

## Entity

```bash
mqvhdl generate entity counter \
  --generic WIDTH:positive:8 \
  --ports 'clk:in:std_logic;reset_n:in:std_logic;q:out:std_logic_vector(WIDTH-1 downto 0)'
```

`--ports` accepts semicolon-separated `name:mode:type[:default]` specifications. `--port` is an alias and can be repeated. Duplicate names are rejected case-insensitively.

## Architecture

```bash
mqvhdl generate architecture counter --name rtl
mqvhdl generate architecture counter --name rtl --append
```

Appending an architecture copies only the context-clause block immediately preceding the selected entity, then writes a new context for the architecture design unit.

## Package and testbench

```bash
mqvhdl generate package counter_types
mqvhdl generate tb counter --clock-period 20ns --duration 2us
```

Generated testbenches are editable scaffolds. Add directed stimulus and assertions for the behavior of your design.
