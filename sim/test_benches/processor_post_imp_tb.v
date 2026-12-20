`timescale 1ns / 1ps
// Post-implementation timing testbench for /sim/test_programs/test_all.asm
// Touches only top-level ports (clk, rst, halt) so it vivado doesn't say stuff
// like curr_pc isn't under pc_unit.

module processor_post_imp_tb;
  reg  clk;
  reg  rst;
  wire halt;

  processor uut (
      .clk (clk),
      .rst (rst),
      .halt(halt)
  );

  initial begin
    clk = 1'b0;
    rst = 1'b1;
  end

  always #5 clk = ~clk;

  localparam integer TIMEOUT_NS = 200000;

  initial begin
    rst = 1'b1;
    #200;
    rst = 1'b0;

    wait (halt === 1'b1);
    #200;
    $display("-- HALT reached at %0t ns --", $time);
    $finish;
  end

  initial begin
    #(TIMEOUT_NS);
    if (halt !== 1'b1) begin
      $error("xxx TIMEOUT waiting for halt after %0d ns (halt=%b) xxx", TIMEOUT_NS, halt);
      $finish;
    end
  end
endmodule
