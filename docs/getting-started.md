# Getting started

Create a project in an empty directory:

```bash
mkdir hello-vhdl && cd hello-vhdl
mqvhdl init --std 08
```

Generate a design entity and architecture:

```bash
mqvhdl generate entity and_gate --ports 'a:in:std_logic;b:in:std_logic;y:out:std_logic'
mqvhdl generate architecture and_gate --name rtl
```

Edit `src/and_gate_rtl.vhd` and add the logic:

```vhdl
y <= a and b;
```

Generate a testbench, build and simulate:

```bash
mqvhdl generate tb and_gate --duration 100ns
mqvhdl build --tb and_gate_tb
mqvhdl run --tb and_gate_tb --no-open
```

Use `mqvhdl test --no-wave` to run every discovered testbench as a regression batch. Open the interactive workspace by running `mqvhdl` without arguments.
