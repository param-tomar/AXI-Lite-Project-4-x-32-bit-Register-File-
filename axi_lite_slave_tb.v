`timescale 1ns/1ps

module axi_lite_slave_tb;

  // clock / reset
  reg clk;
  reg rst_n;

  // write address channel
  reg  [3:0]  AWADDR;
  reg         AWVALID;
  wire        AWREADY;

  // write data channel
  reg  [31:0] WDATA;
  reg         WVALID;
  wire        WREADY;

  // write response channel
  wire        BVALID;
  reg         BREADY;

  // read address channel
  reg  [3:0]  ARADDR;
  reg         ARVALID;
  wire        ARREADY;

  // read data channel
  wire [31:0] RDATA;
  wire        RVALID;
  reg         RREADY;

  integer errors = 0;

  // DUT
  axi_lite_slave dut (
    .clk     (clk),
    .rst_n   (rst_n),
    .AWADDR  (AWADDR),
    .AWVALID (AWVALID),
    .AWREADY (AWREADY),
    .WDATA   (WDATA),
    .WVALID  (WVALID),
    .WREADY  (WREADY),
    .BVALID  (BVALID),
    .BREADY  (BREADY),
    .ARADDR  (ARADDR),
    .ARVALID (ARVALID),
    .ARREADY (ARREADY),
    .RDATA   (RDATA),
    .RVALID  (RVALID),
    .RREADY  (RREADY)
  );

  // clock: 100 MHz, 10ns period
  initial clk = 0;
  always #5 clk = ~clk;

 
  // AXI-Lite write: drives AW and W together (the common/tricky case)

  task axi_write(input [3:0] addr, input [31:0] data);
    begin
      @(posedge clk);
      #1;
      AWADDR  = addr;
      AWVALID = 1;
      WDATA   = data;
      WVALID  = 1;
      BREADY  = 1;

      // wait until slave has accepted BOTH address and data
      @(posedge clk);
      #1;
      while (!(AWREADY == 0 || WREADY == 0)) begin
        @(posedge clk);
        #1;
      end
      AWVALID = 0;
      WVALID  = 0;

      // wait for write response, then accept it
      while (!BVALID) begin
        @(posedge clk);
        #1;
      end
      @(posedge clk);
      #1;
      BREADY = 0;
    end
  endtask

  
  // AXI-Lite write, address phase and data phase on SEPARATE cycles
  task axi_write_staggered(input [3:0] addr, input [31:0] data);
    begin
      // address phase
      @(posedge clk);
      #1;
      AWADDR  = addr;
      AWVALID = 1;
      @(posedge clk);
      #1;
      while (AWREADY !== 0) begin
        @(posedge clk);
        #1;
      end
      AWVALID = 0;

      // data phase, one cycle later
      @(posedge clk);
      #1;
      WDATA  = data;
      WVALID = 1;
      BREADY = 1;
      @(posedge clk);
      #1;
      while (WREADY !== 0) begin
        @(posedge clk);
        #1;
      end
      WVALID = 0;

      while (!BVALID) begin
        @(posedge clk);
        #1;
      end
      @(posedge clk);
      #1;
      BREADY = 0;
    end
  endtask

  // AXI-Lite read
  
  task axi_read(input [3:0] addr, output [31:0] data);
    begin
      @(posedge clk);
      #1;
      ARADDR  = addr;
      ARVALID = 1;
      RREADY  = 1;

      @(posedge clk);
      #1;
      while (ARREADY !== 0) begin
        @(posedge clk);
        #1;
      end
      ARVALID = 0;

      while (!RVALID) begin
        @(posedge clk);
        #1;
      end
      data = RDATA;
      @(posedge clk);
      #1;
      RREADY = 0;
    end
  endtask

  // scoreboard helper
  task check(input [3:0] addr, input [31:0] got, input [31:0] exp);
    begin
      if (got !== exp) begin
        $display("[FAIL] addr=0x%0h got=0x%08h expected=0x%08h @ t=%0t",
                  addr, got, exp, $time);
        errors = errors + 1;
      end else begin
        $display("[PASS] addr=0x%0h data=0x%08h @ t=%0t", addr, got, $time);
      end
    end
  endtask

  reg [31:0] rd_data;

  // stimulus
  initial begin
    // waveform dump 
    $dumpfile("axi_lite_slave_tb.vcd");
    $dumpvars(0, axi_lite_slave_tb);

    // init all stimulus
    rst_n   = 0;
    AWADDR  = 0; AWVALID = 0;
    WDATA   = 0; WVALID  = 0;
    BREADY  = 0;
    ARADDR  = 0; ARVALID = 0;
    RREADY  = 0;

    repeat (4) @(posedge clk);
    rst_n = 1;
    @(posedge clk);

    $display("Simultaneous AW+W writes");
    axi_write(4'h0, 32'hDEAD_BEEF);
    axi_write(4'h4, 32'hCAFE_BABE);
    axi_write(4'h8, 32'h1234_5678);
    axi_write(4'hC, 32'hAAAA_5555);

    $display("Read back and verify");
    axi_read(4'h0, rd_data); check(4'h0, rd_data, 32'hDEAD_BEEF);
    axi_read(4'h4, rd_data); check(4'h4, rd_data, 32'hCAFE_BABE);
    axi_read(4'h8, rd_data); check(4'h8, rd_data, 32'h1234_5678);
    axi_read(4'hC, rd_data); check(4'hC, rd_data, 32'hAAAA_5555);

    $display("Staggered AW then W writes");
    axi_write_staggered(4'h0, 32'h1111_1111);
    axi_write_staggered(4'h4, 32'h2222_2222);
    axi_read(4'h0, rd_data); check(4'h0, rd_data, 32'h1111_1111);
    axi_read(4'h4, rd_data); check(4'h4, rd_data, 32'h2222_2222);

    $display("Overwrite check");
    axi_write(4'h4, 32'h0000_0001);
    axi_read(4'h4, rd_data); check(4'h4, rd_data, 32'h0000_0001);

    if (errors == 0)
      $display(" ALL TESTS PASSED ");
    else
      $display(" TEST(S) FAILED", errors);

    #20;
    $finish;
  end

endmodule