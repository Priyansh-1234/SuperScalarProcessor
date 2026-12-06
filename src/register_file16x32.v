// Register file module
// Stores 32 bit values
// @params:
//    * clk         : clock input to the register file. Contents updated and fetched at
//                    clock cycles
//    * rst         : reset pin to zero out all the registers
//    * rs_addr     : The address of register rs specified in instruction
//    * rt_addr     : The address of register rt specified in instruction
//    * rd_addr     : The address of register rd specified in instruction
//    * mac         : If the instruction is mac then chooses result1 to be
//                    corresponding to rd_addr otherwise rs_addr
//    * write_addr  : the registers to be written to
//    * write_data  : the data to be written with
//    * write_en    : whether to write to the register file or not
//    * register1   : Value of the first register selected
//    * register2   : Value of the second register selected
//
//    The register r0 is hardwired to be always 0

module register_file16x32 (
    input  wire        clk,
    input  wire        rst,
    input  wire [ 3:0] rs_addr,
    input  wire [ 3:0] rt_addr,
    input  wire [ 3:0] rd_addr,
    input  wire [ 3:0] write_addr,
    input  wire [31:0] write_data,
    input  wire        write_en,
    output wire [31:0] rs_data,
    output wire [31:0] rt_data,
    output wire [31:0] rd_data
);
  reg [31:0] registers[15:0];
  integer index;

  // WB to ID forwarding
  assign rs_data =
    (rs_addr == 4'd0) ?
                      32'd0 :
                      (write_en && write_addr == rs_addr) ?
                                                          write_data :
                                                          registers[rs_addr];
  assign rt_data =
    (rt_addr == 4'd0) ?
                      32'd0 :
                      (write_en && write_addr == rt_addr) ?
                                                          write_data :
                                                          registers[rt_addr];
  assign rd_data =
    (rd_addr == 4'd0) ?
                      32'd0 :
                      (write_en && write_addr == rd_addr) ?
                                                          write_data :
                                                          registers[rd_addr];
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      for (index = 0; index < 16; index = index + 1) begin
        registers[index] <= 32'd0;
      end
    end else if ((write_en == 1'b1) && (write_addr != 4'd0)) begin
      registers[write_addr] <= write_data;
    end
  end
endmodule
