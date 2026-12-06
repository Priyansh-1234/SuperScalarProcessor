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
    input  wire        stall_if,
    input  wire        stall_id,
    input  wire        flush_if_id,
    input  wire        fetch,
    input  wire [31:0] inst_addr,
    output wire [31:0] id_instruction,
    output wire [ 7:0] opcode,
    output wire [ 3:0] rs_addr,
    output wire [ 3:0] rt_addr,
    output wire [ 3:0] rd_addr,
    output wire [ 4:0] shamt,
    output wire [ 6:0] funct,
    output wire [15:0] imm,
    output wire [23:0] jta,
    output reg  [31:0] pc_plus_4_if_id
);
  reg if_id_valid;
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      if_id_valid = 1'b0;
    end else begin
      casez ({
        flush_if_id, stall_id
      })
        2'b1?: if_id_valid = 1'b0;
        2'b01: if_id_valid = 1'b0;
        2'b00: if_id_valid = 1'b1;
      endcase
    end
  end

  instruction_rom rom (
      .clka (clk),
      .ena  (~stall_if),
      .addra(inst_addr[11:0]),
      .douta(instruction_wire)
  );
  localparam [31:0] NOP_INST = 32'hC0000000;

  assign id_instruction = if_id_valid ? instruction_wire : NOP_INST;

  assign opcode         = id_instruction[31:24];
  assign rs_addr        = id_instruction[23:20];
  assign rt_addr        = id_instruction[19:16];
  assign rd_addr        = id_instruction[15:12];
  assign shamt          = id_instruction[11:7];
  assign funct          = id_instruction[6:0];
  assign imm            = id_instruction[15:0];
  assign jta            = id_instruction[23:0];

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      pc_plus_4_if_id <= 32'd4;
    end else if (!stall_if) begin
      pc_plus_4_if_id <= inst_addr + 4;
    end
  end

endmodule
