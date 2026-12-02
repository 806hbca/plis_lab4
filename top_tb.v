`timescale 1ns/1ps

module top_tb;

    reg clk = 1'b0;
    reg [27:0] display_value = 28'd3379748;
    wire serial_data, shift_clk, latch, ready;
    wire [7:0] selected;
    wire [31:0] displayed_digits;
    integer digits_sent = 0;

    always #18.519 clk = ~clk;

    top dut (
        .clk(clk), .display_value(display_value), .serial_data(serial_data),
        .shift_clk(shift_clk), .latch(latch), .ready(ready)
    );

    display_model stand (
        .serial_data(serial_data), .shift_clk(shift_clk), .latch(latch),
        .selected(selected), .digits(displayed_digits)
    );

    always @(posedge latch) begin
        #0.001;
        if (selected !== ~(8'h80 >> digits_sent))
            $fatal(1, "Wrong digit selection after %0d digits: %b", digits_sent, selected);
        digits_sent = digits_sent + 1;
    end

    always @(posedge ready) begin
        if (digits_sent != 8 || latch !== 1'b0)
            $fatal(1, "Ready asserted after %0d digits at %0t", digits_sent, $time);
        digits_sent = 0;
        @(negedge clk);
        if (ready !== 1'b1)
            $fatal(1, "Ready pulse is too short");
        @(negedge clk);
        if (ready !== 1'b0)
            $fatal(1, "Ready must last one clock cycle");
    end

    always @(negedge clk) begin
        if ((^{serial_data, shift_clk, latch, ready}) === 1'bx)
            $fatal(1, "X/Z on display outputs at %0t", $time);
    end

    task check_frame;
        input [31:0] expected;
        begin
            @(posedge ready);
            if (displayed_digits !== expected)
                $fatal(1, "Expected %08h, displayed %08h", expected, displayed_digits);
            $display("Frame OK: %08h", displayed_digits);
        end
    endtask

    initial begin
        $dumpfile("out/top.vcd");
        $dumpvars(1, top_tb);

        check_frame(32'h03379748);
        @(negedge ready);
        display_value = 28'd12345678;

        // Меняем число на третьем разряде посреди кадра.
        repeat (3) @(posedge latch);
        @(negedge latch);
        display_value = 28'd9;
        check_frame(32'h12345678);
        check_frame(32'h00000009);

        display_value = 28'd0;
        check_frame(32'h00000000);
        display_value = 28'd99999999;
        check_frame(32'h99999999);
        display_value = 28'd100000000;
        check_frame(32'h00000000);
        display_value = 28'hfffffff;
        check_frame(32'h68435455);

        repeat (3) @(negedge clk);
        $display("PASS: 7-segment controller");
        $finish;
    end

    initial begin
        #3_000_000;
        $fatal(1, "Display test timed out");
    end

endmodule
