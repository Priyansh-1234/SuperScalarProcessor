`timescale 1ns / 1ps
// Testbench for checking the functionality of the ALU
// Testcases are generated as I couldn't sit here and think of numbers
// Rest all is handwritten

module alu32_logic_tb;
  reg clk, rst, arithmetic, add_bar_sub, shift_src;
  reg signed [31:0] input1;
  reg signed [31:0] input2;
  reg [4:0] shamt;
  reg [1:0] func_class;
  reg [2:0] logic_func;
  reg [1:0] shift_func;

  wire [31:0] result;
  wire zero, sign;
  alu32 uut (
      .clk        (clk),
      .rst        (rst),
      .arithmetic (arithmetic),
      .input1     (input1),
      .input2     (input2),
      .shamt      (shamt),
      .func_class (func_class),
      .add_bar_sub(add_bar_sub),
      .logic_func (logic_func),
      .shift_src  (shift_src),
      .shift_func (shift_func),
      .result     (result),
      .zero       (zero),
      .sign       (sign)
  );

  integer test_pass_count = 0;
  integer test_fail_count = 0;

  initial begin
    clk = 1'b0;
    rst = 1'b0;
    arithmetic = 1'b0;
    input1 = 32'sd0;
    input2 = 32'sd0;
    shamt = 5'd0;
    func_class = 2'd0;
    add_bar_sub = 1'b0;
    logic_func = 3'd0;
    shift_src = 1'b0;
    shift_func = 2'b0;
  end

  always #5 clk = ~clk;

  // Task for testing logical functions
  // logic function requires:
  //      * arithmetic = 1'b0;
  //      * input1
  //      * input2
  //      * func_class = 2'b11
  //      * logic_func
  task logic_test;
    input [2:0] func;
    input signed [31:0] a;
    input signed [31:0] b;
    input signed [31:0] expected;
    begin
      @(negedge clk);
      arithmetic = 1'b0;
      input1 = a;
      input2 = b;
      func_class = 2'b11;
      logic_func = func;
      @(posedge clk);
      case (func)
        3'b000: begin
          if (result === expected) begin
            $display("[PASS]: %d & %d = %d", a, b, expected);
            test_pass_count = test_pass_count + 1;
          end else begin
            $error("[FAIL]: %d & %d = %d not %d", a, b, expected, result);
            test_fail_count = test_fail_count + 1;
          end
        end
        3'b001: begin
          if (result === expected) begin
            $display("[PASS]: %d | %d = %d", a, b, expected);
            test_pass_count = test_pass_count + 1;
          end else begin
            $error("[FAIL]: %d | %d = %d not %d", a, b, expected, result);
            test_fail_count = test_fail_count + 1;
          end
        end
        3'b010: begin
          if (result === expected) begin
            $display("[PASS]: %d ^ %d = %d", a, b, expected);
            test_pass_count = test_pass_count + 1;
          end else begin
            $error("[FAIL]: %d ^ %d = %d not %d", a, b, expected, result);
            test_fail_count = test_fail_count + 1;
          end
        end
        3'b011: begin
          if (result === expected) begin
            $display("[PASS]: ~(%d | %d) = %d", a, b, expected);
            test_pass_count = test_pass_count + 1;
          end else begin
            $error("[FAIL]: ~(%d | %d) = %d not %d", a, b, expected, result);
            test_fail_count = test_fail_count + 1;
          end
        end
        3'b100: begin
          if (result === expected) begin
            $display("[PASS]: ~%d = %d", a, expected);
            test_pass_count = test_pass_count + 1;
          end else begin
            $error("[FAIL]: ~%d = %d not %d", a, expected, result);
            test_fail_count = test_fail_count + 1;
          end
        end
      endcase
    end
  endtask

  initial begin
    $dumpfile("alu32_logic.vcd");
    $dumpvars(0, alu32_logic_tb);

    rst = 1'b1;
    #50;
    rst = 1'b0;
    #50;

    // Logical operation tests
    // AND (3'b000)
    logic_test(3'b000, 32'h0000_0000, 32'h0000_0000, 32'h0000_0000);
    logic_test(3'b000, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF);
    logic_test(3'b000, 32'hFFFF_FFFF, 32'h0000_0000, 32'h0000_0000);
    logic_test(3'b000, 32'hAAAA_AAAA, 32'h5555_5555, 32'h0000_0000);  // Alternating bits
    logic_test(3'b000, 32'hF0F0_F0F0, 32'h3C3C_3C3C, 32'h3030_3030);
    logic_test(3'b000, 32'h1234_5678, 32'hFFFF_0000, 32'h1234_0000);  // Upper-half mask
    logic_test(3'b000, 32'h8000_0001, 32'h8000_0001, 32'h8000_0001);  // MSB & LSB

    // OR (3'b001)
    logic_test(3'b001, 32'h0000_0000, 32'h0000_0000, 32'h0000_0000);
    logic_test(3'b001, 32'hFFFF_FFFF, 32'h0000_0000, 32'hFFFF_FFFF);
    logic_test(3'b001, 32'hAAAA_AAAA, 32'h5555_5555, 32'hFFFF_FFFF);
    logic_test(3'b001, 32'hF0F0_F0F0, 32'h0F0F_0F0F, 32'hFFFF_FFFF);
    logic_test(3'b001, 32'h1234_0000, 32'h0000_5678, 32'h1234_5678);
    logic_test(3'b001, 32'h8000_0000, 32'h0000_0001, 32'h8000_0001);

    // XOR (3'b010)
    logic_test(3'b010, 32'h0000_0000, 32'h0000_0000, 32'h0000_0000);
    logic_test(3'b010, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'h0000_0000);
    logic_test(3'b010, 32'h1234_5678, 32'h1234_5678, 32'h0000_0000);  // Self-cancellation
    logic_test(3'b010, 32'hAAAA_AAAA, 32'h5555_5555, 32'hFFFF_FFFF);
    logic_test(3'b010, 32'h1234_5678, 32'hFFFF_FFFF, 32'hEDCB_A987);  // Bit inversion
    logic_test(3'b010, 32'hF0F0_F0F0, 32'h3C3C_3C3C, 32'hCCCC_CCCC);

    // NOR (3'b011)
    logic_test(3'b011, 32'h0000_0000, 32'h0000_0000, 32'hFFFF_FFFF);
    logic_test(3'b011, 32'hFFFF_FFFF, 32'h0000_0000, 32'h0000_0000);
    logic_test(3'b011, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'h0000_0000);
    logic_test(3'b011, 32'hAAAA_AAAA, 32'h5555_5555, 32'h0000_0000);
    logic_test(3'b011, 32'hAAAA_AAAA, 32'h0000_0000, 32'h5555_5555);
    logic_test(3'b011, 32'hF0F0_F0F0, 32'h00FF_00FF, 32'h0F00_0F00);
    logic_test(3'b011, 32'h8000_0000, 32'h0000_0001, 32'h7FFF_FFFE);

    // NOT (3'b100, ~a; non-zero b values verify b is truly ignored)
    logic_test(3'b100, 32'h0000_0000, 32'h0000_0000, 32'hFFFF_FFFF);
    logic_test(3'b100, 32'h0000_0000, 32'hFFFF_FFFF, 32'hFFFF_FFFF);
    logic_test(3'b100, 32'hFFFF_FFFF, 32'h1234_5678, 32'h0000_0000);
    logic_test(3'b100, 32'hAAAA_AAAA, 32'hAAAA_AAAA, 32'h5555_5555);
    logic_test(3'b100, 32'h5555_5555, 32'hDEAD_BEEF, 32'hAAAA_AAAA);
    logic_test(3'b100, 32'h1234_5678, 32'h0000_0000, 32'hEDCB_A987);
    logic_test(3'b100, 32'h8000_0001, 32'hFFFF_FFFF, 32'h7FFF_FFFE);

    if (test_fail_count != 0) begin
      $error("xx %d tests FAILED xx", test_fail_count);
    end else begin
      $display("-- All tests PASSED -- ");
    end
    $finish;
  end
endmodule
