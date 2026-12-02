`timescale 1ns/1ps

module display_model (
    input  wire        serial_data,
    input  wire        shift_clk,
    input  wire        latch,
    output reg  [7:0]  selected = 8'hff,
    output reg  [31:0] digits = 32'hffffffff
);

    // Полупериод SH_CP в модели с периодом кварца 37.038 нс.
    localparam real HALF_SHIFT_PERIOD = 1000.026;

    reg [7:0] near_register = 8'd0;
    reg [7:0] far_register = 8'd0;
    wire [7:0] enabled_digits = ~near_register;
    wire all_digits_off = (near_register === 8'hff) && (far_register === 8'h00);
    reg [3:0] digit;
    integer bits_received = 0;
    integer i;
    realtime shift_rise = 0.0;
    realtime shift_fall = 0.0;
    realtime data_changed = 0.0;

    task check_half_period;
        input realtime duration;
        begin
            if (duration < HALF_SHIFT_PERIOD - 0.002 ||
                duration > HALF_SHIFT_PERIOD + 0.002)
                $fatal(1, "Wrong SH_CP timing: %0.3f ns at %0t", duration, $time);
        end
    endtask

    always @(serial_data) begin
        data_changed = $realtime;
        if (shift_clk === 1'b1)
            $fatal(1, "DS changed while SH_CP was high at %0t", $time);
    end

    always @(posedge shift_clk) begin
        if (latch !== 1'b0 || $realtime - data_changed < HALF_SHIFT_PERIOD - 0.002)
            $fatal(1, "DS or ST_CP is not stable at %0t", $time);
        if (bits_received != 0)
            check_half_period($realtime - shift_fall);

        shift_rise = $realtime;
        near_register <= {near_register[6:0], serial_data};
        far_register <= {far_register[6:0], near_register[7]};
        bits_received = bits_received + 1;
    end

    always @(negedge shift_clk) begin
        if (bits_received != 0)
            check_half_period($realtime - shift_rise);
        shift_fall = $realtime;
    end

    always @(posedge latch) begin
        if (bits_received != 16 || shift_clk !== 1'b0)
            $fatal(1, "Expected 16 bits before ST_CP, received %0d at %0t", bits_received, $time);
        check_half_period($realtime - shift_fall);
        bits_received = 0;

        case (far_register)
            8'h3f: digit = 4'd0;
            8'h06: digit = 4'd1;
            8'h5b: digit = 4'd2;
            8'h4f: digit = 4'd3;
            8'h66: digit = 4'd4;
            8'h6d: digit = 4'd5;
            8'h7d: digit = 4'd6;
            8'h07: digit = 4'd7;
            8'h7f: digit = 4'd8;
            8'h6f: digit = 4'd9;
            8'h00: digit = 4'hf;
            default: $fatal(1, "Invalid segment byte %h at %0t", far_register, $time);
        endcase

        if (!all_digits_off && (enabled_digits === 8'd0 ||
            (enabled_digits & (enabled_digits - 8'd1)) !== 8'd0))
            $fatal(1, "Invalid digit mask %b at %0t", near_register, $time);

        selected <= near_register;
        for (i = 0; i < 8; i = i + 1) begin
            if (enabled_digits[i])
                digits[4 * (7 - i) +: 4] <= digit;
        end
    end

endmodule
