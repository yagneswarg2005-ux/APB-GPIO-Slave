# APB GPIO Slave | SoC Peripheral RTL & Verification

[![RTL regression](https://github.com/yagneswarg2005-ux/APB-GPIO-Slave/actions/workflows/rtl-regression.yml/badge.svg?branch=main)](https://github.com/yagneswarg2005-ux/APB-GPIO-Slave/actions/workflows/rtl-regression.yml)
![RTL](https://img.shields.io/badge/RTL-SystemVerilog-185DA8)
![Interface](https://img.shields.io/badge/Bus-AMBA%20APB-216D5C)
![Verification](https://img.shields.io/badge/Verification-Self--checking%20testbench-7157A4)

## AMBA and APB fundamentals

### What is AMBA?

**AMBA (Advanced Microcontroller Bus Architecture)** is Arm's open family of communication specifications for connecting processors, memories, accelerators and peripherals within a System-on-Chip (SoC). Instead of a custom interface for every hardware block, AMBA provides a common way for IP blocks to exchange control and data.

<p align="center">
  <img src="https://upload.wikimedia.org/wikipedia/commons/c/c0/AMBA-3.JPG" alt="AMBA 3 bus hierarchy showing system interconnects and peripheral buses" width="600">
</p>

*AMBA 3 bus hierarchy — Vebar, [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:AMBA-3.JPG), [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), unchanged. This historical diagram illustrates the bus hierarchy; newer SoCs may use different interconnects.*

### Main AMBA protocols

| Protocol | Main characteristic | Typical applications |
|---|---|---|
| **APB** — Advanced Peripheral Bus | Simple, non-pipelined register transactions | GPIO, UART, timers, configuration |
| **AHB / AHB-Lite** — Advanced High-performance Bus | Pipelined address and data phases; burst support | Embedded CPUs, DMA, on-chip memories |
| **AXI / AXI4** — Advanced eXtensible Interface | Independent channels, bursts and outstanding transactions | Memory controllers, accelerators, high-bandwidth SoCs |
| **AXI4-Lite** | Simpler memory-mapped AXI; single-beat transactions | Control and status registers |
| **AXI4-Stream** | Address-free data streaming with VALID/READY handshake | DSP pipelines, video and AI data paths |
| **ACE** — AXI Coherency Extensions | Hardware cache-coherent communication | Shared-memory multicore systems |
| **CHI** — Coherent Hub Interface | Scalable, packet-based coherent interconnect | Large multicore and high-performance SoCs |

**ASB (Advanced System Bus)** belongs to early AMBA generations and is considered a legacy interface. AMBA protocol selection depends on throughput, latency, hardware complexity and coherency requirements.

### What is APB?

APB is designed for low-bandwidth, memory-mapped peripherals where simplicity and predictable timing matter more than high data throughput. A typical SoC uses an AXI-to-APB or AHB-to-APB bridge to access peripheral registers.

A transfer has at least **two clock cycles**:

1. **SETUP:** PSEL = 1, PENABLE = 0. The requester presents the address, direction and write data (if applicable).
2. **ACCESS:** PSEL = 1, PENABLE = 1. The peripheral completes the transfer when PREADY = 1 at the rising clock edge. PREADY = 0 extends ACCESS with wait states.

![APB read and write timing diagram, with and without wait states](docs/images/apb-single.svg)

*APB timing examples — Rodrigo Alejandro Melo, [AMBA APB, AHB and AXI](https://github.com/rodrigomelo9/amba/blob/main/images/apb/apb-single.svg), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), unchanged. Includes optional APB4 signals for illustration.*

| Key APB signals | Purpose |
|---|---|
| PCLK, PRESETn | Bus clock and active-low reset |
| PADDR, PWRITE | Register address and transfer direction (1 = write, 0 = read) |
| PSEL, PENABLE | Peripheral selection and ACCESS phase |
| PWDATA, PRDATA | Write data and read data |
| PREADY, PSLVERR | Transfer completion and error response (APB3 onward) |

**APB generations:** APB2 provides the basic interface; APB3 adds wait-state/error support; APB4 introduces byte strobes (PSTRB) and protection information (PPROT); APB5 adds optional features such as wake-up signaling and user-defined attributes.

### Why APB for GPIO?

A GPIO is usually configured or read one register at a time. APB provides the necessary addressing, read/write control and error reporting without the overhead of burst transfers and multiple concurrent requests. This makes it a practical choice for a compact control-plane peripheral.

**References:** [Arm AMBA overview](https://www.arm.com/architecture/system-architectures/amba) · [AMBA specifications](https://www.arm.com/architecture/system-architectures/amba/amba-specifications) · [AMBA APB Protocol Specification](https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3)

## Project overview

**Design and verification of a parameterized, memory-mapped GPIO peripheral for a System-on-Chip.** Developed as a mini-project for *21ECE469J – VLSI Design and Verification using SystemVerilog*, SRM Institute of Science and Technology, Semester VII.

[RTL](rtl/apb_gpio_v2.sv) · [Testbench](verification/apb_gpio_tb_v2.sv) · [Technical report summary](docs/project_report.md) · [Verification plan](docs/verification.md)

## Architecture

```mermaid
flowchart LR
    CPU["Processor / APB bridge"] --> BUS["APB slave interface<br/>address decode + response"]
    BUS --> OUT["GPIO_OUT<br/>output register"]
    BUS --> DIR["GPIO_DIR<br/>direction register"]
    OUT --> MASK["Optional output mask<br/>OUT AND DIR"]
    DIR --> MASK
    DIR --> OE["gpio_dir · pad enable"]
    MASK --> PAD["gpio_out · data"]
    PIN["gpio_in · async pins"] --> S1["CDC stage 1"]
    S1 --> S2["CDC stage 2"]
    S2 --> IN["GPIO_IN<br/>read-only input"]
    IN --> BUS
```

| Feature | Implementation |
|---|---|
| GPIO data width | Parameterized 1–32 bits; default 8 |
| Register interface | 32-bit, word-aligned, 4 KB selected window |
| Bus response | Zero wait states; PREADY always high |
| Direction control | Per-bit direction; 1 = output, 0 = input |
| Output masking | Optional combinational clamp; output register preserved |
| Input capture | Independent two-flop synchronizer per GPIO pin |
| Error handling | PSLVERR on unmapped, misaligned and read-only writes |

The separate output data and direction signals support external I/O pad integration. Actual high impedance on a physical bidirectional pin requires the pad output-enable signal; driving data low alone does not prevent contention.

## Register map

| Offset | Name | Access | Reset | Meaning |
|---|---|---|---|---|
| `0x000` | GPIO_OUT | R/W | 0 | Stored output data |
| `0x004` | GPIO_DIR | R/W | 0 | 1 = output, 0 = input |
| `0x008` | GPIO_IN | RO | 0 | Synchronized external inputs |
| `0x00C–0xFFF` | Reserved | Invalid | — | Error response |

Only the lower 12 address bits are decoded; the upstream interconnect selects the 4 KB peripheral region using PSEL. All other addresses or misaligned offsets are rejected. Unimplemented upper register data bits read as zero.

### Example transaction

```text
SETUP   PSEL=1  PENABLE=0  PADDR=0x004  PWRITE=1  PWDATA=0xFF
ACCESS  PSEL=1  PENABLE=1  PREADY=1     PSLVERR=0
RESULT  gpio_dir = 0xFF (all eight pins configured as outputs)

Write GPIO_OUT = 0xA5  -> gpio_out = 0xA5
Write GPIO_DIR = 0x0F  -> gpio_out = 0x05; GPIO_OUT still reads 0xA5
```

The reconstructed RTL intentionally follows the report's full-word APB-style signal set. PSTRB byte strobes and PPROT are not implemented; it is not a claim of every APB4 feature or full protocol certification.

## Verification

### Original academic project (historical results)

The supplied mini-project report describes a dual-reference-model, assertion- and coverage-driven environment with the following **reported original results**:

| Metric | Reported result |
|---|---:|
| Targeted verification scenarios | 14 / 14 passed |
| Data / assertion checks | 104 |
| Testbench failures | 0 |
| SVA violations | 0 |
| Functional coverage | 100% |
| Selected bit-toggle coverage | 100% |

The original standalone RTL, simulator logs, complete original testbench and coverage database were not supplied with the report. These are report figures, not independently reproduced original metrics.

### Reproducible reference implementation

The checked-in reference RTL and portable SystemVerilog testbench were reconstructed from the report's specifications and code excerpts. The testbench covers the same 14 scenario categories, across four configurations (8-bit masked, 8-bit unmasked, 1-bit and 32-bit masked). It checks bus phases, read/write data, errors, output masking, retained values, two-edge synchronization, reset and bit-level rises/falls.

**Verified in [GitHub Actions](https://github.com/yagneswarg2005-ux/APB-GPIO-Slave/actions/runs/50626265811) on 20 December 2026:** 56 scenario runs (14 × 4 configurations), 620 transfers, and 12,416 procedural checks passed, with all required per-bit rise/fall checks complete. The run uploaded an APB GPIO VCD artifact.

```bash
make test
```

Or, with Icarus Verilog installed:

```bash
mkdir -p build
iverilog -g2012 -Wall -s apb_gpio_tb_v2 -o build/apb_gpio.vvp rtl/apb_gpio_v2.sv verification/apb_gpio_tb_v2.sv
vvp build/apb_gpio.vvp
gtkwave build/apb_gpio.vcd
```

GitHub Actions executes the portable regression and uploads its VCD artifact. A separate optional concurrent SVA module is included for simulators supporting SystemVerilog Assertions; the portable run uses procedural scoreboards and checks rather than native covergroups.

## File structure

| Path | Purpose |
|---|---|
| [rtl/apb_gpio_v2.sv](rtl/apb_gpio_v2.sv) | Reconstructed synthesizable reference RTL |
| [verification/apb_gpio_tb_v2.sv](verification/apb_gpio_tb_v2.sv) | Self-checking four-configuration regression |
| [verification/apb_gpio_sva.sv](verification/apb_gpio_sva.sv) | Optional concurrent SVA reference checker |
| [docs/project_report.md](docs/project_report.md) | Report-derived technical design information |
| [docs/verification.md](docs/verification.md) | Detailed test matrix and evidence limitations |
| [Makefile](Makefile) | One-command regression |

## Future improvements

- APB4 byte-write strobes and protection attributes
- Interrupt status, mask and edge detection registers
- Configurable debounce / digital glitch filtering
- Pad-cell integration and low-power wake-up
- Synthesis, CDC analysis, timing and resource characterization

**Author:** Yagneswarg · VLSI / RTL design and verification
