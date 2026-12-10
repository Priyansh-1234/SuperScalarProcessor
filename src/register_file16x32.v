// Register file module
// Stores 32 bit values with 3 combinational read ports (with WB -> ID bypass)
// and 2 synchronous write ports (primary write_en takes priority over incr_en).
// @params:
//    * clk         : clock input at which register writes occur
//    * rst         : asynchronous active-high reset to zero out all registers
//    * rs_addr     : address of register rs specified in instruction
//    * rt_addr     : address of register rt specified in instruction
//    * rd_addr     : address of register rd specified in instruction
//    * write_addr  : primary destination register address
//    * write_en    : primary write enable
//    * write_data  : primary write data
//    * incr_data   : post-increment / decrement data for auto-increment and decj
//    * incr_addr   : address of the register to update via incr_data
//    * incr_en     : write enable for the auto-increment / decj port
//    * rs_data     : value of the rs register (with WB -> ID bypass)
//    * rt_data     : value of the rt register (with WB -> ID bypass)
//    * rd_data     : value of the rd register (with WB -> ID bypass)
//
//    The register r0 is hardwired to be always 0

module register_file16x32 (
    input  wire               clk,
    input  wire               rst,
    input  wire        [ 3:0] rs_addr,
    input  wire        [ 3:0] rt_addr,
    input  wire        [ 3:0] rd_addr,
    input  wire        [ 3:0] write_addr,
    input  wire               write_en,
    input  wire signed [31:0] write_data,
    input  wire signed [31:0] incr_data,
    input  wire        [ 3:0] incr_addr,
    input  wire               incr_en,
    output reg signed  [31:0] rs_data,
    output reg signed  [31:0] rt_data,
    output reg signed  [31:0] rd_data
);
  reg signed [31:0] registers[15:0];

  // WB -> ID forwarding
  always @(*) begin
    if (rs_addr == 4'd0) begin  // r0 hardwired to 0
      rs_data = 32'd0;
    end else if (write_en && write_addr == rs_addr) begin  // forwarding the WB data
      rs_data = write_data;
    end else if (incr_en && incr_addr == rs_addr) begin  // forwarding the incremented data
      rs_data = incr_data;
    end else begin  // Normal register access
      rs_data = registers[rs_addr];
    end

    if (rt_addr == 4'd0) begin  // r0 hardwired to 0
      rt_data = 32'd0;
    end else if (write_en && write_addr == rt_addr) begin  // forwarding the WB data
      rt_data = write_data;
    end else if (incr_en && incr_addr == rt_addr) begin  // forwarding the incremented data
      rt_data = incr_data;
    end else begin  // Normal register access
      rt_data = registers[rt_addr];
    end

    if (rd_addr == 4'd0) begin  // r0 hardwired to 0
      rd_data = 32'd0;
    end else if (write_en && write_addr == rd_addr) begin  // forwarding the WB data
      rd_data = write_data;
    end else if (incr_en && incr_addr == rd_addr) begin  // forwarding the incremented data
      rd_data = incr_data;
    end else begin  // Normal register access
      rd_data = registers[rd_addr];
    end
  end

  integer index;
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      for (index = 0; index < 16; index = index + 1) begin
        registers[index] <= 32'd0;
      end
    end else begin
      if (write_en && write_addr != 4'd0) begin
        registers[write_addr] <= write_data;
      end

      if (incr_en && incr_addr != 4'd0 && !(write_en && write_addr == incr_addr)) begin
        registers[incr_addr] <= incr_data;
      end
    end
  end
endmodule
