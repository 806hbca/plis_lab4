`timescale 1ns/1ps

module top_lfsr_tb;

    // Сокращаем ожидание таймера и антидребезга. Частота SH_CP остаётся 500 кГц.
    localparam SECOND_CYCLES = 24_000;
    localparam DEBOUNCE_CYCLES = 8;

    reg clk = 1'b0;
    reg [2:0] buttons_n = 3'b111;
    wire serial_data, shift_clk, latch, led;
    wire [7:0] selected;
    wire [31:0] displayed_digits;
    wire frame_ready = dut.display.ready;
    integer cycles = 0;
    integer value_changes = 0;
    integer pause_changes = 0;
    integer resumed_at;
    reg expect_blank_packet = 1'b1;

    always #18.519 clk = ~clk;
    always @(posedge clk) cycles = cycles + 1;

    top_lfsr #(
        .SECOND_CYCLES(SECOND_CYCLES),
        .DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)
    ) dut (
        .clk(clk), .s0_n(buttons_n[0]), .s1_n(buttons_n[1]), .s2_n(buttons_n[2]),
        .serial_data(serial_data), .shift_clk(shift_clk), .latch(latch), .led(led)
    );

    display_model stand (
        .serial_data(serial_data), .shift_clk(shift_clk), .latch(latch),
        .selected(selected), .digits(displayed_digits)
    );

    always @(posedge latch) begin
        #0.001;
        if ((selected === 8'hff) != expect_blank_packet)
            $fatal(1, "Expected the blank and digit packets to alternate at %0t", $time);
        expect_blank_packet = !expect_blank_packet;
    end

    always @(dut.lfsr) begin
        if ($realtime > 0.0)
            value_changes = value_changes + 1;
    end

    always @(dut.paused) begin
        if ($realtime > 0.0)
            pause_changes = pause_changes + 1;
    end

    always @(negedge clk) begin
        if ((^{serial_data, shift_clk, latch, led}) === 1'bx)
            $fatal(1, "X/Z on outputs at %0t", $time);
        if (led !== (dut.lfsr == 11'd1305))
            $fatal(1, "Wrong LED state at %0t", $time);
    end

    task press_button;
        input integer button_index;
        input integer hold_cycles;
        begin
            // По два коротких фронта при нажатии и при отпускании.
            buttons_n[button_index] = 1'b0;
            repeat (2) @(negedge clk);
            buttons_n[button_index] = 1'b1;
            repeat (2) @(negedge clk);
            buttons_n[button_index] = 1'b0;
            repeat (hold_cycles) @(negedge clk);
            buttons_n[button_index] = 1'b1;
            repeat (2) @(negedge clk);
            buttons_n[button_index] = 1'b0;
            repeat (2) @(negedge clk);
            buttons_n[button_index] = 1'b1;
            repeat (DEBOUNCE_CYCLES + 3) @(negedge clk);
        end
    endtask

    task check_value;
        input [10:0] expected;
        begin
            if (dut.lfsr !== expected)
                $fatal(1, "Expected LFSR %0d, got %0d at %0t", expected, dut.lfsr, $time);
        end
    endtask

    task check_display;
        input [31:0] expected;
        begin
            // Текущий проход может ещё содержать предыдущее число.
            repeat (2) @(posedge frame_ready);
            if (displayed_digits !== expected)
                $fatal(1, "Expected display %08h, got %08h", expected, displayed_digits);
            $display("Display OK: %08h (f = blank)", displayed_digits);
            @(negedge clk);
        end
    endtask

    initial begin
        $dumpfile("out/lfsr.vcd");
        $dumpvars(0, buttons_n, serial_data, shift_clk, latch, led, selected,
                  displayed_digits, frame_ready, dut.lfsr, dut.paused,
                  dut.next_press, dut.reset_press, dut.pause_press);

        @(negedge clk);
        check_value(11'd1305);
        @(posedge frame_ready);
        if (displayed_digits !== 32'hffff1305)
            $fatal(1, "Wrong startup display: %08h", displayed_digits);
        @(negedge clk);

        repeat (SECOND_CYCLES - 1 - cycles) @(negedge clk);
        check_value(11'd1305);
        @(negedge clk);
        check_value(11'd562);
        $display("Automatic LFSR step OK at cycle %0d", cycles);

        repeat (1_000) @(negedge clk);
        press_button(2, 800);
        if (dut.paused !== 1'b1 || pause_changes != 1)
            $fatal(1, "S2 did not pause on a single press");
        check_display(32'hfffff562);
        repeat (SECOND_CYCLES + 1) @(negedge clk);
        check_value(11'd562);

        press_button(0, 800);
        check_value(11'd1124);
        check_display(32'hffff1124);
        press_button(0, 800);
        check_value(11'd201);
        check_display(32'hfffff201);

        press_button(1, 800);
        check_value(11'd1305);
        check_display(32'hffff1305);
        if (dut.paused !== 1'b1)
            $fatal(1, "S1 changed the pause state");

        fork
            press_button(2, 800);
            begin
                @(negedge dut.paused);
                resumed_at = cycles;
            end
        join
        if (dut.paused !== 1'b0 || pause_changes != 2)
            $fatal(1, "S2 did not resume on a single press");
        repeat (resumed_at + SECOND_CYCLES - 1 - cycles) @(negedge clk);
        check_value(11'd1305);
        @(negedge clk);
        check_value(11'd562);
        if (value_changes != 5)
            $fatal(1, "Unexpected LFSR changes: %0d", value_changes);
        repeat (3_500) @(negedge clk);
        check_value(11'd562);

        $display("PASS: LFSR, S0/S1/S2, debounce and LED");
        $finish;
    end

    initial begin
        #10_000_000;
        $fatal(1, "LFSR test timed out");
    end

endmodule
