`timescale 1ns / 1ps
// Testbench for checking the functionality of the ALU
// Testcases are generated as I couldn't sit here and think of numbers
// Rest all is handwritten

module alu32_shift_tb;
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

  // Task for testing shift functions
  // shift function requires:
  //      * arithmetic = 1'b0;
  //      * input1
  //      * input2
  //      * shamt
  //      * shift_src
  //      * shift_func
  //      * func_class = 2'b11
  task shift_test;
    input src;
    input [1:0] func;
    input [4:0] shamt_value;
    input signed [31:0] a;
    input signed [31:0] b;
    input signed [31:0] expected;
    begin
      @(negedge clk);
      arithmetic = 1'b0;
      input1 = a;
      input2 = b;
      shamt = shamt_value;
      shift_src = src;
      shift_func = func;
      func_class = 2'b01;
      @(posedge clk);
      case (func)
        2'b00: begin
          if (result === expected) begin
            $display("[PASS]: shift did nothing :)", a, b, expected);
            test_pass_count = test_pass_count + 1;
          end else begin
            $error("[FAIL]: shift did something :(", a, b, expected, result);
            test_fail_count = test_fail_count + 1;
          end
        end
        2'b01: begin
          if (result === expected) begin
            $display("[PASS]: %d << %d = %d", a, src == 1'b0 ? shamt : b[4:0], expected);
            test_pass_count = test_pass_count + 1;
          end else begin
            $error("[FAIL]: %d << %d = %d not %d", a, src == 1'b0 ? shamt : b[4:0], expected,
                   result);
            test_fail_count = test_fail_count + 1;
          end
        end
        2'b10: begin
          if (result === expected) begin
            $display("[PASS]: %d >> %d = %d", a, src == 1'b0 ? shamt : b[4:0], expected);
            test_pass_count = test_pass_count + 1;
          end else begin
            $error("[FAIL]: %d >> %d = %d not %d", a, src == 1'b0 ? shamt : b[4:0], expected,
                   result);
            test_fail_count = test_fail_count + 1;
          end
        end
        2'b11: begin
          if (result === expected) begin
            $display("[PASS]: %d >>> %d = %d", a, src == 1'b0 ? shamt : b[4:0], expected);
            test_pass_count = test_pass_count + 1;
          end else begin
            $error("[FAIL]: %d >>> %d = %d not %d", a, src == 1'b0 ? shamt : b[4:0], expected,
                   result);
            test_fail_count = test_fail_count + 1;
          end
        end
      endcase
    end
  endtask

  initial begin
    $dumpfile("alu32_shift.vcd");
    $dumpvars(0, alu32_shift_tb);

    rst = 1'b1;
    #50;
    rst = 1'b0;
    #50;

    // SHIFT LEFT LOGICAL (2'b01)
    // src = 0 (use shamt; non-zero b verifies b is ignored)
    shift_test(1'b0, 2'b01, 5'd0, 32'h1234_5678, 32'h0000_0004, 32'h1234_5678);
    shift_test(1'b0, 2'b01, 5'd1, 32'h0000_0001, 32'h0000_001F, 32'h0000_0002);
    shift_test(1'b0, 2'b01, 5'd4, 32'h1234_5678, 32'h0000_0000, 32'h2345_6780);
    shift_test(1'b0, 2'b01, 5'd16, 32'hFFFF_FFFF, 32'h0000_0001, 32'hFFFF_0000);
    shift_test(1'b0, 2'b01, 5'd31, 32'h0000_0001, 32'h0000_0000, 32'h8000_0000);
    shift_test(1'b0, 2'b01, 5'd31, 32'hFFFF_FFFE, 32'h0000_0000, 32'h0000_0000);

    // src = 1 (use b[4:0]; non-zero shamt and b[31:5] verify masking & muxing)
    shift_test(1'b1, 2'b01, 5'd7, 32'h1234_5678, 32'hDEAD_BEE0, 32'h1234_5678);  // b[4:0] = 0
    shift_test(1'b1, 2'b01, 5'd0, 32'h1234_5678, 32'hFFFF_FFE4, 32'h2345_6780);  // b[4:0] = 4
    shift_test(1'b1, 2'b01, 5'd1, 32'h0000_0001, 32'hFFFF_FFFF, 32'h8000_0000);  // b[4:0] = 31

    // SHIFT RIGHT LOGICAL (2'b10)
    // src = 0 (use shamt)
    shift_test(1'b0, 2'b10, 5'd0, 32'h8000_0000, 32'h0000_0004, 32'h8000_0000);
    shift_test(1'b0, 2'b10, 5'd1, 32'h8000_0000, 32'h0000_001F, 32'h4000_0000);  // Zero-extends MSB
    shift_test(1'b0, 2'b10, 5'd4, 32'h1234_5678, 32'h0000_0000, 32'h0123_4567);
    shift_test(1'b0, 2'b10, 5'd16, 32'hFFFF_FFFF, 32'h0000_0000, 32'h0000_FFFF);
    shift_test(1'b0, 2'b10, 5'd31, 32'h8000_0000, 32'h0000_0000, 32'h0000_0001);
    shift_test(1'b0, 2'b10, 5'd31, 32'h7FFF_FFFF, 32'h0000_0000, 32'h0000_0000);

    // src = 1 (use b[4:0])
    shift_test(1'b1, 2'b10, 5'd15, 32'h8000_0000, 32'hFFFF_FFE0, 32'h8000_0000);  // b[4:0] = 0
    shift_test(1'b1, 2'b10, 5'd0, 32'hF000_0000, 32'hFFFF_FFE4, 32'h0F00_0000);  // b[4:0] = 4
    shift_test(1'b1, 2'b10, 5'd2, 32'h8000_0000, 32'hFFFF_FFFF, 32'h0000_0001);  // b[4:0] = 31

    // SHIFT RIGHT ARITHMETIC (2'b11)
    // src = 0 (use shamt)
    shift_test(1'b0, 2'b11, 5'd0, 32'h8000_0000, 32'h0000_0004, 32'h8000_0000);
    shift_test(1'b0, 2'b11, 5'd1, 32'h8000_0000, 32'h0000_0000, 32'hC000_0000);  // Sign-extends 1
    shift_test(1'b0, 2'b11, 5'd4, 32'h8000_0000, 32'h0000_0000, 32'hF800_0000);
    shift_test(1'b0, 2'b11, 5'd31, 32'h8000_0000, 32'h0000_0000, 32'hFFFF_FFFF);
    shift_test(1'b0, 2'b11, 5'd15, 32'hFFFF_FFFF, 32'h0000_0000, 32'hFFFF_FFFF);
    shift_test(1'b0, 2'b11, 5'd4, 32'h7FFF_FFFF, 32'h0000_0000,
               32'h07FF_FFFF);  // Positive: sign-extends 0
    shift_test(1'b0, 2'b11, 5'd31, 32'h7FFF_FFFF, 32'h0000_0000, 32'h0000_0000);

    // src = 1 (use b[4:0])
    shift_test(1'b1, 2'b11, 5'd10, 32'h8000_0000, 32'h1234_5600, 32'h8000_0000);  // b[4:0] = 0
    shift_test(1'b1, 2'b11, 5'd0, 32'hF000_0008, 32'hFFFF_FFE4, 32'hFF00_0000);  // b[4:0] = 4
    shift_test(1'b1, 2'b11, 5'd0, 32'h1234_5678, 32'hAAAA_AAA8, 32'h0012_3456);  // b[4:0] = 8
    shift_test(1'b1, 2'b11, 5'd1, 32'h8000_0000, 32'hFFFF_FFFF, 32'hFFFF_FFFF);  // b[4:0] = 31

    if (test_fail_count != 0) begin
      $error("xx %d tests FAILED xx", test_fail_count);
    end else begin
      $display("-- All tests PASSED -- ");
    end
    $finish;
  end
endmodule








