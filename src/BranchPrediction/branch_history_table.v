// 256-entry, 4-way set-associative (64 sets) Branch History / Target Table
// Stores previously taken branches and jumps with true 2-bit LRU replacement per way.
// Each entry stores valid, is_uncond (1 for j/jal/jr, 0 for conditional),
// 24-bit tag (pc[31:8]), 30-bit word-aligned target address (target[31:2]),
// and a 2-bit LRU age counter (0 = MRU, 3 = LRU).
// Only valid and lru_cnt carry async reset; tags, is_uncond, and target do not,
// reducing reset fanout on FPGA. LRU ages update on both update/allocation and
// IF lookup hits (with update winning on same-set collisions to preserve the
// {0..3} LRU permutation invariant).
//
// @params:
//      * clk           : system clock
//      * rst           : asynchronous active-high reset
//      * if_pc         : IF-stage PC for combinational lookup
//      * btb_hit       : 1 if if_pc hits a valid entry in the table
//      * btb_is_uncond : 1 if matching entry is an unconditional jump
//      * btb_target    : predicted 32-bit target PC on hit (0 on miss)
//      * upd_en        : allocate or update an entry on resolved taken branch/jump
//      * upd_pc        : PC of the branch/jump being updated (from IF/ID)
//      * upd_target    : resolved target PC of the branch/jump
//      * upd_is_uncond : 1 if updating entry is unconditional (j/jal/jr)

module branch_history_table #(
    parameter ADDR_BITS   = 32,
    parameter SET_BITS    = 6,
    parameter OFFSET_BITS = 2
) (
    input  wire                 clk,
    input  wire                 rst,
    input  wire [ADDR_BITS-1:0] if_pc,
    output wire                 btb_hit,
    output wire                 btb_is_uncond,
    output wire [ADDR_BITS-1:0] btb_target,

    input wire                 upd_en,
    input wire [ADDR_BITS-1:0] upd_pc,
    input wire [ADDR_BITS-1:0] upd_target,
    input wire                 upd_is_uncond
);
  localparam NUM_SETS = (1 << SET_BITS);
  localparam TAG_BITS = ADDR_BITS - SET_BITS - OFFSET_BITS;
  localparam TARGET_BITS = ADDR_BITS - OFFSET_BITS;

  // Address breakdown for lookup (IF) and update (ID)
  wire [SET_BITS-1:0] if_index = if_pc[SET_BITS+OFFSET_BITS-1 : OFFSET_BITS];
  wire [TAG_BITS-1:0] if_tag = if_pc[ADDR_BITS-1 : SET_BITS+OFFSET_BITS];

  wire [SET_BITS-1:0] upd_index = upd_pc[SET_BITS+OFFSET_BITS-1 : OFFSET_BITS];
  wire [TAG_BITS-1:0] upd_tag = upd_pc[ADDR_BITS-1 : SET_BITS+OFFSET_BITS];
  wire [TARGET_BITS-1:0] upd_target_word = upd_target[ADDR_BITS-1 : OFFSET_BITS];

  // 4-way set-associative storage arrays (4 ways x 64 sets = 256 entries)
  reg valid[0:3][0:NUM_SETS-1];
  reg is_uncond[0:3][0:NUM_SETS-1];
  reg [TAG_BITS-1:0] tags[0:3][0:NUM_SETS-1];
  reg [TARGET_BITS-1:0] target[0:3][0:NUM_SETS-1];

  // 2-bit true LRU age counter per way (0 = MRU, 3 = LRU)
  reg [1:0] lru_cnt[0:3][0:NUM_SETS-1];

  wire [3:0] if_way_hit;
  assign if_way_hit[0] = valid[0][if_index] && (tags[0][if_index] == if_tag);
  assign if_way_hit[1] = valid[1][if_index] && (tags[1][if_index] == if_tag);
  assign if_way_hit[2] = valid[2][if_index] && (tags[2][if_index] == if_tag);
  assign if_way_hit[3] = valid[3][if_index] && (tags[3][if_index] == if_tag);

  assign btb_hit = |if_way_hit;

  reg                   hit_is_uncond;
  reg [TARGET_BITS-1:0] hit_target_word;
  reg [            1:0] if_hit_way;
  always @(*) begin
    casez (if_way_hit)
      4'b???1: begin
        hit_is_uncond   = is_uncond[0][if_index];
        hit_target_word = target[0][if_index];
        if_hit_way      = 2'd0;
      end
      4'b??10: begin
        hit_is_uncond   = is_uncond[1][if_index];
        hit_target_word = target[1][if_index];
        if_hit_way      = 2'd1;
      end
      4'b?100: begin
        hit_is_uncond   = is_uncond[2][if_index];
        hit_target_word = target[2][if_index];
        if_hit_way      = 2'd2;
      end
      4'b1000: begin
        hit_is_uncond   = is_uncond[3][if_index];
        hit_target_word = target[3][if_index];
        if_hit_way      = 2'd3;
      end
      default: begin
        hit_is_uncond   = 1'b0;
        hit_target_word = {TARGET_BITS{1'b0}};
        if_hit_way      = 2'd0;
      end
    endcase
  end

  wire [1:0] if_hit_age = lru_cnt[if_hit_way][if_index];
  wire       if_touch = btb_hit && !(upd_en && (if_index == upd_index));

  assign btb_is_uncond = hit_is_uncond;
  assign btb_target    = {hit_target_word, {OFFSET_BITS{1'b0}}};

  // Parallel tag comparison for ID update
  wire [3:0] upd_way_hit;
  assign upd_way_hit[0] = valid[0][upd_index] && (tags[0][upd_index] == upd_tag);
  assign upd_way_hit[1] = valid[1][upd_index] && (tags[1][upd_index] == upd_tag);
  assign upd_way_hit[2] = valid[2][upd_index] && (tags[2][upd_index] == upd_tag);
  assign upd_way_hit[3] = valid[3][upd_index] && (tags[3][upd_index] == upd_tag);

  wire upd_hit = |upd_way_hit;
  wire [1:0] upd_hit_way = upd_way_hit[0] ? 2'd0 :
                           upd_way_hit[1] ? 2'd1 :
                           upd_way_hit[2] ? 2'd2 : 2'd3;

  wire [1:0] victim_way = (lru_cnt[0][upd_index] == 2'd3) ? 2'd0 :
                          (lru_cnt[1][upd_index] == 2'd3) ? 2'd1 :
                          (lru_cnt[2][upd_index] == 2'd3) ? 2'd2 : 2'd3;

  wire [1:0] touch_way = upd_hit ? upd_hit_way : victim_way;
  wire [1:0] touch_age = upd_hit ? lru_cnt[upd_hit_way][upd_index] : 2'd3;

  // Resettable control storage: valid and true 2-bit LRU age counters
  integer w, s;
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      for (s = 0; s < NUM_SETS; s = s + 1) begin
        for (w = 0; w < 4; w = w + 1) begin
          valid[w][s]   <= 1'b0;
          lru_cnt[w][s] <= 2'd3 - w[1:0];  // way0=3 (first fill), way3=0
        end
      end
    end else begin
      if (upd_en) begin
        if (!upd_hit) begin
          valid[victim_way][upd_index] <= 1'b1;
        end

        for (w = 0; w < 4; w = w + 1) begin
          if (w[1:0] == touch_way) begin
            lru_cnt[w][upd_index] <= 2'd0;
          end else if (lru_cnt[w][upd_index] < touch_age) begin
            lru_cnt[w][upd_index] <= lru_cnt[w][upd_index] + 2'd1;
          end
        end
      end

      if (if_touch) begin
        for (w = 0; w < 4; w = w + 1) begin
          if (w[1:0] == if_hit_way) begin
            lru_cnt[w][if_index] <= 2'd0;
          end else if (lru_cnt[w][if_index] < if_hit_age) begin
            lru_cnt[w][if_index] <= lru_cnt[w][if_index] + 2'd1;
          end
        end
      end
    end
  end

  // Non-reset data storage: is_uncond, tags, and target (always gated by valid)
  always @(posedge clk) begin
    if (upd_en) begin
      if (upd_hit) begin
        is_uncond[upd_hit_way][upd_index] <= upd_is_uncond;
        target[upd_hit_way][upd_index]    <= upd_target_word;
      end else begin
        is_uncond[victim_way][upd_index] <= upd_is_uncond;
        tags[victim_way][upd_index]      <= upd_tag;
        target[victim_way][upd_index]    <= upd_target_word;
      end
    end
  end
endmodule
