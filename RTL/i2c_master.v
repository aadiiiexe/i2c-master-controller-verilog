`timescale 1ns / 1ps
module i2c_master(
    input wire rst,
    input wire clk,
    input wire start,
    input wire [6:0] slave_addr,
    input wire [7:0] data_in,
    output reg busy,
    output reg done,
    inout wire sda,
    inout wire scl
);

// 25 MHz input clock: 125 cycles per 5 us half-period.
reg [6:0] clock_count;
reg scl_phase;
reg tick;

reg [2:0] state;
reg [2:0] next_state;

localparam IDLE     = 3'b000,
           START    = 3'b001,
           ADDR     = 3'b010,
           ACK_ADDR = 3'b011,
           DATA     = 3'b100,
           ACK_DATA = 3'b101,
           STOP     = 3'b110,
           DONE     = 3'b111;

reg [7:0] shift_reg;
reg [2:0] bit_count;

always @(posedge clk or posedge rst) begin
    if (rst) begin
        clock_count <= 7'd0;
        scl_phase <= 1'b0;
        tick <= 1'b0;
    end
    else if (state == IDLE) begin
        clock_count <= 7'd0;
        scl_phase <= 1'b0;
        tick <= 1'b0;
    end
    else if (clock_count == 7'd124) begin
        clock_count <= 7'd0;
        scl_phase <= ~scl_phase;
        tick <= 1'b1;
    end
    else begin
        clock_count <= clock_count + 1'b1;
        tick <= 1'b0;
    end
end

// IDLE accepts start directly. Protocol sequencing advances on tick.
// DONE exits on the next FPGA clock, producing a one-cycle done pulse.
always @(posedge clk or posedge rst) begin
    if (rst)
        state <= IDLE;
    else if (state == DONE)
        state <= IDLE;
    else if (state == IDLE && start)
        state <= START;
    else if (tick)
        state <= next_state;
end

always @(*) begin
    next_state = state;
    case (state)
        IDLE: begin
            if (start)
                next_state = START;
        end
        START: begin
            if (tick && scl_phase == 1'b0)
                next_state = ADDR;
        end
        ADDR: begin
            if (tick && scl_phase == 1'b0 && bit_count == 3'd7)
                next_state = ACK_ADDR;
        end
        ACK_ADDR: begin
            if (tick && scl_phase == 1'b0)
                next_state = DATA;
        end
        DATA: begin
            if (tick && scl_phase == 1'b0 && bit_count == 3'd7)
                next_state = ACK_DATA;
        end
        ACK_DATA: begin
            if (tick && scl_phase == 1'b0)
                next_state = STOP;
        end
        STOP: begin
            if (tick && scl_phase == 1'b1)
                next_state = DONE;
        end
        DONE: next_state = IDLE;
        default: next_state = IDLE;
    endcase
end

// Open-drain: drive LOW or release to Z. External pull-ups are required.
reg sda_drive_low;
reg scl_drive_low;
assign sda = sda_drive_low ? 1'b0 : 1'bz;
assign scl = scl_drive_low ? 1'b0 : 1'bz;

always @(*) begin
    sda_drive_low = 1'b0;
    scl_drive_low = 1'b0;
    case (state)
        IDLE: begin
            sda_drive_low = 1'b0;
            scl_drive_low = 1'b0;
        end
        START: begin
            sda_drive_low = 1'b1;
            scl_drive_low = 1'b0;
        end
        ADDR: begin
            scl_drive_low = (scl_phase == 1'b0);
            sda_drive_low = (shift_reg[7] == 1'b0);
        end
        ACK_ADDR: begin
            scl_drive_low = (scl_phase == 1'b0);
            sda_drive_low = 1'b0;
        end
        DATA: begin
            sda_drive_low = (shift_reg[7] == 1'b0);
            scl_drive_low = (scl_phase == 1'b0);
        end
        ACK_DATA: begin
            sda_drive_low = 1'b0;
            scl_drive_low = (scl_phase == 1'b0);
        end
        STOP: begin
            // Keep SDA low while SCL is released; DONE releases SDA.
            scl_drive_low = 1'b0;
            sda_drive_low = 1'b1;
        end
        default: begin
            sda_drive_low = 1'b0;
            scl_drive_low = 1'b0;
        end
    endcase
end

// Load address+write bit at START; shift address and data MSB first.
always @(posedge clk or posedge rst) begin
    if (rst) begin
        shift_reg <= 8'd0;
        bit_count <= 3'd0;
    end
    else if (state == ACK_ADDR && tick && scl_phase == 1'b0) begin
        shift_reg <= data_in;
        bit_count <= 3'd0;
    end
    else if (state == DATA && tick && scl_phase == 1'b0) begin
        shift_reg <= {shift_reg[6:0], 1'b0};
        bit_count <= bit_count + 1'b1;
    end
    else if (state == START && tick) begin
        shift_reg <= {slave_addr, 1'b0};
        bit_count <= 3'd0;
    end
    else if (state == ADDR && tick && scl_phase == 1'b0) begin
        shift_reg <= {shift_reg[6:0], 1'b0};
        bit_count <= bit_count + 1'b1;
    end
end

// Sample slave ACKs during the SCL high phase.
// NACK recovery is intentionally outside this first-version scope.
reg ack_received;
reg data_ack_received;

always @(posedge clk or posedge rst) begin
    if (rst)
        ack_received <= 1'b0;
    else if (state == ACK_ADDR && tick && scl_phase == 1'b1)
        ack_received <= ~sda;
end

always @(posedge clk or posedge rst) begin
    if (rst)
        data_ack_received <= 1'b0;
    else if (state == ACK_DATA && tick && scl_phase == 1'b1)
        data_ack_received <= ~sda;
end

// Busy remains high during the transfer. Done pulses for one clk cycle.
always @(posedge clk or posedge rst) begin
    if (rst) begin
        busy <= 1'b0;
        done <= 1'b0;
    end
    else begin
        done <= 1'b0;
        case (state)
            IDLE: begin
                if (start)
                    busy <= 1'b1;
            end
            DONE: begin
                busy <= 1'b0;
                done <= 1'b1;
            end
            default: begin
                // Hold busy.
            end
        endcase
    end
end

endmodule
