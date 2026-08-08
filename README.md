# AXI-Lite-Project-4-x-32-bit-Register-File-
this is a testbench ready, read and write function operated 4*32 bit register type axi (advance extensible interface), a litre version of it
## Files

| File | Description |
|---|---|
| `axi_lite_slave.v` | AXI-Lite slave RTL (design source) |
| `axi_lite_slave_tb.v` | Self-checking testbench (simulation source) |
| `simulation_report.png` | Vivado XSim waveform + Tcl console showing a passing run |

## Interface

Standard AXI4-Lite signals, split into the usual five channels:

- **Write address** — `AWADDR[3:0]`, `AWVALID`, `AWREADY`
- **Write data** — `WDATA[31:0]`, `WVALID`, `WREADY`
- **Write response** — `BVALID`, `BREADY`
- **Read address** — `ARADDR[3:0]`, `ARVALID`, `ARREADY`
- **Read data** — `RDATA[31:0]`, `RVALID`, `RREADY`

Only bits `[3:2]` of the address are used to select one of the 4 registers
(word-aligned, so `0x0 -> reg0`, `0x4 -> reg1`, `0x8 -> reg2`, `0xC -> reg3`).

## Design notes / bugs fixed along the way

The RTL went through a couple of rounds of debugging before it was clean:

1. `ARREADY` was originally declared as an input — it's actually driven by
   the slave, so it has to be `output reg`.
2. The read-address-valid signal was declared as `AVALID` in the port list
   but used as `ARVALID` in the logic — a typo that meant the real signal
   was never actually connected.
3. `rd_addr` was referenced in the read path but never declared.
4. **Write-address race condition:** if a master asserts `AWVALID` and
   `WVALID` on the same clock cycle (the normal case for a simple
   AXI-Lite master), the latched `wr_addr` register hasn't updated yet
   when the data write happens, so the write would land on the
   *previous* transaction's address instead of the new one. Fixed with a
   combinational `waddr_eff` mux that picks up `AWADDR` directly whenever
   the address phase is completing on the same cycle as the data phase.

## Testbench

`axi_lite_slave_tb.v` drives the DUT through a set of directed tests and
self-checks the results (no manual waveform inspection required, though
you can still look at the waves):

- Reset behavior
- Writes with `AWVALID`/`WVALID` asserted together (the tricky case above)
- Writes with the address and data phases staggered across cycles
- Read-back and verification of all 4 registers
- Overwrite of an already-written register

Each check prints `[PASS]` or `[FAIL]` to the console, and the run ends
with a single summary line (`ALL TESTS PASSED` or `N TEST(S) FAILED`).

## Running the simulation in Vivado

1. **Create/open the project** and add `axi_lite_slave.v` under
   **Design Sources**.
2. Add `axi_lite_slave_tb.v` under **Simulation Sources** (`sim_1`), and
   set it as the simulation top.
3. Flow Navigator → **Simulation** → **Run Simulation** → **Run
   Behavioral Simulation**.
4. Check the Tcl Console for the `[PASS]`/`[FAIL]` lines and the final
   summary; the waveform viewer shows the AXI handshakes.

Command-line equivalent (Vivado shell):
```tcl
xvlog axi_lite_slave.v axi_lite_slave_tb.v
xelab axi_lite_slave_tb -s axi_sim
xsim axi_sim -runall
```

## Simulation result

Behavioral simulation in Vivado 2024.2, `sim_1`, ran for 1000 ns with no
errors — waveform and console output below.

![Vivado simulation report](simulation_report.png)

Console summary from the run:
```
INFO: [USF-XSim-96] XSim completed. Design snapshot 'axi_lite_slave_tb_behav' loaded.
INFO: [USF-XSim-97] XSim simulation ran for 1000ns
```

All directed write/read checks passed with the fixed RTL, including the
simultaneous-address-and-data-phase case that originally exposed the
write-address race condition.
