// File: rtl/ibex_pim_unit.sv
// Author: ChatGPT (scaffold for integration into Ibex RISC-V core)
// Purpose: Multi-cycle Processing-In-Memory (PIM) functional unit
// - Handshake: req_valid / req_ready
// - Completion: done (pulse), result + rd index, optional irq
// - Paramaterizable latency and data width
// - Example ops: simple arithmetic, multiply, AND, OR, XOR, DOT (vector dot using registers)
// - Optional memory-master interfaces are left as stubs for you to implement (AXI/TileLink/etc.)
//
// Usage notes:
// - This module expects rs1_val and rs2_val to be valid when req_valid & req_ready handshake completes.
// - It drives `done` high for one cycle when result is available and asserts result/result_rd_idx.
// - For integration: when done is asserted, EX stage should issue a normal writeback to regfile using result_rd_idx.
// - Configure LATENCY to model the PIM operation latency (cycles).
//
// Reset semantics: rst_n is active-low (compatible with many Ibex nets). If your Ibex uses active-high reset, adapt rst_n accordingly.

module ibex_pim_unit #(
  parameter int DATA_WIDTH = 32,      // width of data / registers (RV32)
  parameter int RD_IDX_WIDTH = 5,     // width of destination register index (5 -> 32 regs)
  parameter int LATENCY = 8,          // default op latency in cycl+6+3-3
  parameter bit ENABLE_MEM_IF = 0     // if 1, memory master interface ports are enabled (stubbed)
) (
  input  wire                     clk,
  input  wire                     rst_n,         // active-low reset
  
  // Request interface (from ID/EX)
  input  wire                     req_valid,
  output reg                      req_ready,
  input  wire [6:0]               funct7,        // primary PIM opcode (encoding from decoder)
  input  wire [2:0]               funct3,        // sub-op / small flags
  input  wire [RD_IDX_WIDTH-1:0]  rs1_idx,
  input  wire [RD_IDX_WIDTH-1:0]  rs2_idx,
  input  wire [DATA_WIDTH-1:0]    rs1_val,
  input  wire [DATA_WIDTH-1:0]    rs2_val,
  input  wire [RD_IDX_WIDTH-1:0]  rd_idx,

  // Completion / result to core (pulse on `done`)
  output reg                      done,          // pulse 1 cycle when result is ready
  output reg [DATA_WIDTH-1:0]     result,        // result to be written back
  output reg [RD_IDX_WIDTH-1:0]   result_rd_idx, // destination register index

  // Optional interrupt to core when op completes (useful if you don't poll)
  output wire                     irq,

  // Status / debug register output (32-bit; lower bits used)
  output wire [31:0]              status

  // -----------------------
  // Optional memory / bus ports (stubs)
  // If ENABLE_MEM_IF == 1, you should replace these stubs with real AXI/TileLink ports
  // and implement memory accesses for PIM (DMA/master). They are intentionally not
  // connected to avoid forcing a particular bus protocol on you.
  // -----------------------
  // Example placeholders (unconnected unless you implement them):
  //
  // output wire axi_awvalid,
  // input  wire axi_awready,
  // output wire [31:0] axi_awaddr,
  // ...
  // (Implement AXI master here if PIM needs direct memory access)
);

// -----------------------------------------------------------------------------
// Local type/state declarations
// -----------------------------------------------------------------------------
typedef enum logic [1:0] { S_IDLE = 2'b00, S_ACPT = 2'b01, S_BUSY = 2'b10, S_WRITEBACK = 2'b11 } state_t;
state_t state_q, state_d;

localparam int LATENCY_WIDTH = $clog2((LATENCY>0) ? LATENCY+1 : 2);

// Internal registers
reg [LATENCY_WIDTH-1:0] latency_cnt_q, latency_cnt_d;

// Latch request inputs to internal regs to insulate from source changes
reg [6:0]  req_funct7_q;
reg [2:0]  req_funct3_q;
reg [RD_IDX_WIDTH-1:0] req_rs1_idx_q;
reg [RD_IDX_WIDTH-1:0] req_rs2_idx_q;
reg [DATA_WIDTH-1:0]   req_rs1_val_q;
reg [DATA_WIDTH-1:0]   req_rs2_val_q;
reg [RD_IDX_WIDTH-1:0] req_rd_idx_q;

logic unused_req_rs_idx;
assign unused_req_rs_idx = ^{req_rs1_idx_q, req_rs2_idx_q};

logic [6:0] unused_pim_op_encodings;
assign unused_pim_op_encodings = PIM_OP_NOP ^ PIM_OP_RSVD1;

// Error flag (e.g., unsupported op)
reg error_flag_q, error_flag_d;

// status word mapping
// Bits [1:0] => state, bit2 => busy, bit3 => error
assign status = {28'd0,
                 error_flag_q,                 // bit3
                 (state_q != S_IDLE),          // bit2: busy
                 state_q                         // bits1:0
                };

// irq: pulse when done (can be level if your platform prefers)
assign irq = done;

logic unused_enable_mem_if;
assign unused_enable_mem_if = ENABLE_MEM_IF;

// -----------------------------------------------------------------------------
// Simple opcodes mapping (example set)
// - These are sample operations. Replace or extend as needed to match your funct7/funct3 mapping
// - We use funct7 (7 bits) as primary op selector, funct3 as minor flags.
// -----------------------------------------------------------------------------
localparam [6:0] PIM_OP_NOP   = 7'd0;
localparam [6:0] PIM_OP_ADD   = 7'd1;   // result = rs1_val + rs2_val
localparam [6:0] PIM_OP_SUB   = 7'd2;   // result = rs1_val - rs2_val
localparam [6:0] PIM_OP_MUL   = 7'd3;   // result = rs1_val * rs2_val (truncated)
localparam [6:0] PIM_OP_AND   = 7'd4;
localparam [6:0] PIM_OP_OR    = 7'd5;
localparam [6:0] PIM_OP_XOR   = 7'd6;
localparam [6:0] PIM_OP_DOT   = 7'd7;   // DOT: dot product of small vector encoded in funct3/rs* (example)
localparam [6:0] PIM_OP_RSVD1 = 7'd8;   // reserved for future

// For DOT op, we interpret funct3 as a small length (0..7 -> length 1..8)
localparam int DOT_MAX_LEN = 8;

// -----------------------------------------------------------------------------
// Combinational ALU-like compute for simple ops (no memory access)
// For more complex PIM microarch, replace with your datapath here.
// -----------------------------------------------------------------------------
function automatic logic [DATA_WIDTH-1:0] compute_primitive(
  input [6:0] op,
  input [2:0] sub,
  input [DATA_WIDTH-1:0] a,
  input [DATA_WIDTH-1:0] b
);
  logic signed [DATA_WIDTH-1:0] sa, sb;
  logic unused_sub_sa_sb;
  assign unused_sub_sa_sb = ^{sub, sa, sb};
  sa = a;
  sb = b;
  case (op)
    PIM_OP_ADD: compute_primitive = a + b;
    PIM_OP_SUB: compute_primitive = a - b;
    PIM_OP_MUL: compute_primitive = (a * b); // truncated to DATA_WIDTH
    PIM_OP_AND: compute_primitive = a & b;
    PIM_OP_OR : compute_primitive = a | b;
    PIM_OP_XOR: compute_primitive = a ^ b;
    default:    compute_primitive = '0;
  endcase
  
endfunction

// -----------------------------------------------------------------------------
// DOT product micro-op example (very small, uses rs1_val and rs2_val as packed vectors)
// - This is a *toy* encoding: interpret rs1_val and rs2_val as containing up to 4 8-bit lanes for DOT.
// - You will probably replace this with a memory-driven DOT for real PIM.
// -----------------------------------------------------------------------------
function automatic logic [DATA_WIDTH-1:0] compute_dot_packed(
  input [2:0] len_enc,
  input [DATA_WIDTH-1:0] a,
  input [DATA_WIDTH-1:0] b
);
  //int len = (len_enc == 3'd0) ? 1 : len_enc; // map 0->1, 1->1, etc. (user can choose)
  int len = (len_enc == 3'd0) ? 1 : int'(len_enc);
  // Interpret each lane as 8-bit signed integer
  int i;
  logic signed [7:0] lane_a;
  logic signed [7:0] lane_b;
  logic signed [31:0] accum;
  accum = 0;
  for (i = 0; i < DOT_MAX_LEN; i++) begin
    if (i < len) begin
      lane_a = a[i*8 +: 8]; // Safer way to extract 8-bit slice
      lane_b = b[i*8 +: 8]; // Safer way to extract 8-bit slice
      //lane_a = a >> (i*8);
      //lane_b = b >> (i*8);
      accum += lane_a * lane_b;
    end
  end
  compute_dot_packed = accum[DATA_WIDTH-1:0];
endfunction

// -----------------------------------------------------------------------------
// Main accept / state machine
// -----------------------------------------------------------------------------
always_comb begin
  // default next-state values
  state_d = state_q;
  latency_cnt_d = latency_cnt_q;
  req_ready = 1'b0;
  error_flag_d = error_flag_q;
  // default: don't change the latched request regs here; they are updated only when we accept
  done = 1'b0;

  case (state_q)
    S_IDLE: begin
      req_ready = 1'b1;      // ready to accept a request
      if (req_valid) begin
        // Accept the request on the same cycle: core should sample req_ready & req_valid handshake
        state_d = S_ACPT;
      end
    end

    S_ACPT: begin
      // Latch accepted request and move to BUSY
      // req_ready deasserted until writeback completes
      req_ready = 1'b0;
      // initialize latency counter
      // LATENCY of 0 => immediate writeback next cycle
      //latency_cnt_d = (LATENCY > 0) ? (LATENCY - 1) : 0;
      latency_cnt_d = (LATENCY > 0) ? (LATENCY_WIDTH'(LATENCY - 1)) : {LATENCY_WIDTH{1'b0}};
      state_d = S_BUSY;
    end

    S_BUSY: begin
      req_ready = 1'b0;
      if (latency_cnt_q == 0) begin
        state_d = S_WRITEBACK;
      end
    end

    S_WRITEBACK: begin
      // produce one-cycle done pulse and go back to IDLE
      done = 1'b1;
      state_d = S_IDLE;
      req_ready = 1'b1;
    end

    default: begin
      state_d = S_IDLE;
      req_ready = 1'b1;
    end
  endcase
end

// -----------------------------------------------------------------------------
// Sequential update: latch request and perform compute when accepted
// -----------------------------------------------------------------------------
always_ff @(posedge clk or negedge rst_n) begin
  if (!rst_n) begin
    state_q <= S_IDLE;
    latency_cnt_q <= '0;
    req_funct7_q <= '0;
    req_funct3_q <= '0;
    req_rs1_idx_q <= '0;
    req_rs2_idx_q <= '0;
    req_rd_idx_q  <= '0;
    req_rs1_val_q <= '0;
    req_rs2_val_q <= '0;
    result <= '0;
    result_rd_idx <= '0;
    error_flag_q <= 1'b0;
  end else begin
    state_q <= state_d;
    latency_cnt_q <= latency_cnt_d;
    error_flag_q <= error_flag_d;

    // Accepting a new request transfers inputs to internal latch
    if ((state_q == S_IDLE) && req_valid && req_ready) begin
      req_funct7_q <= funct7;
      req_funct3_q <= funct3;
      req_rs1_idx_q <= rs1_idx;
      req_rs2_idx_q <= rs2_idx;
      req_rs1_val_q <= rs1_val;
      req_rs2_val_q <= rs2_val;
      req_rd_idx_q  <= rd_idx;
      error_flag_q  <= 1'b0;
      // set latency counter initial (we set latency_cnt_d combinationally)
    end

    // Busy countdown
    if (state_q == S_BUSY) begin
      if (latency_cnt_q != 0) begin
        latency_cnt_q <= latency_cnt_q - 1;
      end else begin
        // when countdown reaches zero, compute result (one cycle before WRITEBACK)
        logic [DATA_WIDTH-1:0] computed;
        computed = '0;
        // dispatch based on req_funct7_q
        unique case (req_funct7_q)
          PIM_OP_ADD,
          PIM_OP_SUB,
          PIM_OP_MUL,
          PIM_OP_AND,
          PIM_OP_OR,
          PIM_OP_XOR: begin
            computed = compute_primitive(req_funct7_q, req_funct3_q, req_rs1_val_q, req_rs2_val_q);
          end
          PIM_OP_DOT: begin
            computed = compute_dot_packed(req_funct3_q, req_rs1_val_q, req_rs2_val_q);
          end
          default: begin
            computed = '0;
            error_flag_q <= 1'b1; // unsupported op
          end
        endcase

        // latch result and rd index for writeback stage
        result <= computed;
        result_rd_idx <= req_rd_idx_q;
      end
    end

    // WRITEBACK state: pulse done (combinational sets done, sequential holds result)
    if (state_q == S_WRITEBACK) begin
      // done pulse is combinational; no extra sequential behavior needed here
      // keep result/result_rd_idx stable until core samples it
      // (we already latched result in BUSY when countdown reached zero)
    end
  end
end

// -----------------------------------------------------------------------------
// Optional: Memory interface stubs (unimplemented in scaffold)
// If you plan to allow the PIM to fetch/process/store large memory regions, implement
// a bus-master here (AXI/TileLink/Custom) and add arbitration with system bus.
// Keep memory reads/writes and DMA under the PIM's control; ensure proper coherency
// with CPU caches (or require software-managed coherency).
// -----------------------------------------------------------------------------

// -----------------------------------------------------------------------------
// End of module
// -----------------------------------------------------------------------------
endmodule

