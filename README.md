# I2C Master Controller (Verilog)

A Verilog RTL project implementing a **single-byte I2C master write transaction**.

## Features

- 7-bit slave address with the write bit (R/W = 0)
- MSB-first address and data transmission
- Open-drain SDA and SCL outputs (drive LOW or release the line)
- Slave ACK sampling after the address and data bytes
- START and STOP sequencing
- `busy` status and one-clock-cycle `done` pulse
- 25 MHz FPGA input clock with a nominal 100 kHz Standard-mode SCL target

## Transaction

`START → 7-bit address + W → slave ACK → 8-bit data → slave ACK → STOP`

The included testbench exercises:

| Parameter | Test value |
|---|---|
| 7-bit slave address | `0x50` |
| Transmitted address byte | `0xA0` |
| Data byte | `0xA5` |
| Input clock | 25 MHz |
| Target SCL frequency | 100 kHz |

## Repository structure

- `RTL/i2c_master.v` — I2C master RTL
- `Testbench/i2c_master_tb.v` — Verilog testbench
- `Simulation/isim_pass_console.png` — cropped ISim console showing the passing test and Done-pulse check
- `Simulation/isim_test_results.txt` — recorded ISim test results

## Simulation

The design was simulated in Xilinx ISE ISim. The recorded run reported:

- Address byte `A0` received by the testbench
- Data byte `A5` received by the testbench
- Address ACK and data ACK detected
- STOP detected
- `busy = 0` at completion
- One-clock-cycle `done` pulse check passed

### ISim console evidence

![ISim console showing TEST PASSED and DONE PULSE CHECK PASSED](Simulation/isim_pass_console.png)

To reproduce the simulation:

1. Add `RTL/i2c_master.v` and `Testbench/i2c_master_tb.v` to an ISE project.
2. Select `i2c_master_tb` as the simulation top module.
3. Launch ISim Behavioral Simulation.
4. Run the simulation to approximately `250 us`.

## Scope and limitations

This is a learning project and a first single-byte write implementation, **not a production-validated I2C IP core**.

- The testbench ACK model observes the DUT's internal FSM state. It is a functional smoke test, not an independent slave implementation.
- Clock stretching is not implemented.
- NACK recovery, read transactions, multi-byte transfers, and repeated START are outside this version's scope.
- Physical use requires external pull-up resistors on SDA and SCL, suitable FPGA pin constraints, and hardware validation with a real I2C slave/device.

## Tools

- Verilog HDL
- Xilinx ISE
- ISim
- Spartan-6 development target

## License

No license has been specified. All rights reserved by the repository owner unless a license is added.
