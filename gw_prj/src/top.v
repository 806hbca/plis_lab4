`timescale 1ns/1ps

module top (
    input wire clk,
    input wire [27:0] display_value,
    output wire serial_data,
    output reg shift_clk = 1'b0,
    output reg latch = 1'b0,
    output reg ready = 1'b0
);

    parameter HIDE_LEADING_ZERO = 1'b0;
    parameter BLANK_BETWEEN_DIGITS = 1'b0;

    localparam CAPTURE = 3'd0;
    localparam CONVERT = 3'd1;
    localparam LOAD = 3'd2;
    localparam SHIFT_HIGH = 3'd3;
    localparam SHIFT_LOW = 3'd4;
    localparam LATCH_HIGH = 3'd5;
    localparam LATCH_LOW = 3'd6;
    localparam FRAME_DONE = 3'd7;

    localparam [4:0] SHIFT_HALF_CYCLES = 5'd27;
    reg [4:0] divider = 5'd0;
    reg [2:0] state = CAPTURE;

    reg [27:0] binary = 28'd0;
    reg [31:0] bcd = 32'd0;
    wire [31:0] corrected_bcd;
    reg [4:0] convert_left = 5'd0;

    reg [2:0] digit_index = 3'd0;
    reg [15:0] packet = 16'd0;
    reg [4:0] bits_left = 5'd0;
    reg blanking = BLANK_BETWEEN_DIGITS;

    wire [7:0] digit_mask = ~(8'h80 >> digit_index);
    wire blank = HIDE_LEADING_ZERO && digit_index != 3'd0 && bcd == 32'd0;
    wire [7:0] segments = blank ? 8'h00 : segment_code(bcd[3:0]);
    assign serial_data = packet[15];

    function [7:0] segment_code;
        input [3:0] digit;
        begin
            case (digit)
                4'd0: segment_code = 8'h3f;
                4'd1: segment_code = 8'h06;
                4'd2: segment_code = 8'h5b;
                4'd3: segment_code = 8'h4f;
                4'd4: segment_code = 8'h66;
                4'd5: segment_code = 8'h6d;
                4'd6: segment_code = 8'h7d;
                4'd7: segment_code = 8'h07;
                4'd8: segment_code = 8'h7f;
                4'd9: segment_code = 8'h6f;
                default: segment_code = 8'h00;
            endcase
        end
    endfunction

    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : add_three
            wire [3:0] digit = bcd[4*i +: 4];
            assign corrected_bcd[4*i +: 4] = digit >= 4'd5 ? digit + 4'd3 : digit;
        end
    endgenerate

    always @(posedge clk) begin
        ready <= 1'b0;

        if (state == CAPTURE) begin
            binary <= display_value;
            bcd <= 32'd0;
            convert_left <= 5'd28;
            state <= CONVERT;
        end else if (state == CONVERT) begin
            bcd <= {corrected_bcd[30:0], binary[27]};
            binary <= binary << 1;
            convert_left <= convert_left - 1'b1;
            if (convert_left == 5'd1)
                state <= LOAD;
        end else if (state == LOAD) begin
            packet <= blanking ? 16'h00ff : {segments, digit_mask};
            bits_left <= 5'd16;
            state <= SHIFT_HIGH;
        end else if (state == FRAME_DONE) begin
            state <= CAPTURE;
        end else if (divider == SHIFT_HALF_CYCLES - 1'b1) begin
            divider <= 5'd0;
            case (state)
                SHIFT_HIGH: begin
                    shift_clk <= 1'b1;
                    state <= SHIFT_LOW;
                end
                SHIFT_LOW: begin
                    shift_clk <= 1'b0;
                    if (bits_left == 5'd1) begin
                        state <= LATCH_HIGH;
                    end else begin
                        packet <= packet << 1;
                        bits_left <= bits_left - 1'b1;
                        state <= SHIFT_HIGH;
                    end
                end
                LATCH_HIGH: begin
                    latch <= 1'b1;
                    state <= LATCH_LOW;
                end
                LATCH_LOW: begin
                    latch <= 1'b0;
                    if (blanking) begin
                        blanking <= 1'b0;
                        state <= LOAD;
                    end else begin
                        bcd <= bcd >> 4;
                        digit_index <= digit_index + 1'b1;
                        blanking <= BLANK_BETWEEN_DIGITS;
                        if (digit_index == 3'd7) begin
                            ready <= 1'b1;
                            state <= FRAME_DONE;
                        end else begin
                            state <= LOAD;
                        end
                    end
                end
                default: state <= CAPTURE;
            endcase
        end else begin
            divider <= divider + 1'b1;
        end
    end

endmodule
