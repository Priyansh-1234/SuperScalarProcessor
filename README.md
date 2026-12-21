# SuperScalar

This is a RISC-like processor written in Verilog.  
It is an extension of my lab project for CS39001 (Computer Organisation and Architecture Laboratory).

## Current Design

- **Pipeline**: 5-stage pipeline (`IF` / `ID` / `EX` / `MEM` / `WB`) with a single-decode pipelined control path, a 2-FF reset synchronizer, and a sticky `halt` output.
- **Register Files**:
  - Scalar: 16 x 32-bit (`r0`–`r15`, with `r0` hardwired to zero and an auto-increment/decrement write port for `incr`/`decj`).
  - Vector (SIMD): 4 x 128-bit (`v0`–`v3`, 4 x 32-bit lanes each; `v0` is writable).
- **Execution Units**:
  - **32-bit Scalar ALU**: `add`, `sub`, `cmp`, `and`, `or`, `xor`, `nor`, `not`, shifts (`sll`/`srl`/`sra` and variable variants), and `lui`.
  - **128-bit SIMD ALU**: 4-lane `add`, `sub`, `and`, `or`, `xor`, `nor`, `splat`, `valign`, and 2-stage reductions (`reds`, `reda`, `redo`, `redx`).
  - **Fast Radix-4 Booth Multiplier**: Multi-cycle 32-bit (`mul`, `mac`) and 128-bit vector (`mulv`, `macv`) multiplication using carry-save adders.
- **Branch Prediction**: 10-bit `gshare` (1024-entry PHT with 2-bit saturating counters) paired with a 256-entry, 4-way set-associative BHT/BTB using true 2-bit LRU replacement. LRU ages update on both resolved updates and IF lookup hits (with updates winning same-set collisions), and only `valid` and `lru_cnt` carry async reset to reduce reset fanout.
- **Hazards & Forwarding**: Dedicated `hazard_unit` handling ID-stage control-register forwarding (`jr`, `decj`), EX-stage scalar/vector forwarding (`EX/MEM` > `EX/MEM_incr` > `MEM/WB` > `MEM/WB_incr`), load/reduction-use stalls, multi-cycle multiplier stalls, and IF/ID flushes on mispredictions.

## Repository Layout

- `src/` — Processor RTL (`ALU/`, `BranchPrediction/`, `FastBoothMultiplier/`, `SIMD/`, memories, datapath, controlpath, hazard unit)
- `sim/test_benches/` — Unit and full-processor testbenches
- `docs/` — ISA reference ([isa.md](docs/isa.md)), [opcode_allocation.md](docs/opcode_allocation.md), and [pipelining_plan.md](docs/pipelining_plan.md)
- `tools/` — [assembler.py](tools/assembler.py)
- `scripts/` — Vivado project creation script ([create_proj.tcl](scripts/create_proj.tcl))
