`timescale 1ns / 1ps

module i2c_master_tb;

// Inputs
reg clk;
reg rst;
reg start;
reg [6:0] slave_addr;
reg [7:0] data_in;

// Outputs
wire busy;
wire done;

// I2C bus
wire sda;
wire scl;

pullup(sda);
pullup(scl);

// Device under test
i2c_master dut (
    .clk(clk),
    .rst(rst),
    .start(start),
    .slave_addr(slave_addr),
    .data_in(data_in),
    .busy(busy),
    .done(done),
    .sda(sda),
    .scl(scl)
);

// Simple slave ACK model: pulls SDA low during ACK states.
// It observes DUT state; this is a first functional smoke test,
// not an independent slave implementation.
assign sda = ((dut.state == 3'b011) ||
              (dut.state == 3'b101)) ? 1'b0 : 1'bz;

// 25 MHz clock: 40 ns period.
initial begin
    clk = 1'b0;
    forever #20 clk = ~clk;
end

integer scl_edges;
reg [7:0] received_address;
reg [7:0] received_data;

reg transaction_active;
reg start_seen;
reg address_ack_seen;
reg data_ack_seen;
reg stop_seen;
reg test_passed;

// START: SDA falls while SCL is high.
always @(negedge sda) begin
    if (scl === 1'b1) begin
        transaction_active = 1'b1;
        start_seen = 1'b1;
        scl_edges = 0;
        received_address = 8'd0;
        received_data = 8'd0;
        address_ack_seen = 1'b0;
        data_ack_seen = 1'b0;
    end
end

// Sample transmitted bits on SCL rising edges.
always @(posedge scl) begin
    if (transaction_active) begin
        scl_edges = scl_edges + 1;

        // Address byte: clocks 1 through 8.
        if (scl_edges >= 1 && scl_edges <= 8)
            received_address = {received_address[6:0], sda};

        // Address ACK: clock 9.
        else if (scl_edges == 9)
            address_ack_seen = (sda === 1'b0);

        // Data byte: clocks 10 through 17.
        else if (scl_edges >= 10 && scl_edges <= 17)
            received_data = {received_data[6:0], sda};

        // Data ACK: clock 18.
        else if (scl_edges == 18)
            data_ack_seen = (sda === 1'b0);
    end
end

// STOP: SDA rises while SCL is high.
// SDA rising while SCL is low is ordinary data activity.
always @(posedge sda) begin
    if (transaction_active) begin
        #1;
        if (scl === 1'b1) begin
            stop_seen = 1'b1;
            transaction_active = 1'b0;
        end
    end
end

initial begin
    rst = 1'b1;
    start = 1'b0;
    slave_addr = 7'h50;
    data_in = 8'hA5;

    scl_edges = 0;
    received_address = 8'd0;
    received_data = 8'd0;

    transaction_active = 1'b0;
    start_seen = 1'b0;
    address_ack_seen = 1'b0;
    data_ack_seen = 1'b0;
    stop_seen = 1'b0;
    test_passed = 1'b0;

    // Reset.
    #200;
    rst = 1'b0;
    #100;

    // One-clock start request.
    @(negedge clk);
    start = 1'b1;
    @(negedge clk);
    start = 1'b0;

    $display("I2C TRANSACTION STARTED");

    // Wait for master completion.
    wait(done === 1'b1);
    #1;

    $display("");
    $display("================================");
    $display("       I2C MASTER RESULTS       ");
    $display("================================");
    $display("START detected      : %b", start_seen);
    $display("Address transmitted : %h", received_address);
    $display("Address ACK         : %b", address_ack_seen);
    $display("Data transmitted    : %h", received_data);
    $display("Data ACK            : %b", data_ack_seen);
    $display("STOP detected       : %b", stop_seen);
    $display("BUSY                : %b", busy);
    $display("DONE                : %b", done);

    if (start_seen &&
        received_address == 8'hA0 &&
        address_ack_seen &&
        received_data == 8'hA5 &&
        data_ack_seen &&
        stop_seen &&
        busy == 1'b0 &&
        done == 1'b1) begin

        test_passed = 1'b1;
        $display("");
        $display("================================");
        $display("           TEST PASSED          ");
        $display("================================");
    end
    else begin
        $display("");
        $display("================================");
        $display("           TEST FAILED          ");
        $display("================================");
    end

    // Done should be low after the next rising edge.
    @(posedge clk);
    #1;

    if (done == 1'b0)
        $display("DONE PULSE CHECK PASSED");
    else
        $display("DONE PULSE CHECK FAILED");

    $finish;
end

// Watchdog prevents an infinite simulation.
initial begin
    #500000;
    $display("TIMEOUT: TRANSACTION DID NOT COMPLETE");
    $finish;
end

endmodule
