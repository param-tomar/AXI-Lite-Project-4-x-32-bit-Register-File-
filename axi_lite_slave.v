module axi_lite_slave (
  input wire  clk,
  input wire  rst_n,          // active low reset

  // write address channel
  input wire[3:0]  AWADDR,
  input wire        AWVALID,
  output reg        AWREADY,

  // write data channel
  input wire[31:0] WDATA,
  input wire        WVALID,
  output reg        WREADY,

  // write response channel
  output reg        BVALID,
  input wire         BREADY,

  // read address channel
  input wire[3:0]  ARADDR,
  input wire        ARVALID,
  output reg        ARREADY,   // was wrongly declared as "input reg" before

  // read data channel
  output reg[31:0] RDATA,
  output reg        RVALID,
  input wire         RREADY
);

  // 4 x 32-bit register file that this slave exposes
  reg [31:0] regs [0:3];

  // address we latched during the address phase, used later during
  // the data phase (in case address and data don't arrive same cycle)
  reg [3:0] wr_addr;
  reg [3:0] rd_addr;

  // Normally a master drives AWVALID and WVALID on the same cycle.
  // If that happens, wr_addr hasn't been updated yet (it updates via
  // nonblocking assignment below), so a write in that same cycle would
  // land on the OLD address instead of the new one. This mux grabs the
  // incoming address directly whenever the address phase is completing
  // right now, so the write always goes to the right place.
  wire [3:0] waddr_eff = (AWVALID && AWREADY) ? AWADDR[3:2] : wr_addr;

  // write channel state machine
  always @ (posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      AWREADY <= 1;
      WREADY  <= 1;
      BVALID  <= 0;
      wr_addr <= 0;
    end else begin
      // address phase: latch the address, address channel goes not-ready
      if (AWVALID && AWREADY) begin
        wr_addr <= AWADDR[3:2];   // word-aligned: 0x00->0, 0x04->1, etc.
        AWREADY <= 0;
      end

      // data phase: write the register, raise the write response
      if (WVALID && WREADY) begin
        regs[waddr_eff] <= WDATA;
        WREADY <= 0;
        BVALID <= 1;
      end

      // once the master accepts our write response, go back to idle
      if (BVALID && BREADY) begin
        BVALID  <= 0;
        AWREADY <= 1;
        WREADY  <= 1;
      end
    end
  end

  // read channel state machine
  always @ (posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ARREADY <= 1;
      RVALID  <= 0;
      RDATA   <= 0;
      rd_addr <= 0;
    end else begin
      // address phase: latch address and fetch the data in the same step
      if (ARVALID && ARREADY) begin
        rd_addr <= ARADDR[3:2];
        RDATA   <= regs[ARADDR[3:2]];
        ARREADY <= 0;
        RVALID  <= 1;
      end

      // once the master takes the read data, go back to idle
      if (RVALID && RREADY) begin
        RVALID  <= 0;
        ARREADY <= 1;
      end
    end
  end

endmodule
