// Copyright lowRISC contributors.
// Copyright 2018 ETH Zurich and University of Bologna, see also CREDITS.md.
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

/**
 * Execution stage
 *
 * Execution block: Hosts ALU and MUL/DIV unit
 */
module ibex_ex_block #(
  parameter ibex_pkg::rv32m_e RV32M           = ibex_pkg::RV32MFast,
  parameter ibex_pkg::rv32b_e RV32B           = ibex_pkg::RV32BNone,
  parameter bit               BranchTargetALU = 0
) (
  input  logic                  clk_i,
  input  logic                  rst_ni,

  // ALU
  input  ibex_pkg::alu_op_e     alu_operator_i,
  input  logic [31:0]           alu_operand_a_i,
  input  logic [31:0]           alu_operand_b_i,
  input  logic                  alu_instr_first_cycle_i,

  // Branch Target ALU
  // All of these signals are unused when BranchTargetALU == 0
  input  logic [31:0]           bt_a_operand_i,
  input  logic [31:0]           bt_b_operand_i,

  // Multiplier/Divider
  input  ibex_pkg::md_op_e      multdiv_operator_i,
  input  logic                  mult_en_i,             // dynamic enable signal, for FSM control
  input  logic                  div_en_i,              // dynamic enable signal, for FSM control
  input  logic                  mult_sel_i,            // static decoder output, for data muxes
  input  logic                  div_sel_i,             // static decoder output, for data muxes
  input  logic  [1:0]           multdiv_signed_mode_i,
  input  logic [31:0]           multdiv_operand_a_i,
  input  logic [31:0]           multdiv_operand_b_i,
  input  logic                  multdiv_ready_id_i,
  input  logic                  data_ind_timing_i,
//`ifdef ENABLE_PIM
  input  logic			pim_req_valid_i,
  input  logic   [6:0]		pim_funct7_i,
  input  logic   [2:0]		pim_funct3_i,
  input  logic   [4:0]		pim_rs1_idx_i,
  input  logic   [4:0]		pim_rs2_idx_i,
  input  logic   [4:0]		pim_rd_idx_i,
  input  logic   [31:0]		pim_rs1_val_i,
  input  logic   [31:0]		pim_rs2_val_i,
  output  wire			pim_req_ready_o,
  output  wire			pim_done_o,
  output  wire			pim_busy_o,
  output  wire   [31:0]		pim_result_o,
  output  wire   [4:0]		pim_result_rd_idx_o,
//`endif

  // intermediate val reg
  output logic [1:0]            imd_val_we_o,
  output logic [33:0]           imd_val_d_o[2],
  input  logic [33:0]           imd_val_q_i[2],
   

  // Outputs
  output logic [31:0]           alu_adder_result_ex_o, // to LSU
  output logic [31:0]           result_ex_o,
  output logic [31:0]           branch_target_o,       // to IF
  output logic                  branch_decision_o,     // to ID

  output logic                  ex_valid_o             // EX has valid output
);

  import ibex_pkg::*;

  logic [31:0] alu_result, multdiv_result;

  logic [32:0] multdiv_alu_operand_b, multdiv_alu_operand_a;
  logic [33:0] alu_adder_result_ext;
  logic        alu_cmp_result, alu_is_equal_result;
  logic        multdiv_valid;
  logic        multdiv_sel;
  logic [31:0] alu_imd_val_q[2];
  logic [31:0] alu_imd_val_d[2];
  logic [ 1:0] alu_imd_val_we;
  logic [33:0] multdiv_imd_val_d[2];
  logic [ 1:0] multdiv_imd_val_we;
  //`ifdef ENABLE_PIM
  logic pim_sel;
  //`endif
  
  /*reg  pim_req_valid_o;
  reg [6:0] pim_funct7_o;
  reg [2:0] pim_funct3_o;
  reg [4:0] pim_rs1_idx_o;
  reg [4:0] pim_rs2_idx_o;
  reg [31:0] pim_rs1_val_o;
  reg [31:0] pim_rs2_val_o;
  reg [4:0] pim_rd_idx_o;*/
  
  
  /*wire        pim_req_valid;
  wire        pim_req_ready;
  wire [6:0]  pim_funct7;
  wire [2:0]  pim_funct3;
  wire [4:0]  pim_rs1_idx, pim_rs2_idx, pim_rd_idx;
  wire [31:0] pim_rs1_val, pim_rs2_val;
  wire        pim_done;
  wire [31:0] pim_result;
  wire [4:0]  pim_result_rd_idx;
  wire [31:0] pim_status;
  wire        pim_irq; */
  

  /*
    The multdiv_i output is never selected if RV32M=RV32MNone
    At synthesis time, all the combinational and sequential logic
    from the multdiv_i module are eliminated
  */
  if (RV32M != RV32MNone) begin : gen_multdiv_m
    assign multdiv_sel = mult_sel_i | div_sel_i;
  end else begin : gen_multdiv_no_m
    assign multdiv_sel = 1'b0;
  end

  // Intermediate Value Register Mux
  assign imd_val_d_o[0] = multdiv_sel ? multdiv_imd_val_d[0] : {2'b0, alu_imd_val_d[0]};
  assign imd_val_d_o[1] = multdiv_sel ? multdiv_imd_val_d[1] : {2'b0, alu_imd_val_d[1]};
  assign imd_val_we_o   = multdiv_sel ? multdiv_imd_val_we : alu_imd_val_we;
  

  assign alu_imd_val_q = '{imd_val_q_i[0][31:0], imd_val_q_i[1][31:0]};
  
  //`ifdef ENABLE_PIM
  assign pim_sel = pim_done_w;
  assign result_ex_o = (pim_sel) ? pim_result_w : (multdiv_sel ? multdiv_result : alu_result);
  //`else
  //assign result_ex_o  = multdiv_sel ? multdiv_result : alu_result;
  //`endif

  // branch handling
  assign branch_decision_o  = alu_cmp_result;

  if (BranchTargetALU) begin : g_branch_target_alu
    logic [32:0] bt_alu_result;
    logic        unused_bt_carry;

    assign bt_alu_result   = bt_a_operand_i + bt_b_operand_i;

    assign unused_bt_carry = bt_alu_result[32];
    assign branch_target_o = bt_alu_result[31:0];
  end else begin : g_no_branch_target_alu
    // Unused bt_operand signals cause lint errors, this avoids them
    logic [31:0] unused_bt_a_operand, unused_bt_b_operand;

    assign unused_bt_a_operand = bt_a_operand_i;
    assign unused_bt_b_operand = bt_b_operand_i;

    assign branch_target_o = alu_adder_result_ex_o;
  end

  /////////
  // ALU //
  /////////

  ibex_alu #(
    .RV32B(RV32B)
  ) alu_i (
    .operator_i         (alu_operator_i),
    .operand_a_i        (alu_operand_a_i),
    .operand_b_i        (alu_operand_b_i),
    .instr_first_cycle_i(alu_instr_first_cycle_i),
    .imd_val_q_i        (alu_imd_val_q),
    .imd_val_we_o       (alu_imd_val_we),
    .imd_val_d_o        (alu_imd_val_d),
    .multdiv_operand_a_i(multdiv_alu_operand_a),
    .multdiv_operand_b_i(multdiv_alu_operand_b),
    .multdiv_sel_i      (multdiv_sel),
    .adder_result_o     (alu_adder_result_ex_o),
    .adder_result_ext_o (alu_adder_result_ext),
    .result_o           (alu_result),
    .comparison_result_o(alu_cmp_result),
    .is_equal_result_o  (alu_is_equal_result)
  );
  
  
  
 //`ifdef ENABLE_PIM
  // PIM Unit Outputs (Internal Wires)
  wire [31:0] pim_result_w;
  wire [4:0] pim_result_rd_idx_w;
  wire pim_req_ready_w;
  wire pim_done_w;
  wire pim_irq_w;
  wire [31:0] pim_status_w;

  // PIM unit state tracking
  reg pim_op_active_q, pim_op_active_d;
  
  // Instantiate the PIM unit
  ibex_pim_unit #(
    .DATA_WIDTH(32),
    .RD_IDX_WIDTH(5),
    .LATENCY(8), // You can tune this
    .ENABLE_MEM_IF(0)
  ) u_ibex_pim (
    .clk(clk_i),
    .rst_n(rst_ni),
    .req_valid (pim_req_valid_i),
    .req_ready (pim_req_ready_w),
    .funct7 (pim_funct7_i),
    .funct3 (pim_funct3_i),
    .rs1_idx (pim_rs1_idx_i),
    .rs2_idx (pim_rs2_idx_i),
    .rs1_val (pim_rs1_val_i),
    .rs2_val (pim_rs2_val_i),
    .rd_idx (pim_rd_idx_i),
    .done (pim_done_w),
    .result (pim_result_w),
    .result_rd_idx (pim_result_rd_idx_w),
    .irq (pim_irq_w),
    .status (pim_status_w)
  );

  // PIM Active/Busy State Machine (Sequential)
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      pim_op_active_q <= 1'b0;
    end else begin
      pim_op_active_q <= pim_op_active_d;
    end
  end
  
  // PIM Active/Busy State Machine (Combinational)
  always_comb begin
    // Default: hold current state
    pim_op_active_d = pim_op_active_q; 
  
    // Accept/Start: PIM unit is active if a request is accepted
    if (pim_req_valid_i && pim_req_ready_w) begin
      pim_op_active_d = 1'b1;
    end
  
    // Done/Clear: PIM unit clears when it asserts 'done'
    if (pim_done_w) begin
      pim_op_active_d = 1'b0;
    end
  end
  
  // PIM Outputs to the ID Stage (The Busy/Stall Signal)
  assign pim_req_ready_o = pim_req_ready_w;
  assign pim_done_o = pim_done_w;
  // PIM is busy if it is currently executing an accepted instruction
  assign pim_busy_o = pim_op_active_q;
  assign pim_result_o        = pim_result_w;
  assign pim_result_rd_idx_o = pim_result_rd_idx_w;
  // You may want to expose the PIM result rd_idx as an output if needed for hazard checking 
  // (though ID stage should handle that based on the main instruction's rd index)
  logic unused_pim_status_irq;
  assign unused_pim_status_irq = ^{pim_status_w, pim_irq_w};
  
 //`endif
  
  
  
  
  /*ibex_pim_unit #(
    .DATA_WIDTH(32),
    .RD_IDX_WIDTH(5),
    .LATENCY(8),        // model latency, tune per your microarch
    .ENABLE_MEM_IF(0)   // set to 1 if you implement memory master ports
  ) u_ibex_pim (
    .clk(clk),
    .rst_n(~rst), // if your reset is active-high 'rst', invert accordingly
    .req_valid(pim_req_valid),
    .req_ready(pim_req_ready),
    .funct7(pim_funct7),
    .funct3(pim_funct3),
    .rs1_idx(pim_rs1_idx),
    .rs2_idx(pim_rs2_idx),
    .rs1_val(pim_rs1_val),
    .rs2_val(pim_rs2_val),
    .rd_idx(pim_rd_idx),
    .done(pim_done),
    .result(pim_result),
    .result_rd_idx(pim_result_rd_idx),
    .irq(pim_irq),
    .status(pim_status)
);*/
  
  
  
  

  ////////////////
  // Multiplier //
  ////////////////

  if (RV32M == RV32MSlow) begin : gen_multdiv_slow
    ibex_multdiv_slow multdiv_i (
      .clk_i             (clk_i),
      .rst_ni            (rst_ni),
      .mult_en_i         (mult_en_i),
      .div_en_i          (div_en_i),
      .mult_sel_i        (mult_sel_i),
      .div_sel_i         (div_sel_i),
      .operator_i        (multdiv_operator_i),
      .signed_mode_i     (multdiv_signed_mode_i),
      .op_a_i            (multdiv_operand_a_i),
      .op_b_i            (multdiv_operand_b_i),
      .alu_adder_ext_i   (alu_adder_result_ext),
      .alu_adder_i       (alu_adder_result_ex_o),
      .equal_to_zero_i   (alu_is_equal_result),
      .data_ind_timing_i (data_ind_timing_i),
      .valid_o           (multdiv_valid),
      .alu_operand_a_o   (multdiv_alu_operand_a),
      .alu_operand_b_o   (multdiv_alu_operand_b),
      .imd_val_q_i       (imd_val_q_i),
      .imd_val_d_o       (multdiv_imd_val_d),
      .imd_val_we_o      (multdiv_imd_val_we),
      .multdiv_ready_id_i(multdiv_ready_id_i),
      .multdiv_result_o  (multdiv_result)
    );
  end else if (RV32M == RV32MFast || RV32M == RV32MSingleCycle) begin : gen_multdiv_fast
    ibex_multdiv_fast #(
      .RV32M(RV32M)
    ) multdiv_i (
      .clk_i             (clk_i),
      .rst_ni            (rst_ni),
      .mult_en_i         (mult_en_i),
      .div_en_i          (div_en_i),
      .mult_sel_i        (mult_sel_i),
      .div_sel_i         (div_sel_i),
      .operator_i        (multdiv_operator_i),
      .signed_mode_i     (multdiv_signed_mode_i),
      .op_a_i            (multdiv_operand_a_i),
      .op_b_i            (multdiv_operand_b_i),
      .alu_operand_a_o   (multdiv_alu_operand_a),
      .alu_operand_b_o   (multdiv_alu_operand_b),
      .alu_adder_ext_i   (alu_adder_result_ext),
      .alu_adder_i       (alu_adder_result_ex_o),
      .equal_to_zero_i   (alu_is_equal_result),
      .data_ind_timing_i (data_ind_timing_i),
      .imd_val_q_i       (imd_val_q_i),
      .imd_val_d_o       (multdiv_imd_val_d),
      .imd_val_we_o      (multdiv_imd_val_we),
      .multdiv_ready_id_i(multdiv_ready_id_i),
      .valid_o           (multdiv_valid),
      .multdiv_result_o  (multdiv_result)
    );
  end

  // Multiplier/divider may require multiple cycles. The ALU output is valid in the same cycle
  // unless the intermediate result register is being written (which indicates this isn't the
  // final cycle of ALU operation).
  //assign ex_valid_o = multdiv_sel ? multdiv_valid : ~(|alu_imd_val_we);
  
  
  //`ifdef ENABLE_PIM
  assign ex_valid_o = (multdiv_sel ? multdiv_valid : (pim_op_active_q ? pim_done_w : ~(|alu_imd_val_we)));
  //`else
  // Original logic
  //assign ex_valid_o = multdiv_sel ? multdiv_valid : ~(|alu_imd_val_we);
  //`endif
  
  
  

`ifdef INC_ASSERT
  // This is intended to be accessed via hierarchical references so isn't output from this module nor
  // used in any logic in this module
  logic sva_multdiv_fsm_idle;

  if (RV32M == RV32MSlow) begin : gen_multdiv_sva_idle_slow
    assign sva_multdiv_fsm_idle = gen_multdiv_slow.multdiv_i.sva_fsm_idle;
  end else if (RV32M == RV32MFast || RV32M == RV32MSingleCycle) begin : gen_multdiv_sva_idle_fast
    assign sva_multdiv_fsm_idle = gen_multdiv_fast.multdiv_i.sva_fsm_idle;
  end else begin : gen_multdiv_sva_idle_none
    assign sva_multdiv_fsm_idle = 1'b1;
  end

  // Mark the sva_multdiv_fsm_idle as unused to avoid lint issues
  logic unused_sva_multdiv_fsm_idle;
  assign unused_sva_multdiv_fsm_idle = sva_multdiv_fsm_idle;
`endif

endmodule
