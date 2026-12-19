# ECE520L Lab 3 BRAM FIFO

## Overview
This lab involved implementing a single-clock FIFO in Verilog using BRAM. The FIFO stores 32 entries that are each 16 bits wide. The design includes read and write control, status flags, a data count output, and a valid output signal. A Python script was used to generate test data, and a Tcl script was used to create the Vivado project.


## Design Summary
The sc_fifo module uses a write pointer, a read pointer, and a count register to keep track of the data stored in the FIFO. A write is accepted when write_enable is high and the FIFO is not full. A read is accepted when read_enable is high and the FIFO is not empty. The count goes up when only a write happens, goes down when only a read happens, and stays the same when both or neither happen.

The full flag is set when the count is 32 and the empty flag is set when the count is 0. The almost_full flag is set when the count is 31 or more, and the almost_empty flag is set when the count is 1 or less.

The memory is written as a Verilog array so that Vivado infers Block RAM. Synthesis confirmed the memory uses one RAMB18E1. The READ_LATENCY parameter sets how many clock cycles it takes for data to appear on the output. With READ_LATENCY set to 1, the data and valid signal appear one clock cycle after a read. Higher values add extra pipeline stages.

## Verification and Results
The FIFO was verified using a self-checking testbench with a 50 MHz clock. The testbench compares the FIFO outputs to a reference model on every clock cycle and prints TEST PASSED or TEST FAILED at the end.

The tests check the reset behavior, writing and reading all 1s and all 0s, alternating 0xAAAA and 0x5555 patterns, writing and reading every memory location, all four status flags, and the read_enable and write_enable signals, including reads when empty and writes when full. The testbench also uses 2,000 cycles of random reads and writes and a reset while the FIFO has data in it.

A Python script was used to generate 32 random 16-bit values that were stored in input_data.txt. These values were written into the FIFO and read back and compared with the original values.

All tests passed with 0 errors at read latencies of 1, 2, and 8.

**READ_LATENCY = 1**
<img width="1920" height="1080" alt="lab3_sim_latency1" src="https://github.com/user-attachments/assets/41a350fb-3f4e-441c-b7f1-a7b656487db9" />


**READ_LATENCY = 2**
<img width="1920" height="1080" alt="lab3_sim_latency2" src="https://github.com/user-attachments/assets/e32ef8c9-c682-49f3-b603-7d71a489ba11" />


**READ_LATENCY = 8**
<img width="1920" height="1080" alt="lab3_sim_latency8" src="https://github.com/user-attachments/assets/7082e012-2499-4e93-a0a2-b54e649c37dc" />


## Known Issues or Limitations
The design works as intended, with no current known issues. DEPTH must be a power of 2.

## References
ECE 520/L Lab 3 - BRAM FIFO Manual.
Claude
