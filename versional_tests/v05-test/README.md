# v0.5.0 regression project

This fixture exercises a small VHDL-2008 mux design with a self-checking testbench.
It is intended to remain as a versioned compatibility project for later mqvhdl releases.

Run it from this directory:

```bash
../../mqvhdl build --all
../../mqvhdl test --no-wave --fail-fast
```

The testbench checks both mux inputs and reports an assertion failure if selection is incorrect.
