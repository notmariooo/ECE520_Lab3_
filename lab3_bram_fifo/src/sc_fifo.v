`timescale 1ns / 1ps

module sc_fifo #(
    parameter WIDTH                  = 16,  // bits per word
    parameter DEPTH                  = 32,  // number of words, must be a power of 2
    parameter ALMOST_EMPTY_THRESHOLD = 1,
    parameter ALMOST_FULL_THRESHOLD  = 31,
    parameter READ_LATENCY           = 1,   // 1 to 8 clocks

    // Calculated from the ones above. Do not change these.
    parameter ADDR_WIDTH  = $clog2(DEPTH),      // 32 words -> 5-bit address
    parameter COUNT_WIDTH = $clog2(DEPTH + 1)   // must hold 0..32 -> 6 bits
)(
    input  wire                   clk,
    input  wire                   srst,          // reset: synchronous, active high

    input  wire                   write_enable,
    input  wire [WIDTH-1:0]       data_in,
    input  wire                   read_enable,

    output wire [WIDTH-1:0]       data_out,
    output wire                   valid,         // high when data_out holds a new word

    output wire                   full,
    output wire                   almost_full,
    output wire                   almost_empty,
    output wire                   empty,
    output wire [COUNT_WIDTH-1:0] data_count
);

    // Bookkeeping (pointers, count, flags)
    reg [ADDR_WIDTH-1:0]  wr_ptr;   // where the next word gets written
    reg [ADDR_WIDTH-1:0]  rd_ptr;   // where the oldest word sits
    reg [COUNT_WIDTH-1:0] count;    // how many words are inside

    // A request only counts if it's legal right now:
    //   write while full  -> ignored (overflow protection)
    //   read  while empty -> ignored (underflow protection)
    wire wr_accept = write_enable && !full;
    wire rd_accept = read_enable  && !empty;

    always @(posedge clk) begin
        if (srst) begin
            wr_ptr <= 0;
            rd_ptr <= 0;
            count  <= 0;
        end else begin
            // DEPTH is a power of 2, so 31 + 1 wraps to 0 by itself
            if (wr_accept) wr_ptr <= wr_ptr + 1'b1;
            if (rd_accept) rd_ptr <= rd_ptr + 1'b1;

            case ({wr_accept, rd_accept})
                2'b10:   count <= count + 1'b1;  // write only  -> one more
                2'b01:   count <= count - 1'b1;  // read only   -> one less
                default: count <= count;         // both or neither -> same
            endcase
        end
    end

    // Flags come straight from the count
    assign full         = (count == DEPTH);
    assign empty        = (count == 0);
    assign almost_full  = (count >= ALMOST_FULL_THRESHOLD);
    assign almost_empty = (count <= ALMOST_EMPTY_THRESHOLD);
    assign data_count   = count;

    // ---------------------------------------------------------------
    // Part 3a: the memory (Vivado turns this into Block RAM)
    // ---------------------------------------------------------------
    (* ram_style = "block" *)              // ask Vivado for Block RAM
    reg [WIDTH-1:0] mem [0:DEPTH-1];       // 32 slots, each 16 bits

    reg [WIDTH-1:0] rd_data;   // BRAM's output register = latency stage 1
    reg             rd_valid;  // travels alongside rd_data

    // Write port
    always @(posedge clk) begin
        if (wr_accept)
            mem[wr_ptr] <= data_in;
    end

    // Read port: the read happens ON the clock edge (synchronous read)
    always @(posedge clk) begin
        if (srst) begin
            rd_data  <= 0;        // output returns to 0 on reset
            rd_valid <= 1'b0;
        end else begin
            rd_valid <= rd_accept;           // valid lines up with the data
            if (rd_accept)
                rd_data <= mem[rd_ptr];      // otherwise hold the last word
        end
    end

    // ---------------------------------------------------------------
    // Part 3b: extra pipeline stages when READ_LATENCY > 1
    // ---------------------------------------------------------------
    generate
        if (READ_LATENCY == 1) begin : g_no_pipe
            // The BRAM register alone gives 1 clock of latency
            assign data_out = rd_data;
            assign valid    = rd_valid;
        end else begin : g_pipe
            localparam EXTRA = READ_LATENCY - 1;   // stages to add

            reg [WIDTH-1:0] data_pipe  [0:EXTRA-1];
            reg             valid_pipe [0:EXTRA-1];
            integer k;

            always @(posedge clk) begin
                if (srst) begin
                    for (k = 0; k < EXTRA; k = k + 1) begin
                        data_pipe[k]  <= 0;
                        valid_pipe[k] <= 1'b0;
                    end
                end else begin
                    data_pipe[0]  <= rd_data;      // first extra stage
                    valid_pipe[0] <= rd_valid;
                    for (k = 1; k < EXTRA; k = k + 1) begin
                        data_pipe[k]  <= data_pipe[k-1];   // shift along
                        valid_pipe[k] <= valid_pipe[k-1];
                    end
                end
            end

            assign data_out = data_pipe[EXTRA-1];
            assign valid    = valid_pipe[EXTRA-1];
        end
    endgenerate

endmodule