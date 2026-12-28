# AXI4-Lite Slave Register File in Verilog (self-checking testbench)

An AXI4-Lite slave with four 32-bit registers, written in Verilog. It accepts the write address and write data in any order, supports byte strobes, and is verified with a self-checking testbench that includes protocol monitors. Synthesized and implemented in Vivado 2024.2.

**Status:** simulation passes (0 errors). Not tested on hardware (no FPGA board).

## Specification

| Item         | Value                                                                                                 |
| ------------ | ----------------------------------------------------------------------------------------------------- |
| Interface    | AXI4-Lite slave: AW, W, B, AR and R channels                                                          |
| Registers    | 4 x 32-bit at byte addresses `0x0`, `0x4`, `0x8`, `0xC` (`AWADDR[1:0]` and `ARADDR[1:0]` are ignored) |
| Reset        | Active-low asynchronous (`rst_n`); all registers reset to 0                                           |
| Responses    | Always OKAY (`BRESP` = `RRESP` = `2'b00`); `AWPROT` and `ARPROT` are ignored                          |
| Byte strobes | `WSTRB` selects which bytes of the register are written                                               |
| Concurrency  | One write and one read can be in flight at the same time                                              |

## How it works

**Write path.** The slave accepts the address (AW) and the data (W) independently. `AWREADY` is high while the address is still missing and no response is pending, and `WREADY` works the same way for the data. Each half is stored when it arrives. Once both are present, the slave writes the register (honouring `WSTRB`) and raises `BVALID` with `BRESP = OKAY`. It holds `BVALID` until the master asserts `BREADY`. Because the write only happens after both halves have arrived, the data may come before the address, after it, or in the same cycle.

**Read path.** `ARREADY` is high while no read response is pending. On an address handshake the slave registers the register value into `RDATA` and raises `RVALID` with `RRESP = OKAY`, holding both until `RREADY`.

### Design history

The first version of this slave had these problems, all fixed in this version:

1. **Write data arriving before the address broke it.** The slave wrote the data to the previously latched address, raised the write response before any address had been received, and then left `AWREADY` low after the late address arrived. A following normal write corrupted a register as well. AXI allows data before address, so this was a protocol bug.
2. The registers had no reset, so reads before the first write returned unknown values.
3. The interface was missing `BRESP`, `RRESP` and `WSTRB`, so it could not be connected to a standard AXI master.
4. The original testbench inferred handshakes from `READY` dropping, which only works for that particular slave, and it never tried data before address.

## Verification

`tb/axi_lite_tb.v` is self-checking. Master tasks drive the AW, W and B channels with independent delays, so the data can arrive before, after, or together with the address. A register model is updated after every completed write, and every read is compared with it.

Protocol monitors run on every clock:
- no write response before **both** the address and the data have been accepted
- `BVALID` and `RVALID` stay high until the matching `READY`
- `BRESP`, `RRESP` and the read data are stable while waiting
- responses are always OKAY
- no X on the handshake outputs

A watchdog fails the test if any handshake never completes.

| #   | Test                                                                           | Purpose                         |
| --- | ------------------------------------------------------------------------------ | ------------------------------- |
| 1   | Read all registers after reset                                                 | Reset values are 0              |
| 2   | Writes with AW and W together, address first, data first (1 to 6 cycles early) | Ordering independence           |
| 3   | Late `BREADY` and late `RREADY`                                                | Backpressure and held responses |
| 4   | Writes with each `WSTRB` bit and with `WSTRB = 0`                              | Byte lanes                      |
| 5   | A write and a read in flight at the same time                                  | Channel independence            |
| 6   | Byte address bits `[1:0]` set                                                  | They are ignored                |
| 7   | 600 random reads and writes with random delays and strobes                     | Cases not planned by hand       |
| 8   | Reset in the middle of the run                                                 | Registers clear                 |

Result: . In my Icarus Verilog run this printed 287 writes, 360 reads, 0 errors; your numbers should match.

### Mutation check

To confirm the testbench detects bugs, the slave was broken on purpose and the testbench must report `RESULT: FAIL` each time:

| Broken version                                                               | What the testbench reported                   |
| ---------------------------------------------------------------------------- | --------------------------------------------- |
| Write performed as soon as the data arrives, without waiting for the address | "BVALID before both AW and W were accepted"   |
| `BRESP` returned `2'b10` (SLVERR)                                            | "BRESP not OKAY"                              |
| Registers not reset                                                          | Reads after reset returned X instead of 0     |
| `WSTRB` ignored                                                              | Partial-strobe writes changed the wrong bytes |



### Waveforms

| Data before address                         | Late BREADY                                     |
| ------------------------------------------- | ----------------------------------------------- |
| ![data first]<img width="1366" height="768" alt="waveform_data_first" src="https://github.com/user-attachments/assets/026f073d-ef97-4208-ae2d-44765cff347c" />
) | ![backpressure](<img width="1366" height="768" alt="waveform_backpressure" src="https://github.com/user-attachments/assets/4260d9f2-0bf9-4e5c-95db-8e5ca16278ab" />
) |

| Byte strobes                          | Read                            |
| ------------------------------------- | ------------------------------- |
| ![strobes](<img width="1366" height="768" alt="waveform_strobes" src="https://github.com/user-attachments/assets/63bada2f-7992-405c-90fd-e77fa49e23a0" />
) | ![read](<img width="1087" height="150" alt="waveform_read" src="https://github.com/user-attachments/assets/4cf400c1-7aba-4ee3-ad9f-0c8953775af3" />
) |

Simulation console: `docs/sim_pass.png`

## Running the simulation

**Vivado:** add `rtl/axi_lite_slave.v` as a design source and `tb/axi_lite_tb.v` as a simulation source. Set `axi_lite_tb` as the simulation top, set the run time to `-all`, and run the behavioral simulation (about 40 microseconds of simulated time). Look for `RESULT: PASS`. If Vivado reports syntax errors on `fork`/`join` or `task` arguments, set the file type to SystemVerilog.

**Icarus Verilog:**

```
iverilog -g2012 -o sim rtl/axi_lite_slave.v tb/axi_lite_tb.v
vvp sim
```

## Implementation results

Vivado 2024.2, target `xc7k70tfbv676-1`, module synthesized out of context with `constraints/axi.xdc`.

| Metric                       | Result                |
| ---------------------------- | --------------------- |
| Slice LUTs                   | 57                    |
| Slice registers              | 202                   |
| Slices                       | 61                    |
| Clock period tested          | 3.000 ns (333.33 MHz) |
| Worst negative slack (setup) | +0.976 ns             |
| Worst hold slack             | +0.081 ns             |
| Failing endpoints            | 0                     |

| Clock period | Frequency  | Result              |
| ------------ | ---------- | ------------------- |
| 5.000 ns     | 200.00 MHz | Met (WNS +2.834 ns) |
| 4.000 ns     | 250.00 MHz | Met (WNS +1.958 ns) |
| 3.000 ns     | 333.33 MHz | Met (WNS +0.976 ns) |
```[cite: 4, 5, 6, 7]

Only periods you actually ran belong in this table. Timing covers internal register-to-register paths only, and the design has not been run on an FPGA board.

## Limitations and next steps

- Four registers, word-aligned access only; no error responses (SLVERR or DECERR) for invalid addresses because the whole address space is valid.
- `AWPROT` and `ARPROT` are accepted but ignored.
- One outstanding write and one outstanding read at a time.
- Add SystemVerilog assertions and coverage to the testbench, and connect the slave to a small master or a RISC-V core as a peripheral.

## Repository structure

```
rtl/axi_lite_slave.v      AXI4-Lite slave
tb/axi_lite_tb.v          Self-checking testbench with protocol monitors
constraints/axi.xdc       Clock constraint used for timing
docs/                     Screenshots
```

## Author

Param Tomar, B.Tech Electronics and Communication Engineering, JIIT Noida
