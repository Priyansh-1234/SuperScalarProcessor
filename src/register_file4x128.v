// Register file module
// Stores 128 bit values
// @params:
//    * clk         : clock input to the register file. Contents updated and fetched at
//                    clock cycles
//    * rst         : reset pin to zero out all the registers
//    * vs_addr     : The address of register rs specified in instruction
//    * vt_addr     : The address of register rt specified in instruction
//    * vd_addr     : The address of register rd specified in instruction
//    * mac         : If the instruction is mac then chooses result1 to be
//                    corresponding to rd_addr otherwise rs_addr
//    * write_addr  : the registers to be written to
//    * write_data  : the data to be written with
//    * write_en    : whether to write to the register file or not
//    * register1   : Value of the first register selected
//    * register2   : Value of the second register selected
//
//    v0 can store non zero values, i.e. not hardwired to be 0 in contrast
//    to register_file16x32

module register_file4x128 (
    input  wire         clk,
    input  wire         rst,
    input  wire [  1:0] vs_addr,
    input  wire [  1:0] vt_addr,
    input  wire [  1:0] vd_addr,
    input  wire         mac,
    input  wire [  1:0] write_addr,
    input  wire [127:0] write_data,
    input  wire         write_en,
    output wire [127:0] register1,
    output wire [127:0] register2
);
  reg [127:0] registers[3:0];
  wire [1:0] v_addr = (mac == 1'b1) ? vd_addr : vs_addr;
  assign register1 = registers[v_addr];
  assign register2 = registers[vt_addr];

  integer index;
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      for (index = 0; index < 4; index = index + 1) begin
        registers[index] <= 128'd0;
      end
    end else if (write_en) begin
      registers[write_addr] <= write_data;
    end
  end
endmodule
