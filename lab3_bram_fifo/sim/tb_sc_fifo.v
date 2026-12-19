`timescale 1ns / 1ps

module tb_sc_fifo;

    // Same settings as the FIFO. Change READ_LATENCY here to retest.
    parameter WIDTH                  = 16;
    parameter DEPTH                  = 32;
    parameter ALMOST_EMPTY_THRESHOLD = 1;
    parameter ALMOST_FULL_THRESHOLD  = 31;
    parameter READ_LATENCY           = 1;
    parameter NUM_RANDOM_CYCLES      = 2000;

    localparam COUNT_WIDTH = $clog2(DEPTH + 1);
    localparam CLK_PERIOD  = 20;  // 20 ns = 50 MHz

    // ---------------- Wires to and from the FIFO ----------------
    reg                    clk = 1'b0;
    reg                    srst;
    reg                    write_enable;
    reg  [WIDTH-1:0]       data_in;
    reg                    read_enable;
    wire [WIDTH-1:0]       data_out;
    wire                   valid;
    wire                   full, almost_full, almost_empty, empty;
    wire [COUNT_WIDTH-1:0] data_count;

    // The FIFO we are testing ("DUT" = device under test)
    sc_fifo #(
        .WIDTH                 (WIDTH),
        .DEPTH                 (DEPTH),
        .ALMOST_EMPTY_THRESHOLD(ALMOST_EMPTY_THRESHOLD),
        .ALMOST_FULL_THRESHOLD (ALMOST_FULL_THRESHOLD),
        .READ_LATENCY          (READ_LATENCY)
    ) dut (
        .clk         (clk),
        .srst        (srst),
        .write_enable(write_enable),
        .data_in     (data_in),
        .read_enable (read_enable),
        .data_out    (data_out),
        .valid       (valid),
        .full        (full),
        .almost_full (almost_full),
        .almost_empty(almost_empty),
        .empty       (empty),
        .data_count  (data_count)
    );

    // Clock: flip every 10 ns -> 20 ns period
    always #(CLK_PERIOD/2) clk = ~clk;

    // ---------------- Reference model ----------------
    // A simple "perfect FIFO" made of plain variables. Every clock it does
    // what the real FIFO SHOULD do, then we compare the two.
    reg [WIDTH-1:0] model_mem [0:DEPTH-1];
    integer         model_wr, model_rd, model_count;

    // Expected read output, delayed by READ_LATENCY clocks
    reg             exp_valid [0:READ_LATENCY-1];
    reg [WIDTH-1:0] exp_data  [0:READ_LATENCY-1];

    integer errors      = 0;
    integer checks      = 0;
    integer reads_seen  = 0;
    integer writes_done = 0;
    integer s;
    reg     model_wr_ok, model_rd_ok;
    reg [WIDTH-1:0] popped;
    reg [8*40-1:0]  test_name = "startup";

    always @(posedge clk) begin
        // 1. Update the model with the same inputs the FIFO just saw
        if (srst) begin
            model_wr = 0; model_rd = 0; model_count = 0;
            for (s = 0; s < READ_LATENCY; s = s + 1) begin
                exp_valid[s] = 1'b0;
                exp_data[s]  = 0;
            end
        end else begin
            model_wr_ok = write_enable && (model_count < DEPTH);
            model_rd_ok = read_enable  && (model_count > 0);

            popped = exp_data[0];
            if (model_rd_ok) begin
                popped   = model_mem[model_rd];
                model_rd = (model_rd + 1) % DEPTH;
            end
            if (model_wr_ok) begin
                model_mem[model_wr] = data_in;
                model_wr = (model_wr + 1) % DEPTH;
                writes_done = writes_done + 1;
            end
            model_count = model_count + model_wr_ok - model_rd_ok;

            for (s = READ_LATENCY-1; s > 0; s = s - 1) begin
                exp_valid[s] = exp_valid[s-1];
                exp_data[s]  = exp_data[s-1];
            end
            exp_valid[0] = model_rd_ok;
            exp_data[0]  = popped;
        end

        // 2. Give the FIFO 1 ns to settle, then compare everything
        #1;
        check_outputs();
    end

    task check_outputs;
        begin
            checks = checks + 1;
            if (data_count !== model_count)
                report("data_count", data_count, model_count);
            if (empty !== (model_count == 0))
                report("empty", empty, model_count == 0);
            if (full !== (model_count == DEPTH))
                report("full", full, model_count == DEPTH);
            if (almost_empty !== (model_count <= ALMOST_EMPTY_THRESHOLD))
                report("almost_empty", almost_empty, model_count <= ALMOST_EMPTY_THRESHOLD);
            if (almost_full !== (model_count >= ALMOST_FULL_THRESHOLD))
                report("almost_full", almost_full, model_count >= ALMOST_FULL_THRESHOLD);
            if (valid !== exp_valid[READ_LATENCY-1])
                report("valid", valid, exp_valid[READ_LATENCY-1]);
            if (data_out !== exp_data[READ_LATENCY-1])
                report("data_out", data_out, exp_data[READ_LATENCY-1]);
            if (valid === 1'b1)
                reads_seen = reads_seen + 1;
        end
    endtask

    task report(input [8*12-1:0] what, input [31:0] got, input [31:0] expected);
        begin
            errors = errors + 1;
            if (errors <= 20)
                $display("  ERROR @%0t ns [%0s] %0s = %h, expected %h",
                         $time, test_name, what, got, expected);
        end
    endtask

    // ---------------- Helper tasks ----------------
    // Inputs change on the FALLING edge so they're stable at the rising edge.
    task idle(input integer cycles);
        integer n;
        begin
            for (n = 0; n < cycles; n = n + 1) begin
                @(negedge clk);
                write_enable = 1'b0; read_enable = 1'b0;
            end
        end
    endtask

    task push(input [WIDTH-1:0] value);
        begin
            @(negedge clk);
            write_enable = 1'b1; data_in = value; read_enable = 1'b0;
            @(negedge clk);
            write_enable = 1'b0;
        end
    endtask

    task pop;
        begin
            @(negedge clk);
            read_enable = 1'b1; write_enable = 1'b0;
            @(negedge clk);
            read_enable = 1'b0;
        end
    endtask

    task push_and_pop(input [WIDTH-1:0] value);
        begin
            @(negedge clk);
            write_enable = 1'b1; data_in = value; read_enable = 1'b1;
            @(negedge clk);
            write_enable = 1'b0; read_enable = 1'b0;
        end
    endtask

    task burst_push(input integer n, input [WIDTH-1:0] value, input alternate);
        integer b;
        begin
            for (b = 0; b < n; b = b + 1) begin
                @(negedge clk);
                write_enable = 1'b1; read_enable = 1'b0;
                if (alternate) data_in = b[0] ? ~value : value;
                else           data_in = value;
            end
            @(negedge clk);
            write_enable = 1'b0;
        end
    endtask

    task burst_pop(input integer n);
        integer b;
        begin
            for (b = 0; b < n; b = b + 1) begin
                @(negedge clk);
                read_enable = 1'b1; write_enable = 1'b0;
            end
            @(negedge clk);
            read_enable = 1'b0;
        end
    endtask

    task expect_true(input cond, input [8*40-1:0] msg);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("  ERROR @%0t ns [%0s] %0s", $time, test_name, msg);
            end
        end
    endtask

    // ---------------- Python-generated stimulus ----------------
    reg [WIDTH-1:0] file_data [0:DEPTH-1];
    integer i, results_file;

    // ---------------- The tests ----------------
    initial begin
        srst = 1'b1; write_enable = 1'b0; read_enable = 1'b0; data_in = 0;
        $display("=== tb_sc_fifo: WIDTH=%0d DEPTH=%0d READ_LATENCY=%0d ===",
                 WIDTH, DEPTH, READ_LATENCY);

        test_name = "T1 reset";
        repeat (3) @(negedge clk);
        srst = 1'b0;
        @(negedge clk);
        expect_true(data_out == 0,   "data_out should be 0 after reset");
        expect_true(empty && !full,  "empty=1 full=0 after reset");
        expect_true(data_count == 0, "data_count = 0 after reset");
        expect_true(!valid,          "valid = 0 after reset");

        test_name = "T2 all ones";
        burst_push(DEPTH, {WIDTH{1'b1}}, 0);       // fill with 0xFFFF
        expect_true(full && almost_full, "full after DEPTH writes");
        push(16'h1234);                            // overflow: must be ignored
        expect_true(data_count == DEPTH, "overflow write was ignored");
        burst_pop(DEPTH);
        idle(READ_LATENCY + 1);
        expect_true(empty, "empty after reading everything");

        test_name = "T3 all zeros";
        burst_push(DEPTH, {WIDTH{1'b0}}, 0);
        burst_pop(DEPTH);
        idle(READ_LATENCY + 1);

        test_name = "T4 0xAAAA/0x5555";
        burst_push(DEPTH, 16'hAAAA, 1);            // AAAA, 5555, AAAA, ...
        burst_pop(DEPTH);
        idle(READ_LATENCY + 1);

        test_name = "T5 every location";
        push(16'h0F0F); pop;                       // move pointers off 0 (tests wrap-around)
        for (i = 0; i < DEPTH; i = i + 1) push(16'hC000 + i);   // unique value per slot
        burst_pop(DEPTH);
        idle(READ_LATENCY + 1);

        test_name = "T6 flags step by step";
        for (i = 0; i < DEPTH; i = i + 1) push(i); // count goes 0 -> 32
        for (i = 0; i < DEPTH; i = i + 1) pop;     // count goes 32 -> 0
        idle(READ_LATENCY + 1);

        test_name = "T7 enables";
        pop;                                       // read while empty: ignored
        expect_true(empty && data_count == 0, "underflow read ignored");
        push_and_pop(16'hBEEF);                    // empty: only the write counts
        expect_true(data_count == 1, "rd+wr on empty: only write accepted");
        push_and_pop(16'hCAFE);                    // middle: both happen
        expect_true(data_count == 1, "rd+wr in middle: count unchanged");
        burst_push(DEPTH - 1, 16'h7777, 0);
        expect_true(full, "full before rd+wr test");
        push_and_pop(16'hDEAD);                    // full: only the read counts
        expect_true(data_count == DEPTH - 1, "rd+wr on full: only read accepted");
        burst_pop(DEPTH);
        idle(READ_LATENCY + 1);

        test_name = "T8 python data";
        for (i = 0; i < DEPTH; i = i + 1) file_data[i] = {WIDTH{1'bx}};
        $readmemh("input_data.txt", file_data);
        if (file_data[0] === {WIDTH{1'bx}}) begin
            $display("  WARNING: input_data.txt not found; T8 skipped");
        end else begin
            for (i = 0; i < DEPTH; i = i + 1) push(file_data[i]);
            burst_pop(DEPTH);
            idle(READ_LATENCY + 1);
        end

        test_name = "T9 random traffic";
        for (i = 0; i < NUM_RANDOM_CYCLES; i = i + 1) begin
            @(negedge clk);
            write_enable = ($random % 4) != 0;     // ~75% of clocks
            read_enable  = ($random % 3) != 0;     // ~67% of clocks
            data_in      = $random;
        end
        @(negedge clk); write_enable = 0; read_enable = 0;
        idle(READ_LATENCY + 1);

        test_name = "T10 reset while busy";
        burst_push(10, 16'h4242, 0);
        @(negedge clk); read_enable = 1'b1;              // read in flight...
        @(negedge clk); read_enable = 1'b0; srst = 1'b1; // ...then reset
        @(negedge clk); srst = 1'b0;
        idle(1);
        expect_true(empty && data_count == 0 && data_out == 0 && !valid,
                    "back to empty after reset");
        idle(READ_LATENCY + 2);

        // ---------------- Summary ----------------
        $display("    writes accepted: %0d, valid reads seen: %0d, checks: %0d",
                 writes_done, reads_seen, checks);
        results_file = $fopen("test_results.txt", "w");
        if (errors == 0) begin
            $display("=== TEST PASSED (READ_LATENCY=%0d) ===", READ_LATENCY);
            $fdisplay(results_file, "PASSED READ_LATENCY=%0d checks=%0d", READ_LATENCY, checks);
        end else begin
            $display("=== TEST FAILED: %0d error(s) (READ_LATENCY=%0d) ===", errors, READ_LATENCY);
            $fdisplay(results_file, "FAILED READ_LATENCY=%0d errors=%0d", READ_LATENCY, errors);
        end
        $fclose(results_file);
        $finish;
    end

    // Safety net: stop if something hangs
    initial begin
        #(CLK_PERIOD * 50000);
        $display("=== TEST FAILED: timeout ===");
        $finish;
    end

endmodule