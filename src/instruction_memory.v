// Module for Instruction Memory
// Uses the block memory with single port ROM
//
// @params:
//      * clk       : clk at which instructions are fetched
//      * rst       : reset for the instruction register
//      * fetch     : whether to fetch the instruction
//      * inst_addr : address from where instruction is to be fetched
//      * opcode    : opcode of the instruction fetched
//      * rs_addr   : rs address field of the instruction for I / R type
//      * rt_addr   : rt address field of the instruction for I / R type
//      * rd_addr   : rd address field of the instruction for R type
//      * shamt     : shamt field of the instruction for R type
//      * funct     : funct field of the instruction for R type
//      * imm       : immediate value in the instruction for I type
//      * jta       : jump target address value in the instruction for J type

module instruction_memory (
    input  wire        clk,
    input  wire        rst,
    input  wire        fetch,
    input  wire [11:0] inst_addr,
    output wire [ 7:0] opcode,
    output wire [ 3:0] rs_addr,
    output wire [ 3:0] rt_addr,
    output wire [ 3:0] rd_addr,
    output wire [ 4:0] shamt,
    output wire [ 6:0] funct,
    output wire [15:0] imm,
    output wire [23:0] jta
);
  wire [31:0] instruction_wire;
  (* max_fanout = 32 *)reg  [31:0] instruction_register;

  instruction_rom rom (
      .clka (~clk),
      .ena  (fetch),
      .addra(inst_addr),
      .douta(instruction_wire)
  );

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      instruction_register <= 32'hC0000000;  // NOP
    end else if (fetch) begin
      instruction_register <= instruction_wire;
    end
  end

  assign opcode  = instruction_register[31:24];
  assign rs_addr = instruction_register[23:20];
  assign rt_addr = instruction_register[19:16];
  assign rd_addr = instruction_register[15:12];
  assign shamt   = instruction_register[11:7];
  assign funct   = instruction_register[6:0];
  assign imm     = instruction_register[15:0];
  assign jta     = instruction_register[23:0];
endmodule
