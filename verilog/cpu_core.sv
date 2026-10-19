// V5: width-parameterized rename/issue/writeback/commit. FETCH_WIDTH controls
// the frontend block size, ISSUE_WIDTH controls the backend lanes. Memory
// operations and the MDU remain single-issue resources; ALU work can issue in
// parallel. Loads pass resolved older stores with byte forwarding; committed
// RAM stores drain through an ordered memory queue.
module cpu_core #(
    parameter integer ROB_DEPTH = 16,
    parameter integer PRF_SIZE = 48,
    parameter integer IQ_DEPTH = 8,
    parameter integer LSQ_DEPTH = 8,
    parameter integer MEM_QUEUE_DEPTH = 8,
    parameter integer ISSUE_WIDTH = 1,
    parameter integer FETCH_WIDTH = 1,
    parameter integer FETCH_QUEUE_DEPTH = 8,
    parameter integer FETCH_OUTSTANDING = 4,
    parameter integer BTB_ENTRIES = 64,
    parameter integer RAS_DEPTH = 0,
    parameter integer EARLY_FETCH = 1,
    parameter integer PREDICT_ENABLE = 1,
    parameter integer TRACE = 0
) (
    input logic clock, reset,
    output logic i_req_valid,
    input logic i_req_ready,
    output logic [31:0] i_req_addr,
    input logic i_rsp_valid,
    output logic i_rsp_ready,
    input logic [FETCH_WIDTH*32-1:0] i_rsp_data,
    input logic i_rsp_error,
    output logic d_req_valid,
    input logic d_req_ready,
    output logic d_req_write,
    output logic [31:0] d_req_addr, d_req_wdata,
    output logic [3:0] d_req_wstrb,
    input logic d_rsp_valid,
    output logic d_rsp_ready,
    input logic [31:0] d_rsp_data,
    input logic d_rsp_error
);
    localparam integer W = ISSUE_WIDTH;
    localparam integer FW = FETCH_WIDTH;
    localparam integer WW = (W > 1) ? $clog2(W + 1) : 1;
    localparam integer FWCW = (FW > 1) ? $clog2(FW + 1) : 1;
    localparam integer MDU_LANE = (W == 1) ? 0 : W - 1;
    localparam integer RW = (ROB_DEPTH > 1) ? $clog2(ROB_DEPTH) : 1;
    localparam integer PW = (PRF_SIZE > 1) ? $clog2(PRF_SIZE) : 1;
    localparam integer QW = (IQ_DEPTH > 1) ? $clog2(IQ_DEPTH) : 1;
    localparam integer CW = $clog2(ROB_DEPTH + 1);
    localparam integer LW = $clog2(LSQ_DEPTH + 1);
    localparam integer MW = MEM_QUEUE_DEPTH > 1 ? $clog2(MEM_QUEUE_DEPTH) : 1;
    localparam integer MCW = $clog2(MEM_QUEUE_DEPTH + 1);
    localparam integer UQ_DEPTH = 16;
    localparam integer UW = (UQ_DEPTH > 1) ? $clog2(UQ_DEPTH) : 1;
    localparam integer UCW = $clog2(UQ_DEPTH + 1);
    localparam [4:0] OP_AUIPC = 5'd11,
                     OP_JAL = 5'd12, OP_JALR = 5'd13, OP_BRANCH = 5'd14,
                     OP_LOAD = 5'd15, OP_STORE = 5'd16, OP_MULDIV = 5'd17;
    localparam [3:0] FAULT_NONE = 4'd0, FAULT_FETCH = 4'd1,
                     FAULT_ILLEGAL = 4'd2, FAULT_ALIGN = 4'd3,
                     FAULT_LOAD = 4'd4, FAULT_STORE = 4'd5;

    logic [PW-1:0] rat [0:31], rrat [0:31];
    logic [31:0] prf [0:PRF_SIZE-1];
    logic [PRF_SIZE-1:0] prf_ready, free_regs, committed_regs;

    logic [ROB_DEPTH-1:0] rob_valid, rob_done, rob_redirect, rob_store_done, rob_store_sent;
    logic [ROB_DEPTH-1:0] rob_is_store, rob_is_load, rob_taken;
    logic [RW-1:0] rob_head, rob_tail;
    logic [CW-1:0] rob_count;
    logic [LW-1:0] lsq_count;
    logic [31:0] rob_pc [0:ROB_DEPTH-1], rob_insn [0:ROB_DEPTH-1];
    logic [31:0] rob_imm [0:ROB_DEPTH-1], rob_target [0:ROB_DEPTH-1];
    logic [31:0] rob_predicted [0:ROB_DEPTH-1], rob_branch_dest [0:ROB_DEPTH-1];
    logic [31:0] rob_addr [0:ROB_DEPTH-1], rob_data [0:ROB_DEPTH-1];
    logic [3:0] rob_strb [0:ROB_DEPTH-1], rob_fault [0:ROB_DEPTH-1];
    logic [4:0] rob_op [0:ROB_DEPTH-1], rob_rd [0:ROB_DEPTH-1];
    logic [2:0] rob_funct3 [0:ROB_DEPTH-1];
    logic [PW-1:0] rob_dst [0:ROB_DEPTH-1], rob_old [0:ROB_DEPTH-1];
    logic [ROB_DEPTH-1:0] rob_use_imm;

    logic [ROB_DEPTH-1:0] head_onehot;
    logic [ROB_DEPTH-1:0] head_onehot_lane [0:W-1];
    logic [RW-1:0] head_rob_lane [0:W-1];
    logic [RW-1:0] dispatch_rob_lane [0:W-1];
    logic [RW-1:0] dispatch_rob_next;

    logic [31:0] lane_pc [0:W-1], lane_insn [0:W-1], lane_data [0:W-1];
    logic [31:0] lane_imm [0:W-1], lane_target [0:W-1];
    logic [31:0] lane_predicted [0:W-1], lane_branch_dest [0:W-1];
    logic [31:0] lane_addr [0:W-1];
    logic [3:0] lane_strb [0:W-1], lane_fault [0:W-1];
    logic [4:0] lane_op [0:W-1], lane_rd [0:W-1];
    logic [2:0] lane_funct3 [0:W-1];
    logic [PW-1:0] lane_dst [0:W-1], lane_old [0:W-1];
    logic [W-1:0] lane_use_imm, lane_valid, lane_done, lane_redirect;
    logic [W-1:0] lane_store_done, lane_store_sent, lane_is_store, lane_is_load;
    logic [W-1:0] lane_taken, lane_bufferable;

    logic [IQ_DEPTH-1:0] iq_valid;
    logic [RW-1:0] iq_rob [0:IQ_DEPTH-1];
    logic [PW-1:0] iq_src1 [0:IQ_DEPTH-1], iq_src2 [0:IQ_DEPTH-1];
    logic [IQ_DEPTH-1:0] iq_ready1, iq_ready2;
    logic [1:0] iq_kind [0:IQ_DEPTH-1];
    logic [ROB_DEPTH-1:0] iq_stores [0:IQ_DEPTH-1];
    logic [ROB_DEPTH-1:0] retiring_store_mask;
    logic [ROB_DEPTH-1:0] rob_retire_mask;

    logic [FW-1:0] fetch_valid, fetch_error_lane;
    logic [FWCW-1:0] fetch_consume;
    logic [FW*32-1:0] fetch_pc, fetch_insn, fetch_predicted;
    logic halted, recovery_pending;
    logic early_pending, early_pulse, recovery_prepared;
    logic [RW-1:0] early_rob;
    logic [31:0] early_target;
    logic early_detect;
    logic [31:0] recovery_pc;

    logic [4:0] dec_op [0:W-1], dec_rs1 [0:W-1], dec_rs2 [0:W-1], dec_rd [0:W-1];
    logic [W-1:0] dec_use_rs1, dec_use_rs2, dec_writes_rd, dec_use_imm, dec_illegal;
    logic [W-1:0] dec_has_dst, dec_memory;
    logic [31:0] dec_imm [0:W-1];
    logic [2:0] dec_funct3 [0:W-1];
    logic [4:0] dispatch_op [0:W-1];
    logic [PW-1:0] dispatch_src1 [0:W-1], dispatch_src2 [0:W-1];
    logic [PW-1:0] pdst [0:W-1], old_pdst [0:W-1];
    logic [W-1:0] dep1, dep2;

    logic [RW-1:0] mq_head, mq_send, mq_tail;
    logic [MCW-1:0] mq_count, mq_unsent;
    logic [MEM_QUEUE_DEPTH-1:0] mq_valid, mq_killed, mq_write, mq_committed;
    logic [31:0] mq_addr [0:MEM_QUEUE_DEPTH-1], mq_data [0:MEM_QUEUE_DEPTH-1];
    logic [31:0] mq_forward [0:MEM_QUEUE_DEPTH-1];
    logic [3:0] mq_strb [0:MEM_QUEUE_DEPTH-1], mq_mask [0:MEM_QUEUE_DEPTH-1];
    logic [1:0] mq_offset [0:MEM_QUEUE_DEPTH-1];
    logic [2:0] mq_funct3 [0:MEM_QUEUE_DEPTH-1];
    logic [RW-1:0] mq_rob [0:MEM_QUEUE_DEPTH-1];
    logic [PW-1:0] mq_dst [0:MEM_QUEUE_DEPTH-1];
    wire mem_busy = mq_count != 0;
    wire mem_sent = mq_count > mq_unsent;
    wire mem_killed = mq_killed[mq_head];
    wire mem_write = mq_write[mq_head];
    wire [RW-1:0] mem_rob = mq_rob[mq_head];
    wire [PW-1:0] mem_dst = mq_dst[mq_head];
    logic mem_response, load_completion, mem_space, mem_enqueue, load_enqueue, load_available;
    logic [31:0] load_shifted, load_value, load_merged;
    logic [31:0] forward_data;
    logic [3:0] forward_mask;
    logic [ROB_DEPTH-1:0] forward_match [0:3], forward_grant [0:3];

    logic mdu_req_valid, mdu_req_available, mdu_result_pending, mdu_result_ready;
    logic [31:0] mdu_result;
    logic [RW-1:0] mdu_rob;
    logic [PW-1:0] mdu_dst;

    logic commit_fire, flush, store_start, dispatch;
    logic [W-1:0] commit_lane;
    logic [WW-1:0] dispatch_count, commit_count;
    logic [WW-1:0] dispatch_mem_count, commit_mem_count;
    logic [31:0] store_start_addr, store_start_data;
    logic [3:0] store_start_strb;
    logic [RW-1:0] store_start_rob;
    logic [2:0] store_start_funct3;
    logic store_start_bufferable;
    logic [W-1:0] store_start_lane;
    logic [ROB_DEPTH-1:0] rob_alloc_mask;
    logic [IQ_DEPTH-1:0] iq_alloc_mask;
    logic [ROB_DEPTH-1:0] iq_stores_lane [0:W-1];
    logic [W-1:0] iq_ready1_lane, iq_ready2_lane;

    logic [PW-1:0] free_index [0:W-1];
    logic [W-1:0] free_found;
    logic [PRF_SIZE-1:0] free_pick_mask;
    integer free_count;
    logic [QW-1:0] iq_free_index [0:W-1];
    logic [W-1:0] iq_free_found;
    logic [IQ_DEPTH-1:0] iq_pick_mask;
    integer iq_free_count;
    integer fetch_count, used_mem, used_fr, ren_fr;

    logic select_fire_any;
    logic [W-1:0] select_found, select_fire;
    logic [IQ_DEPTH-1:0] selected_mask;
    logic [IQ_DEPTH-1:0] candidate [0:W-1];
    logic [IQ_DEPTH-1:0] grant [0:W-1];
    logic [IQ_DEPTH-1:0] ready_ok;
    logic mdu_ready_any;
    logic [IQ_DEPTH-1:0] bypass1, bypass2;
    logic [31:0] bypass_value1 [0:IQ_DEPTH-1], bypass_value2 [0:IQ_DEPTH-1];
    logic [QW-1:0] issue_index [0:W-1];
    logic [W-1:0] ex_valid, execute_slot_ready, execute_resources_ready, issue_valid;
    logic [W-1:0] issue_simple, issue_redirect, issue_branch_taken, issue_misaligned;
    logic [W-1:0] wb_avail_simple;
    logic [W-1:0] wb_valid;
    logic [RW-1:0] wb_rob [0:W-1];
    logic [PW-1:0] wb_dst [0:W-1];
    logic [31:0] wb_value [0:W-1];
    logic [3:0] wb_fault [0:W-1];
    logic [RW-1:0] issue_rob [0:W-1];
    logic [4:0] issue_op [0:W-1];
    logic [PW-1:0] issue_dst [0:W-1];
    logic [2:0] issue_funct3 [0:W-1];
    logic [3:0] issue_initial_fault [0:W-1];
    logic [31:0] issue_pc [0:W-1], issue_imm [0:W-1];
    logic [31:0] issue_predicted [0:W-1];
    logic issue_use_imm [0:W-1];
    logic [31:0] issue_a [0:W-1], issue_b [0:W-1];
    logic [31:0] alu_lhs [0:W-1], alu_rhs [0:W-1], alu_result [0:W-1];
    logic [31:0] issue_address [0:W-1], issue_store_data [0:W-1];
    logic [31:0] issue_target [0:W-1], issue_value [0:W-1];
    logic [3:0] issue_store_strb [0:W-1], issue_fault [0:W-1];
    logic [31:0] issue_branch_dest [0:W-1];
    logic [ROB_DEPTH-1:0] issue_stores [0:W-1];

    integer completion_count, used_wb, wb_slot;
    logic update_valid;
    logic [31:0] update_pc, update_insn, update_target;
    logic update_conditional, update_taken;
    logic [UQ_DEPTH-1:0] uq_valid;
    logic [31:0] uq_pc [0:UQ_DEPTH-1];
    logic [31:0] uq_insn [0:UQ_DEPTH-1];
    logic [31:0] uq_target [0:UQ_DEPTH-1];
    logic [UQ_DEPTH-1:0] uq_conditional, uq_taken;
    logic [UW-1:0] uq_head, uq_tail;
    logic [UCW-1:0] uq_count;
    logic [31:0] uq_push_pc [0:W-1];
    logic [31:0] uq_push_insn [0:W-1];
    logic [31:0] uq_push_target [0:W-1];
    logic [W-1:0] uq_push_conditional, uq_push_taken;
    logic [WW-1:0] uq_push_slots;
    integer uq_branch_count, uq_free_space;
    logic uq_pop, early_head_redirect;
    logic [RW-1:0] early_sel_rob;
    logic [31:0] early_sel_target;

    function automatic [RW-1:0] next_rob(input [RW-1:0] index);
        next_rob = (index == RW'(ROB_DEPTH-1)) ? '0 : index + 1'b1;
    endfunction

    function automatic [RW-1:0] advance_rob(input [RW-1:0] index, input [WW-1:0] steps);
        integer i;
        begin
            advance_rob = index;
            for (i = 0; i < W; i = i + 1)
                if (i < steps) advance_rob = next_rob(advance_rob);
        end
    endfunction

    function automatic [ROB_DEPTH-1:0] advance_head(input [ROB_DEPTH-1:0] onehot,
                                                     input [WW-1:0] steps);
        integer i;
        begin
            advance_head = onehot;
            for (i = 0; i < W; i = i + 1)
                if (i < steps)
                    advance_head = {advance_head[ROB_DEPTH-2:0], advance_head[ROB_DEPTH-1]};
        end
    endfunction

    function automatic [UW-1:0] next_uq(input [UW-1:0] index);
        next_uq = (index == UW'(UQ_DEPTH-1)) ? '0 : index + 1'b1;
    endfunction

    function automatic [UW-1:0] advance_uq(input [UW-1:0] index,
                                            input [WW-1:0] steps);
        integer i;
        begin
            advance_uq = index;
            for (i = 0; i < W; i = i + 1)
                if (i < steps) advance_uq = next_uq(advance_uq);
        end
    endfunction

    function automatic older(input [RW-1:0] a, b, head);
        if ((a >= head) != (b >= head)) older = a >= head;
        else older = a < b;
    endfunction

    fetch_frontend #(
        .FETCH_QUEUE_DEPTH(FETCH_QUEUE_DEPTH), .FETCH_OUTSTANDING(FETCH_OUTSTANDING),
        .BTB_ENTRIES(BTB_ENTRIES), .RAS_DEPTH(RAS_DEPTH), .PREDICT_ENABLE(PREDICT_ENABLE),
        .FETCH_WIDTH(FW)
    ) frontend (
        .clock(clock), .reset(reset),
        .redirect_valid(early_pulse || (flush && !recovery_prepared)),
        .redirect_pc(flush && !recovery_prepared ? recovery_pc : early_target),
        .instruction_valid(fetch_valid), .instruction_consume(fetch_consume),
        .instruction_pc(fetch_pc), .instruction_data(fetch_insn),
        .instruction_predicted_pc(fetch_predicted), .instruction_error(fetch_error_lane),
        .i_req_valid(i_req_valid), .i_req_ready(i_req_ready), .i_req_addr(i_req_addr),
        .i_rsp_valid(i_rsp_valid), .i_rsp_ready(i_rsp_ready),
        .i_rsp_data(i_rsp_data), .i_rsp_error(i_rsp_error),
        .update_valid(update_valid), .update_pc(update_pc),
        .update_insn(update_insn), .update_target(update_target),
        .update_conditional(update_conditional), .update_taken(update_taken)
    );

    generate
        if (ROB_DEPTH < W || PRF_SIZE < 33 || IQ_DEPTH < 1 || LSQ_DEPTH < 1
            || LSQ_DEPTH > ROB_DEPTH || MEM_QUEUE_DEPTH < 1
            || (ISSUE_WIDTH != 1 && ISSUE_WIDTH != 2 && ISSUE_WIDTH != 4)
            || (FETCH_WIDTH != 1 && FETCH_WIDTH != 2 && FETCH_WIDTH != 4)) begin : invalid_parameters
            cpu_core_requires_valid_configuration invalid_configuration();
        end

        for (genvar l = 0; l < W; l = l + 1) begin : lane_heads
            assign head_onehot_lane[l] = advance_head(head_onehot, WW'(l));
            assign head_rob_lane[l] = advance_rob(rob_head, WW'(l));
            assign dispatch_rob_lane[l] = advance_rob(rob_tail, WW'(l));
        end

        for (genvar l = 0; l < W; l = l + 1) begin : decoders
            decoder decode (
                .instruction(fetch_insn[l*32 +: 32]), .op(dec_op[l]),
                .rs1(dec_rs1[l]), .rs2(dec_rs2[l]), .rd(dec_rd[l]),
                .use_rs1(dec_use_rs1[l]), .use_rs2(dec_use_rs2[l]),
                .writes_rd(dec_writes_rd[l]), .use_imm(dec_use_imm[l]),
                .immediate(dec_imm[l]), .funct3(dec_funct3[l]), .illegal(dec_illegal[l])
            );
        end

        for (genvar l = 0; l < W; l = l + 1) begin : alu_lanes
            alu integer_alu (
                .op(issue_op[l]), .lhs(alu_lhs[l]), .rhs(alu_rhs[l]),
                .result(alu_result[l])
            );
        end
    endgenerate

    assign flush = recovery_pending;
    assign dispatch_rob_next = advance_rob(rob_tail, dispatch_count);

    // Lane properties read directly from the rotating ROB head masks.
    always_comb begin
        for (integer l = 0; l < W; l = l + 1) begin
            lane_pc[l] = 32'b0;
            lane_insn[l] = 32'b0;
            lane_data[l] = 32'b0;
            lane_imm[l] = 32'b0;
            lane_target[l] = 32'b0;
            lane_predicted[l] = 32'b0;
            lane_branch_dest[l] = 32'b0;
            lane_addr[l] = 32'b0;
            lane_strb[l] = 4'b0;
            lane_fault[l] = 4'b0;
            lane_op[l] = 5'b0;
            lane_rd[l] = 5'b0;
            lane_funct3[l] = 3'b0;
            lane_dst[l] = '0;
            lane_old[l] = '0;
            lane_use_imm[l] = 1'b0;
            lane_valid[l] = 1'b0;
            lane_done[l] = 1'b0;
            lane_redirect[l] = 1'b0;
            lane_store_done[l] = 1'b0;
            lane_store_sent[l] = 1'b0;
            lane_is_store[l] = 1'b0;
            lane_is_load[l] = 1'b0;
            lane_taken[l] = 1'b0;
            for (integer r = 0; r < ROB_DEPTH; r = r + 1) begin
                lane_addr[l] = lane_addr[l] | (rob_addr[r] & {32{head_onehot_lane[l][r]}});
                lane_branch_dest[l] = lane_branch_dest[l]
                    | (rob_branch_dest[r] & {32{head_onehot_lane[l][r]}});
                lane_data[l] = lane_data[l] | (rob_data[r] & {32{head_onehot_lane[l][r]}});
                lane_done[l] = lane_done[l] | (rob_done[r] && head_onehot_lane[l][r]);
                lane_dst[l] = lane_dst[l] | (rob_dst[r] & {PW{head_onehot_lane[l][r]}});
                lane_fault[l] = lane_fault[l] | (rob_fault[r] & {4{head_onehot_lane[l][r]}});
                lane_imm[l] = lane_imm[l] | (rob_imm[r] & {32{head_onehot_lane[l][r]}});
                lane_insn[l] = lane_insn[l] | (rob_insn[r] & {32{head_onehot_lane[l][r]}});
                lane_is_load[l] = lane_is_load[l] | (rob_is_load[r] && head_onehot_lane[l][r]);
                lane_is_store[l] = lane_is_store[l] | (rob_is_store[r] && head_onehot_lane[l][r]);
                lane_old[l] = lane_old[l] | (rob_old[r] & {PW{head_onehot_lane[l][r]}});
                lane_op[l] = lane_op[l] | (rob_op[r] & {5{head_onehot_lane[l][r]}});
                lane_pc[l] = lane_pc[l] | (rob_pc[r] & {32{head_onehot_lane[l][r]}});
                lane_predicted[l] = lane_predicted[l]
                    | (rob_predicted[r] & {32{head_onehot_lane[l][r]}});
                lane_rd[l] = lane_rd[l] | (rob_rd[r] & {5{head_onehot_lane[l][r]}});
                lane_redirect[l] = lane_redirect[l] | (rob_redirect[r] && head_onehot_lane[l][r]);
                lane_store_done[l] = lane_store_done[l]
                    | (rob_store_done[r] && head_onehot_lane[l][r]);
                lane_store_sent[l] = lane_store_sent[l]
                    | (rob_store_sent[r] && head_onehot_lane[l][r]);
                lane_strb[l] = lane_strb[l] | (rob_strb[r] & {4{head_onehot_lane[l][r]}});
                lane_taken[l] = lane_taken[l] | (rob_taken[r] && head_onehot_lane[l][r]);
                lane_target[l] = lane_target[l] | (rob_target[r] & {32{head_onehot_lane[l][r]}});
                lane_use_imm[l] = lane_use_imm[l] | (rob_use_imm[r] && head_onehot_lane[l][r]);
                lane_valid[l] = lane_valid[l] | (rob_valid[r] && head_onehot_lane[l][r]);
            end
            lane_bufferable[l] = lane_addr[l][31:28] == 0;
        end
    end

    // Decode and rename up to ISSUE_WIDTH instructions per cycle.
    always_comb begin
        for (integer l = 0; l < W; l = l + 1) begin
            dec_has_dst[l] = dec_writes_rd[l] && dec_rd[l] != 0
                          && !dec_illegal[l] && !fetch_error_lane[l];
            dec_memory[l] = !dec_illegal[l] && !fetch_error_lane[l]
                         && (dec_op[l] == OP_LOAD || dec_op[l] == OP_STORE);
            dispatch_op[l] = (fetch_error_lane[l] || dec_illegal[l]) ? 5'd31 : dec_op[l];
        end
    end

    // Free-list and IQ-free snapshots are taken before this cycle's retire.
    always_comb begin
        free_pick_mask = '0;
        free_count = 0;
        for (integer l = 0; l < W; l = l + 1) begin
            free_found[l] = 1'b0;
            free_index[l] = '0;
            for (integer p = PRF_SIZE-1; p >= 1; p = p - 1)
                if (free_regs[p] && !free_pick_mask[p]) begin
                    free_found[l] = 1'b1;
                    free_index[l] = PW'(p);
                end
            if (free_found[l]) begin
                free_pick_mask[free_index[l]] = 1'b1;
                free_count = free_count + 1;
            end
        end

        iq_pick_mask = '0;
        iq_free_count = 0;
        for (integer l = 0; l < W; l = l + 1) begin
            iq_free_found[l] = 1'b0;
            iq_free_index[l] = '0;
            for (integer q = IQ_DEPTH-1; q >= 0; q = q - 1)
                if (!iq_valid[q] && !iq_pick_mask[q]) begin
                    iq_free_found[l] = 1'b1;
                    iq_free_index[l] = QW'(q);
                end
            if (iq_free_found[l]) begin
                iq_pick_mask[iq_free_index[l]] = 1'b1;
                iq_free_count = iq_free_count + 1;
            end
        end
    end

    always_comb begin
        fetch_count = 0;
        for (integer l = 0; l < FW; l = l + 1)
            if (fetch_valid[l]) fetch_count = l + 1;

        dispatch_count = '0;
        used_mem = 0;
        used_fr = 0;
        begin : dispatch_prefix
            logic stopped;
            stopped = 1'b0;
            for (integer l = 0; l < W; l = l + 1) begin
                if (!stopped) begin
                    if (l < fetch_count) begin
                        logic ok;
                        ok = (int'(dispatch_count) < (ROB_DEPTH - int'(rob_count)))
                          && (int'(dispatch_count) < iq_free_count);
                        if (dec_memory[l])
                            ok = ok && (int'(lsq_count) + used_mem < LSQ_DEPTH);
                        if (dec_has_dst[l])
                            ok = ok && (used_fr < free_count);
                        if (ok) begin
                            dispatch_count = WW'(l + 1);
                            if (dec_memory[l]) used_mem = used_mem + 1;
                            if (dec_has_dst[l]) used_fr = used_fr + 1;
                        end else begin
                            stopped = 1'b1;
                        end
                    end else begin
                        stopped = 1'b1;
                    end
                end
            end
        end
        dispatch = (dispatch_count != 0) && !reset && !halted && !flush && !early_pending;
        fetch_consume = dispatch ? FWCW'(dispatch_count) : '0;

        rob_alloc_mask = '0;
        iq_alloc_mask = '0;
        if (dispatch)
            for (integer l = 0; l < W; l = l + 1)
                if (l < dispatch_count) begin
                    rob_alloc_mask[dispatch_rob_lane[l]] = 1'b1;
                    iq_alloc_mask[iq_free_index[l]] = 1'b1;
                end
    end

    // Rename sources see earlier lanes in the same group (intra-group RAW/WAW).
    always_comb begin
        for (integer l = 0; l < W; l = l + 1) begin
            dispatch_src1[l] = '0;
            dispatch_src2[l] = '0;
            pdst[l] = '0;
            old_pdst[l] = '0;
            dep1[l] = 1'b0;
            dep2[l] = 1'b0;
        end
        ren_fr = 0;
        for (integer l = 0; l < W; l = l + 1) begin
            if (l < dispatch_count) begin
                if (dec_has_dst[l]) begin
                    pdst[l] = free_index[ren_fr];
                    ren_fr = ren_fr + 1;
                end
                if (dec_use_rs1[l] && !dec_illegal[l] && !fetch_error_lane[l]) begin
                    dispatch_src1[l] = rat[dec_rs1[l]];
                    for (integer j = 0; j < l; j = j + 1)
                        if (dec_has_dst[j] && dec_rd[j] == dec_rs1[l]) begin
                            dispatch_src1[l] = pdst[j];
                            dep1[l] = 1'b1;
                        end
                end
                if (dec_use_rs2[l] && !dec_illegal[l] && !fetch_error_lane[l]) begin
                    dispatch_src2[l] = rat[dec_rs2[l]];
                    for (integer j = 0; j < l; j = j + 1)
                        if (dec_has_dst[j] && dec_rd[j] == dec_rs2[l]) begin
                            dispatch_src2[l] = pdst[j];
                            dep2[l] = 1'b1;
                        end
                end
                if (dec_has_dst[l]) begin
                    old_pdst[l] = rat[dec_rd[l]];
                    for (integer j = 0; j < l; j = j + 1)
                        if (dec_has_dst[j] && dec_rd[j] == dec_rd[l])
                            old_pdst[l] = pdst[j];
                end
            end
        end
    end

    // IQ payload preparation for each dispatch lane, including older stores in
    // the same rename group.
    always_comb begin
        for (integer l = 0; l < W; l = l + 1) begin
            logic ready1, ready2;
            iq_stores_lane[l] = rob_is_store & ~retiring_store_mask;
            for (integer j = 0; j < l; j = j + 1)
                if (dispatch && j < dispatch_count && dispatch_op[j] == OP_STORE)
                    iq_stores_lane[l][dispatch_rob_lane[j]] = 1'b1;
            ready1 = prf_ready[dispatch_src1[l]];
            ready2 = prf_ready[dispatch_src2[l]];
            for (integer w = 0; w < W; w = w + 1) begin
                if (wb_valid[w] && wb_dst[w] != 0 && wb_dst[w] == dispatch_src1[l])
                    ready1 = 1'b1;
                if (wb_valid[w] && wb_dst[w] != 0 && wb_dst[w] == dispatch_src2[l])
                    ready2 = 1'b1;
            end
            iq_ready1_lane[l] = ready1 && !dep1[l];
            iq_ready2_lane[l] = ready2 && !dep2[l];
        end
    end

    always_comb begin
        mdu_ready_any = 1'b0;
        for (integer q = 0; q < IQ_DEPTH; q = q + 1)
            if (iq_valid[q] && iq_kind[q] == 2'd2 && ready_ok[q])
                mdu_ready_any = 1'b1;
        mdu_ready_any = mdu_ready_any && mdu_req_available;
    end

    // Older-ready selection for each issue port.
    always_comb begin
        selected_mask = '0;
        for (integer p = 0; p < W; p = p + 1) begin
            candidate[p] = '0;
            grant[p] = '0;
            for (integer q = 0; q < IQ_DEPTH; q = q + 1) begin
                logic class_ok;
                if (W == 1)
                    class_ok = 1'b1;
                else if (p == 0)
                    class_ok = iq_kind[q] != 2'd2;
                else if (p == MDU_LANE)
                    class_ok = iq_kind[q] != 2'd1 && iq_kind[q] != 2'd3
                            && (iq_kind[q] == 2'd2 || !mdu_ready_any);
                else
                    class_ok = iq_kind[q] == 2'd0;
                candidate[p][q] = iq_valid[q] && ready_ok[q] && !selected_mask[q] && class_ok;
                if (iq_kind[q] == 2'd1)
                    candidate[p][q] = candidate[p][q] && mem_space
                        && !(|(iq_stores[q] & ~rob_done));
                if (iq_kind[q] == 2'd2)
                    candidate[p][q] = candidate[p][q] && mdu_req_available
                        && !(ex_valid[p] && issue_op[p] == OP_MULDIV);
            end
            for (integer q = 0; q < IQ_DEPTH; q = q + 1) begin
                grant[p][q] = candidate[p][q];
                for (integer k = 0; k < IQ_DEPTH; k = k + 1)
                    if (candidate[p][k] && older(iq_rob[k], iq_rob[q], rob_head))
                        grant[p][q] = 1'b0;
            end
            issue_index[p] = '0;
            select_found[p] = 1'b0;
            for (integer q = 0; q < IQ_DEPTH; q = q + 1)
                if (grant[p][q]) begin
                    issue_index[p] = QW'(q);
                    select_found[p] = 1'b1;
                end
            if (select_found[p]) selected_mask[issue_index[p]] = 1'b1;
            select_fire[p] = select_found[p] && execute_slot_ready[p]
                          && !reset && !halted && !flush;
        end
        select_fire_any = |select_fire;
    end

    always_comb begin
        for (integer q = 0; q < IQ_DEPTH; q = q + 1) begin
            bypass1[q] = 1'b0;
            bypass2[q] = 1'b0;
            bypass_value1[q] = 32'b0;
            bypass_value2[q] = 32'b0;
            for (integer w = 0; w < W; w = w + 1) begin
                if (wb_valid[w] && wb_dst[w] != 0 && wb_dst[w] == iq_src1[q]) begin
                    bypass1[q] = 1'b1;
                    bypass_value1[q] = wb_value[w];
                end
                if (wb_valid[w] && wb_dst[w] != 0 && wb_dst[w] == iq_src2[q]) begin
                    bypass2[q] = 1'b1;
                    bypass_value2[q] = wb_value[w];
                end
            end
            ready_ok[q] = (iq_ready1[q] || bypass1[q])
                       && (iq_ready2[q] || bypass2[q]);
        end
    end

    always_ff @(posedge clock) begin
        for (integer l = 0; l < W; l = l + 1) begin
            if (reset || flush) ex_valid[l] <= 1'b0;
            else if (execute_slot_ready[l]) ex_valid[l] <= select_fire[l];
            issue_stores[l] <= issue_stores[l] & ~retiring_store_mask;
            if (execute_slot_ready[l]) begin
                issue_stores[l] <= iq_stores[issue_index[l]] & ~retiring_store_mask;
                issue_rob[l] <= iq_rob[issue_index[l]];
                issue_op[l] <= rob_op[iq_rob[issue_index[l]]];
                issue_dst[l] <= rob_dst[iq_rob[issue_index[l]]];
                issue_funct3[l] <= rob_funct3[iq_rob[issue_index[l]]];
                issue_initial_fault[l] <= rob_fault[iq_rob[issue_index[l]]];
                if (bypass1[issue_index[l]])
                    issue_a[l] <= bypass_value1[issue_index[l]];
                else
                    issue_a[l] <= prf[iq_src1[issue_index[l]]];
                if (bypass2[issue_index[l]])
                    issue_b[l] <= bypass_value2[issue_index[l]];
                else
                    issue_b[l] <= prf[iq_src2[issue_index[l]]];
                issue_pc[l] <= rob_pc[iq_rob[issue_index[l]]];
                issue_imm[l] <= rob_imm[iq_rob[issue_index[l]]];
                issue_use_imm[l] <= rob_use_imm[iq_rob[issue_index[l]]];
                issue_predicted[l] <= rob_predicted[iq_rob[issue_index[l]]];
            end
        end
    end

    always_comb begin
        for (integer l = 0; l < W; l = l + 1) begin
            alu_lhs[l] = (issue_op[l] == OP_AUIPC) ? issue_pc[l] : issue_a[l];
            alu_rhs[l] = issue_use_imm[l] ? issue_imm[l] : issue_b[l];
            issue_address[l] = issue_a[l] + issue_imm[l];
            issue_store_data[l] = issue_b[l] << {issue_address[l][1:0], 3'b000};
            case (issue_funct3[l][1:0])
                2'b00: issue_store_strb[l] = 4'b0001 << issue_address[l][1:0];
                2'b01: issue_store_strb[l] = 4'b0011 << issue_address[l][1:0];
                default: issue_store_strb[l] = 4'b1111;
            endcase
            issue_misaligned[l] = (issue_funct3[l][1:0] == 2'b01 && issue_address[l][0])
                               || (issue_funct3[l][1:0] == 2'b10 && issue_address[l][1:0] != 0);
            case (issue_funct3[l])
                3'b000: issue_branch_taken[l] = issue_a[l] == issue_b[l];
                3'b001: issue_branch_taken[l] = issue_a[l] != issue_b[l];
                3'b100: issue_branch_taken[l] = $signed(issue_a[l]) < $signed(issue_b[l]);
                3'b101: issue_branch_taken[l] = $signed(issue_a[l]) >= $signed(issue_b[l]);
                3'b110: issue_branch_taken[l] = issue_a[l] < issue_b[l];
                3'b111: issue_branch_taken[l] = issue_a[l] >= issue_b[l];
                default: issue_branch_taken[l] = 1'b0;
            endcase
            issue_target[l] = issue_pc[l] + 32'd4;
            if (issue_op[l] == OP_JAL || (issue_op[l] == OP_BRANCH && issue_branch_taken[l]))
                issue_target[l] = issue_pc[l] + issue_imm[l];
            if (issue_op[l] == OP_JALR)
                issue_target[l] = (issue_a[l] + issue_imm[l]) & 32'hffff_fffe;
            issue_branch_dest[l] = (issue_op[l] == OP_JALR)
                                 ? (issue_a[l] + issue_imm[l]) & 32'hffff_fffe
                                 : issue_pc[l] + issue_imm[l];
            issue_redirect[l] = issue_target[l] != issue_predicted[l];
            issue_value[l] = (issue_op[l] == OP_JAL || issue_op[l] == OP_JALR)
                           ? issue_pc[l] + 32'd4 : alu_result[l];
            issue_fault[l] = issue_initial_fault[l];
            if (issue_fault[l] == FAULT_NONE) begin
                if ((issue_op[l] == OP_LOAD || issue_op[l] == OP_STORE)
                    && issue_misaligned[l])
                    issue_fault[l] = FAULT_ALIGN;
                if ((issue_op[l] == OP_JAL || issue_op[l] == OP_JALR
                     || issue_op[l] == OP_BRANCH) && issue_target[l][1:0] != 0)
                    issue_fault[l] = FAULT_ALIGN;
            end
            issue_simple[l] = (issue_op[l] != OP_LOAD && issue_op[l] != OP_STORE
                            && issue_op[l] != OP_MULDIV)
                           || issue_initial_fault[l] != FAULT_NONE
                           || ((issue_op[l] == OP_LOAD || issue_op[l] == OP_STORE)
                               && issue_misaligned[l]);
        end
    end

    always_comb begin
        completion_count = (load_completion ? 1 : 0) + (mdu_result_pending ? 1 : 0);
        used_wb = completion_count;
        for (integer l = 0; l < W; l = l + 1) begin
            if (ex_valid[l] && issue_simple[l]) begin
                wb_avail_simple[l] = used_wb < W;
                if (used_wb < W) used_wb = used_wb + 1;
            end else begin
                wb_avail_simple[l] = 1'b1;
            end
        end

        for (integer l = 0; l < W; l = l + 1) begin
            execute_resources_ready[l] = 1'b1;
            if (issue_simple[l])
                execute_resources_ready[l] = wb_avail_simple[l];
            else if (issue_op[l] == OP_LOAD)
                execute_resources_ready[l] = mem_space
                    && (issue_address[l][31:28] == 0 || !(|issue_stores[l]));
            else if (issue_op[l] == OP_MULDIV)
                execute_resources_ready[l] = mdu_req_available;
            execute_slot_ready[l] = !ex_valid[l] || execute_resources_ready[l];
            issue_valid[l] = ex_valid[l] && execute_resources_ready[l]
                          && !reset && !halted && !flush;
        end
        mdu_req_valid = issue_valid[MDU_LANE] && issue_op[MDU_LANE] == OP_MULDIV
                     && issue_fault[MDU_LANE] == FAULT_NONE;
    end

    assign load_available = ex_valid[0] && execute_resources_ready[0]
                         && issue_op[0] == OP_LOAD && issue_fault[0] == FAULT_NONE;
    assign load_enqueue = load_available && !reset && !halted && !flush;
    assign mem_space = mq_count < MCW'(MEM_QUEUE_DEPTH);
    assign mem_enqueue = load_enqueue || store_start;

    // A load may overtake older stores only when their addresses and data are
    // known. Only lane 0 executes memory operations.
    always_comb begin
        forward_data = 0;
        forward_mask = 0;
        for (integer b = 0; b < 4; b = b + 1) begin
            forward_match[b] = '0;
            forward_grant[b] = '0;
            for (integer r = 0; r < ROB_DEPTH; r = r + 1)
                forward_match[b][r] = issue_stores[0][r] && rob_valid[r] && rob_done[r]
                    && rob_fault[r] == FAULT_NONE && rob_strb[r][b]
                    && rob_addr[r] == {issue_address[0][31:2], 2'b0};
            for (integer r = 0; r < ROB_DEPTH; r = r + 1) begin
                forward_grant[b][r] = forward_match[b][r];
                for (integer k = 0; k < ROB_DEPTH; k = k + 1)
                    if (forward_match[b][k] && older(RW'(r), RW'(k), rob_head))
                        forward_grant[b][r] = 1'b0;
                forward_data[b*8 +: 8] = forward_data[b*8 +: 8]
                    | (rob_data[r][b*8 +: 8] & {8{forward_grant[b][r]}});
            end
            forward_mask[b] = |forward_match[b];
        end
    end

    always_comb begin
        d_req_valid = !reset && mq_unsent != 0
            && (mq_addr[mq_send][31:28] == 0 || (mq_count == mq_unsent && !halted));
        d_req_write = mq_write[mq_send];
        d_req_addr = mq_addr[mq_send];
        d_req_wdata = mq_data[mq_send];
        d_req_wstrb = mq_strb[mq_send];
        d_rsp_ready = !reset && mem_busy && mem_sent;
        mem_response = d_rsp_valid && d_rsp_ready;
        load_completion = mem_response && !mem_write && !mem_killed && !flush;

        load_merged = d_rsp_data;
        for (integer b = 0; b < 4; b = b + 1)
            if (mq_mask[mq_head][b]) load_merged[b*8 +: 8] = mq_forward[mq_head][b*8 +: 8];
        load_shifted = load_merged >> {mq_offset[mq_head], 3'b000};
        case (mq_funct3[mq_head])
            3'b000: load_value = {{24{load_shifted[7]}}, load_shifted[7:0]};
            3'b001: load_value = {{16{load_shifted[15]}}, load_shifted[15:0]};
            3'b010: load_value = load_shifted;
            3'b100: load_value = {24'b0, load_shifted[7:0]};
            3'b101: load_value = {16'b0, load_shifted[15:0]};
            default: load_value = 32'b0;
        endcase
        mdu_result_ready = !reset && !halted && !flush
                        && (!load_completion || W > 1);
    end

    // Commit prefix: stop at the first incomplete/faulting lane, after the
    // first redirect, or when a second new Store cannot enter the queue.
    always_comb begin
        commit_lane = '0;
        store_start_lane = '0;
        commit_count = '0;
        commit_mem_count = '0;
        retiring_store_mask = '0;
        rob_retire_mask = '0;
        store_start = 1'b0;
        store_start_rob = '0;
        store_start_addr = 32'b0;
        store_start_data = 32'b0;
        store_start_strb = 4'b0;
        store_start_funct3 = 3'b0;
        store_start_bufferable = 1'b0;
        begin : commit_prefix
            logic prefix_ok;
            logic store_used;
            prefix_ok = !reset && !halted && !flush;
            store_used = 1'b0;
            for (integer l = 0; l < W; l = l + 1) begin
                if (prefix_ok && lane_valid[l] && lane_done[l]
                    && lane_fault[l] == FAULT_NONE) begin
                    logic can_commit;
                    can_commit = 1'b0;
                    if (!lane_is_store[l]) begin
                        can_commit = 1'b1;
                    end else if (lane_store_done[l]) begin
                        can_commit = 1'b1;
                    end else if (lane_bufferable[l]) begin
                        if (lane_store_sent[l]) can_commit = 1'b1;
                        else if (!store_used && mem_space && !load_enqueue) begin
                            store_start_lane[l] = 1'b1;
                            store_used = 1'b1;
                            can_commit = 1'b1;
                        end
                    end else begin
                        if (!lane_store_sent[l] && !store_used && mem_space && !load_enqueue) begin
                            store_start_lane[l] = 1'b1;
                            store_used = 1'b1;
                        end
                        can_commit = 1'b0;
                    end
                    if (can_commit) begin
                        commit_lane[l] = 1'b1;
                        commit_count = commit_count + 1'b1;
                        if (lane_is_load[l] || lane_is_store[l])
                            commit_mem_count = commit_mem_count + 1'b1;
                        if (lane_is_store[l]) retiring_store_mask[head_rob_lane[l]] = 1'b1;
                        rob_retire_mask[head_rob_lane[l]] = 1'b1;
                        if (lane_redirect[l]) prefix_ok = 1'b0;
                    end else begin
                        prefix_ok = 1'b0;
                    end
                end else begin
                    prefix_ok = 1'b0;
                end
            end
        end
        store_start = |store_start_lane;
        for (integer l = 0; l < W; l = l + 1)
            if (store_start_lane[l]) begin
                store_start_rob = head_rob_lane[l];
                store_start_addr = {lane_addr[l][31:2], 2'b0};
                store_start_data = lane_data[l];
                store_start_strb = lane_strb[l];
                store_start_funct3 = lane_funct3[l];
                store_start_bufferable = lane_bufferable[l];
            end
        commit_fire = commit_count != 0;
    end

    // Writeback arbitration: Load and MDU completions take ports first, then
    // simple ALU/branch lanes in age order. A simple lane that cannot obtain a
    // port holds its registered operands and retries.
    always_comb begin
        for (integer p = 0; p < W; p = p + 1) begin
            wb_valid[p] = 1'b0;
            wb_rob[p] = '0;
            wb_dst[p] = '0;
            wb_value[p] = 32'b0;
            wb_fault[p] = FAULT_NONE;
        end
        wb_slot = 0;
        if (!reset && !halted && !flush) begin
            if (load_completion) begin
                wb_valid[wb_slot] = 1'b1;
                wb_rob[wb_slot] = mem_rob;
                wb_dst[wb_slot] = mem_dst;
                wb_value[wb_slot] = load_value;
                wb_fault[wb_slot] = d_rsp_error ? FAULT_LOAD : FAULT_NONE;
                wb_slot = wb_slot + 1;
            end
            if (mdu_result_pending && mdu_result_ready) begin
                wb_valid[wb_slot] = 1'b1;
                wb_rob[wb_slot] = mdu_rob;
                wb_dst[wb_slot] = mdu_dst;
                wb_value[wb_slot] = mdu_result;
                wb_fault[wb_slot] = FAULT_NONE;
                wb_slot = wb_slot + 1;
            end
            for (integer l = 0; l < W; l = l + 1)
                if (ex_valid[l] && issue_simple[l] && execute_resources_ready[l]) begin
                    wb_valid[wb_slot] = 1'b1;
                    wb_rob[wb_slot] = issue_rob[l];
                    wb_dst[wb_slot] = issue_dst[l];
                    wb_value[wb_slot] = issue_value[l];
                    wb_fault[wb_slot] = issue_fault[l];
                    wb_slot = wb_slot + 1;
                end
        end
    end

    muldiv_unit mdu (
        .clock(clock), .reset(reset), .flush(flush),
        .req_valid(mdu_req_valid), .req_ready(),
        .req_available(mdu_req_available), .result_pending(mdu_result_pending),
        .operation(issue_funct3[MDU_LANE]),
        .operand_a(issue_a[MDU_LANE]), .operand_b(issue_b[MDU_LANE]),
        .result_valid(), .result_ready(mdu_result_ready), .result(mdu_result)
    );

    // Committed control-flow updates are queued so every branch in a wide
    // commit group is trained, even though the predictor has one update port.
    always_comb begin
        uq_branch_count = 0;
        for (integer l = 0; l < W; l = l + 1)
            if (commit_lane[l] && (lane_op[l] == OP_BRANCH
                || lane_op[l] == OP_JAL || lane_op[l] == OP_JALR)) begin
                if (uq_branch_count < W) begin
                    uq_push_pc[uq_branch_count] = lane_pc[l];
                    uq_push_insn[uq_branch_count] = lane_insn[l];
                    uq_push_target[uq_branch_count] = lane_branch_dest[l];
                    uq_push_conditional[uq_branch_count] = lane_op[l] == OP_BRANCH;
                    uq_push_taken[uq_branch_count] = lane_taken[l];
                end
                uq_branch_count = uq_branch_count + 1;
            end
        uq_free_space = UQ_DEPTH - int'(uq_count) + (uq_pop ? 1 : 0);
        uq_push_slots = WW'(uq_branch_count);
        if (int'(uq_push_slots) > uq_free_space)
            uq_push_slots = WW'(uq_free_space);
    end

    assign uq_pop = !reset && uq_count != 0;
    assign update_valid = uq_pop;
    assign update_pc = uq_pc[uq_head];
    assign update_insn = uq_insn[uq_head];
    assign update_target = uq_target[uq_head];
    assign update_conditional = uq_conditional[uq_head];
    assign update_taken = uq_taken[uq_head];

    always_ff @(posedge clock) begin
        if (reset) begin
            uq_valid <= '0;
            uq_head <= '0;
            uq_tail <= '0;
            uq_count <= '0;
        end else begin
            if (uq_pop) begin
                uq_valid[uq_head] <= 1'b0;
                uq_head <= next_uq(uq_head);
            end
            for (integer k = 0; k < W; k = k + 1)
                if (k < uq_push_slots) begin
                    uq_valid[advance_uq(uq_tail, WW'(k))] <= 1'b1;
                    uq_pc[advance_uq(uq_tail, WW'(k))] <= uq_push_pc[k];
                    uq_insn[advance_uq(uq_tail, WW'(k))] <= uq_push_insn[k];
                    uq_target[advance_uq(uq_tail, WW'(k))] <= uq_push_target[k];
                    uq_conditional[advance_uq(uq_tail, WW'(k))] <= uq_push_conditional[k];
                    uq_taken[advance_uq(uq_tail, WW'(k))] <= uq_push_taken[k];
                end
            if (uq_push_slots != 0)
                uq_tail <= advance_uq(uq_tail, uq_push_slots);
            uq_count <= uq_count + UCW'(uq_push_slots) - UCW'(uq_pop ? 1 : 0);
        end
    end

    // Pick the oldest redirecting lane for early frontend recovery.
    always_comb begin
        early_head_redirect = rob_count != 0 && lane_done[0]
                           && lane_fault[0] == FAULT_NONE && lane_redirect[0];
        early_detect = 1'b0;
        early_sel_rob = '0;
        early_sel_target = 32'b0;
        for (integer l = 0; l < W; l = l + 1)
            if (EARLY_FETCH != 0 && issue_valid[l] && issue_simple[l]
                && issue_fault[l] == FAULT_NONE && issue_redirect[l]
                && !early_head_redirect
                && (!early_pending || older(issue_rob[l], early_rob, rob_head))) begin
                if (!early_detect || older(issue_rob[l], early_sel_rob, rob_head)) begin
                    early_detect = 1'b1;
                    early_sel_rob = issue_rob[l];
                    early_sel_target = issue_target[l];
                end
            end
    end

    // All wide metadata banks use per-entry enables.
    generate
        for (genvar a = 0; a < 32; a = a + 1) begin : maps
            always_ff @(posedge clock) begin
                if (reset) begin
                    rat[a] <= PW'(a);
                    rrat[a] <= PW'(a);
                end else begin
                    if (flush) begin
                        rat[a] <= rrat[a];
                    end else if (dispatch) begin
                        for (integer l = 0; l < W; l = l + 1)
                            if (l < dispatch_count && dec_has_dst[l] && dec_rd[l] == 5'(a))
                                rat[a] <= pdst[l];
                    end
                    if (commit_fire)
                        for (integer l = 0; l < W; l = l + 1)
                            if (commit_lane[l] && lane_rd[l] == 5'(a) && lane_rd[l] != 0)
                                rrat[a] <= lane_dst[l];
                end
            end
        end

        for (genvar p = 0; p < PRF_SIZE; p = p + 1) begin : physical_registers
            always_ff @(posedge clock) begin
                if (reset) prf[p] <= 32'b0;
                else
                    for (integer w = 0; w < W; w = w + 1)
                        if (wb_valid[w] && wb_dst[w] == PW'(p) && p != 0)
                            prf[p] <= wb_value[w];

                if (reset) begin
                    committed_regs[p] <= p < 32;
                    free_regs[p] <= p >= 32;
                    prf_ready[p] <= 1'b1;
                end else begin
                    for (integer l = 0; l < W; l = l + 1)
                        if (commit_lane[l] && lane_rd[l] != 0) begin
                            if (lane_old[l] == PW'(p)) committed_regs[p] <= 1'b0;
                            if (lane_dst[l] == PW'(p)) committed_regs[p] <= 1'b1;
                        end
                    if (flush) begin
                        free_regs[p] <= !committed_regs[p];
                        prf_ready[p] <= 1'b1;
                    end else begin
                        for (integer l = 0; l < W; l = l + 1)
                            if (commit_lane[l] && lane_rd[l] != 0) begin
                                if (lane_old[l] == PW'(p)) free_regs[p] <= 1'b1;
                                if (lane_dst[l] == PW'(p)) begin
                                    free_regs[p] <= 1'b0;
                                    prf_ready[p] <= 1'b1;
                                end
                            end
                        if (dispatch)
                            for (integer l = 0; l < W; l = l + 1)
                                if (l < dispatch_count && dec_has_dst[l] && pdst[l] == PW'(p)) begin
                                    free_regs[p] <= 1'b0;
                                    prf_ready[p] <= 1'b0;
                                end
                        for (integer w = 0; w < W; w = w + 1)
                            if (wb_valid[w] && wb_dst[w] == PW'(p) && p != 0)
                                prf_ready[p] <= 1'b1;
                    end
                end
            end
        end

        for (genvar r = 0; r < ROB_DEPTH; r = r + 1) begin : reorder_entries
            wire allocate = dispatch && rob_alloc_mask[r];
            wire retire = commit_fire && rob_retire_mask[r];
            always_ff @(posedge clock) begin
                if (reset || flush) begin
                    rob_valid[r] <= 1'b0;
                    rob_done[r] <= 1'b0;
                    rob_redirect[r] <= 1'b0;
                    rob_store_done[r] <= 1'b0;
                    rob_store_sent[r] <= 1'b0;
                    rob_is_store[r] <= 1'b0;
                    rob_is_load[r] <= 1'b0;
                end else begin
                    if (retire) begin
                        rob_valid[r] <= 1'b0;
                        rob_done[r] <= 1'b0;
                        rob_is_store[r] <= 1'b0;
                        rob_is_load[r] <= 1'b0;
                    end
                    if (allocate) begin
                        rob_valid[r] <= 1'b1;
                        rob_done[r] <= 1'b0;
                        rob_redirect[r] <= 1'b0;
                        rob_store_done[r] <= 1'b0;
                        rob_store_sent[r] <= 1'b0;
                    end
                    for (integer l = 0; l < W; l = l + 1) begin
                        if (issue_valid[l] && issue_rob[l] == RW'(r)) begin
                            if (issue_op[l] == OP_STORE && issue_fault[l] == FAULT_NONE)
                                rob_done[r] <= 1'b1;
                            if (issue_simple[l]) begin
                                rob_redirect[r] <= issue_redirect[l]
                                    && issue_fault[l] == FAULT_NONE;
                                rob_target[r] <= issue_target[l];
                                rob_branch_dest[r] <= issue_branch_dest[l];
                                rob_taken[r] <= issue_op[l] != OP_BRANCH || issue_branch_taken[l];
                            end
                            if (issue_op[l] == OP_STORE && issue_fault[l] == FAULT_NONE) begin
                                rob_addr[r] <= {issue_address[l][31:2], 2'b0};
                                rob_data[r] <= issue_store_data[l];
                                rob_strb[r] <= issue_store_strb[l];
                            end
                        end
                    end
                    for (integer w = 0; w < W; w = w + 1)
                        if (wb_valid[w] && wb_rob[w] == RW'(r)) begin
                            rob_done[r] <= 1'b1;
                            rob_fault[r] <= wb_fault[w];
                        end
                    if (store_start && store_start_rob == RW'(r))
                        rob_store_sent[r] <= 1'b1;
                    if (mem_response && mem_write && !mq_committed[mq_head]
                        && !mem_killed && mem_rob == RW'(r))
                        rob_store_done[r] <= 1'b1;
                end
                if (allocate) begin
                    for (integer l = 0; l < W; l = l + 1)
                        if (dispatch && l < dispatch_count && dispatch_rob_lane[l] == RW'(r)) begin
                            rob_pc[r] <= fetch_pc[l*32 +: 32];
                            rob_insn[r] <= fetch_insn[l*32 +: 32];
                            rob_imm[r] <= dec_imm[l];
                            rob_op[r] <= dispatch_op[l];
                            rob_is_store[r] <= dispatch_op[l] == OP_STORE;
                            rob_is_load[r] <= dispatch_op[l] == OP_LOAD;
                            rob_funct3[r] <= dec_funct3[l];
                            rob_use_imm[r] <= dec_use_imm[l];
                            rob_predicted[r] <= fetch_predicted[l*32 +: 32];
                            rob_rd[r] <= dec_has_dst[l] ? dec_rd[l] : 5'b0;
                            rob_dst[r] <= dec_has_dst[l] ? pdst[l] : '0;
                            rob_old[r] <= dec_has_dst[l] ? old_pdst[l] : '0;
                            rob_fault[r] <= fetch_error_lane[l] ? FAULT_FETCH
                                          : dec_illegal[l] ? FAULT_ILLEGAL : FAULT_NONE;
                        end
                end
            end
        end

        for (genvar q = 0; q < IQ_DEPTH; q = q + 1) begin : issue_entries
            wire allocate = dispatch && iq_alloc_mask[q];
            always_ff @(posedge clock) begin
                if (reset || flush) iq_valid[q] <= 1'b0;
                else begin
                    if (select_fire_any)
                        for (integer p = 0; p < W; p = p + 1)
                            if (select_fire[p] && issue_index[p] == QW'(q))
                                iq_valid[q] <= 1'b0;
                    if (allocate) iq_valid[q] <= 1'b1;
                end
                iq_stores[q] <= iq_stores[q] & ~retiring_store_mask;
                for (integer w = 0; w < W; w = w + 1) begin
                    if (wb_valid[w] && wb_dst[w] != 0 && wb_dst[w] == iq_src1[q])
                        iq_ready1[q] <= 1'b1;
                    if (wb_valid[w] && wb_dst[w] != 0 && wb_dst[w] == iq_src2[q])
                        iq_ready2[q] <= 1'b1;
                end
                if (allocate) begin
                    for (integer l = 0; l < W; l = l + 1)
                        if (dispatch && l < dispatch_count && iq_free_index[l] == QW'(q)) begin
                            iq_rob[q] <= dispatch_rob_lane[l];
                            iq_src1[q] <= dispatch_src1[l];
                            iq_src2[q] <= dispatch_src2[l];
                            iq_ready1[q] <= iq_ready1_lane[l];
                            iq_ready2[q] <= iq_ready2_lane[l];
                            iq_kind[q] <= dispatch_op[l] == OP_LOAD ? 2'd1
                                       : dispatch_op[l] == OP_MULDIV ? 2'd2
                                       : dispatch_op[l] == OP_STORE ? 2'd3 : 2'd0;
                            iq_stores[q] <= iq_stores_lane[l];
                        end
                end
            end
        end
    endgenerate

    always_ff @(posedge clock) begin
        if (reset) begin
            rob_head <= '0;
            head_onehot <= {{(ROB_DEPTH-1){1'b0}}, 1'b1};
            rob_tail <= '0;
            rob_count <= '0;
            lsq_count <= '0;
            halted <= 1'b0;
            recovery_pending <= 1'b0;
            recovery_pc <= 32'b0;
            early_pending <= 0;
            early_pulse <= 0;
            early_rob <= 0;
            early_target <= 0;
            recovery_prepared <= 0;
            mdu_rob <= '0;
            mdu_dst <= '0;
        end else begin
            early_pulse <= 0;
            if (early_detect) begin
                early_pending <= 1;
                early_pulse <= 1;
                early_rob <= early_sel_rob;
                early_target <= early_sel_target;
            end
            if (mem_response && mem_write && mq_committed[mq_head] && d_rsp_error)
                halted <= 1'b1;
            if (flush) begin
                rob_head <= '0;
                head_onehot <= {{(ROB_DEPTH-1){1'b0}}, 1'b1};
                rob_tail <= '0;
                rob_count <= '0;
                lsq_count <= '0;
                recovery_pending <= 1'b0;
                recovery_prepared <= 0;
                early_pending <= 0;
                early_pulse <= 0;
            end else if (!halted) begin
                if (!flush && rob_count != 0 && lane_done[0] && lane_fault[0] != FAULT_NONE)
                    halted <= 1'b1;
                rob_count <= rob_count + CW'(dispatch_count) - CW'(commit_count);
                lsq_count <= lsq_count + LW'(dispatch_mem_count) - LW'(commit_mem_count);
                if (commit_fire) begin
                    rob_head <= advance_rob(rob_head, commit_count);
                    head_onehot <= advance_head(head_onehot, commit_count);
                    for (integer l = 0; l < W; l = l + 1)
                        if (commit_lane[l] && lane_redirect[l]) begin
                            recovery_pending <= 1'b1;
                            recovery_pc <= lane_target[l];
                            recovery_prepared <= early_pending && early_rob == head_rob_lane[l];
                        end
                end
                if (dispatch) rob_tail <= dispatch_rob_next;
                if (mdu_req_valid) begin
                    mdu_rob <= issue_rob[MDU_LANE];
                    mdu_dst <= issue_dst[MDU_LANE];
                end
            end
        end
    end

    always_comb begin
        dispatch_mem_count = '0;
        for (integer l = 0; l < W; l = l + 1)
            if (dispatch && l < dispatch_count && dec_memory[l])
                dispatch_mem_count = dispatch_mem_count + 1'b1;
    end

    function automatic [MW-1:0] next_rob_mem(input [MW-1:0] index);
        next_rob_mem = index == MW'(MEM_QUEUE_DEPTH-1) ? '0 : index + 1'b1;
    endfunction

    always_ff @(posedge clock) begin
        if (reset) begin
            mq_head <= 0;
            mq_send <= 0;
            mq_tail <= 0;
            mq_count <= 0;
            mq_unsent <= 0;
        end else begin
            if (mem_enqueue) mq_tail <= next_rob_mem(mq_tail);
            if (d_req_valid && d_req_ready) mq_send <= next_rob_mem(mq_send);
            if (mem_response) mq_head <= next_rob_mem(mq_head);
            case ({mem_enqueue, mem_response})
                2'b10: mq_count <= mq_count + 1'b1;
                2'b01: mq_count <= mq_count - 1'b1;
                default: ;
            endcase
            case ({mem_enqueue, d_req_valid && d_req_ready})
                2'b10: mq_unsent <= mq_unsent + 1'b1;
                2'b01: mq_unsent <= mq_unsent - 1'b1;
                default: ;
            endcase
        end
    end

    generate
        for (genvar m = 0; m < MEM_QUEUE_DEPTH; m = m + 1) begin : memory_descriptors
            always_ff @(posedge clock) begin
                if (reset) begin
                    mq_valid[m] <= 0;
                    mq_killed[m] <= 0;
                end else begin
                    if (mem_response && mq_head == MW'(m)) mq_valid[m] <= 0;
                    if (flush && mq_valid[m] && !mq_committed[m]) mq_killed[m] <= 1;
                    if (mem_enqueue && mq_tail == MW'(m)) begin
                        mq_valid[m] <= 1;
                        mq_killed[m] <= 0;
                    end
                end
                if (mem_space && mq_tail == MW'(m)) begin
                    mq_write[m] <= !load_available;
                    mq_committed[m] <= !load_available && store_start_bufferable;
                    mq_addr[m] <= !load_available ? store_start_addr
                                                 : {issue_address[0][31:2], 2'b0};
                    mq_data[m] <= !load_available ? store_start_data : 32'b0;
                    mq_strb[m] <= !load_available ? store_start_strb : 4'b0;
                    mq_rob[m] <= !load_available ? store_start_rob : issue_rob[0];
                    mq_dst[m] <= !load_available ? '0 : issue_dst[0];
                    mq_offset[m] <= !load_available ? store_start_addr[1:0]
                                                    : issue_address[0][1:0];
                    mq_funct3[m] <= !load_available ? store_start_funct3 : issue_funct3[0];
                    mq_forward[m] <= forward_data;
                    mq_mask[m] <= !load_available ? 4'b0 : forward_mask;
                end
            end
        end
    endgenerate

`ifndef SYNTHESIS
    // Debug-only identities never affect architectural execution or synthesis.
    logic [63:0] trace_cycle, trace_next_id, trace_retired;
    logic [63:0] trace_mq_id [0:MEM_QUEUE_DEPTH-1];
    logic [31:0] trace_mq_pc [0:MEM_QUEUE_DEPTH-1], trace_mq_insn [0:MEM_QUEUE_DEPTH-1];
    logic [63:0] trace_recovery_id;
    logic [31:0] trace_recovery_pc;
    logic [63:0] trace_id [0:ROB_DEPTH-1];
    integer trace_event_count, trace_lane;
    initial begin
        if (ROB_DEPTH < W || PRF_SIZE < 33 || IQ_DEPTH < 1 || LSQ_DEPTH < 1
            || LSQ_DEPTH > ROB_DEPTH || MEM_QUEUE_DEPTH < 1
            || (ISSUE_WIDTH != 1 && ISSUE_WIDTH != 2 && ISSUE_WIDTH != 4)
            || (FETCH_WIDTH != 1 && FETCH_WIDTH != 2 && FETCH_WIDTH != 4))
            $fatal(1, "Unsupported core parameters");
    end
    always @(posedge clock) begin
        if (reset) begin
            trace_cycle <= 0;
            trace_next_id <= 0;
            trace_retired <= 0;
            trace_recovery_id <= 0;
            trace_recovery_pc <= 0;
            for (integer t = 0; t < ROB_DEPTH; t = t + 1) trace_id[t] <= 0;
        end else begin
            trace_cycle <= trace_cycle + 1;
            if (dispatch) begin
                for (integer l = 0; l < W; l = l + 1)
                    if (l < dispatch_count) begin
                        trace_id[dispatch_rob_lane[l]] <= trace_next_id + 64'(l);
                        if (TRACE != 0)
                            $display("CPU_TRACE DISPATCH id=%0d cycle=%0d pc=%08x insn=%08x rd=%0d pdst=%0d",
                                     trace_next_id + 64'(l), trace_cycle,
                                     fetch_pc[l*32 +: 32], fetch_insn[l*32 +: 32],
                                     dec_has_dst[l] ? dec_rd[l] : 5'b0,
                                     dec_has_dst[l] ? pdst[l] : '0);
                    end
                trace_next_id <= trace_next_id + 64'(dispatch_count);
            end
            for (integer l = 0; l < W; l = l + 1) begin
                if (TRACE != 0 && issue_valid[l])
                    $display("CPU_TRACE ISSUE id=%0d cycle=%0d pc=%08x insn=%08x",
                             trace_id[issue_rob[l]], trace_cycle,
                             rob_pc[issue_rob[l]], rob_insn[issue_rob[l]]);
                if (TRACE != 0 && early_detect && l == 0)
                    $display("CPU_TRACE EARLY_FETCH id=%0d cycle=%0d pc=%08x target=%08x prev_id=%0d override=%0d",
                             trace_id[early_sel_rob], trace_cycle, rob_pc[early_sel_rob],
                             early_sel_target,
                             early_pending ? trace_id[early_rob] : 64'b0, early_pending);
            end
            for (integer w = 0; w < W; w = w + 1)
                if (TRACE != 0 && wb_valid[w])
                    $display("CPU_TRACE COMPLETE id=%0d cycle=%0d pc=%08x insn=%08x",
                             trace_id[wb_rob[w]], trace_cycle,
                             rob_pc[wb_rob[w]], rob_insn[wb_rob[w]]);
            if (TRACE != 0 && d_req_valid && d_req_ready)
                $display("CPU_TRACE MEM_REQUEST id=%0d cycle=%0d pc=%08x write=%0d addr=%08x killed=%0d",
                         trace_mq_id[mq_send], trace_cycle, trace_mq_pc[mq_send],
                         d_req_write, d_req_addr, mq_killed[mq_send]);
            if (TRACE != 0 && mem_response)
                $display("CPU_TRACE MEM_RESPONSE id=%0d cycle=%0d pc=%08x write=%0d killed=%0d",
                         trace_mq_id[mq_head], trace_cycle, trace_mq_pc[mq_head],
                         mem_write, mem_killed || (flush && !mq_committed[mq_head]));
            if (mem_enqueue) begin
                trace_mq_id[mq_tail] <= trace_id[store_start ? store_start_rob : issue_rob[0]];
                trace_mq_pc[mq_tail] <= rob_pc[store_start ? store_start_rob : issue_rob[0]];
                trace_mq_insn[mq_tail] <= rob_insn[store_start ? store_start_rob : issue_rob[0]];
                if (TRACE != 0 && load_enqueue)
                    $display("CPU_TRACE LOAD_QUEUE id=%0d cycle=%0d pc=%08x mask=%01x depth=%0d",
                             trace_id[issue_rob[0]], trace_cycle, issue_pc[0],
                             forward_mask, mq_count);
            end
            if (commit_fire && |lane_redirect)
                for (integer l = 0; l < W; l = l + 1)
                    if (commit_lane[l] && lane_redirect[l]) begin
                        trace_recovery_id <= trace_id[head_rob_lane[l]];
                        trace_recovery_pc <= lane_pc[l];
                    end
            if (TRACE != 0 && flush)
                $display("CPU_TRACE FLUSH id=%0d cycle=%0d pc=%08x target=%08x load_pending=%0d prepared=%0d",
                         trace_recovery_id, trace_cycle, trace_recovery_pc, recovery_pc,
                         mq_count != 0 && !(mq_count == 1 && mem_response), recovery_prepared);
            if (TRACE != 0 && mem_response && !mem_write && (mem_killed || flush))
                $display("CPU_TRACE DROP_LOAD id=%0d cycle=%0d pc=%08x",
                         trace_mq_id[mq_head], trace_cycle, trace_mq_pc[mq_head]);

            trace_event_count = 0;
            for (trace_lane = 0; trace_lane < W; trace_lane = trace_lane + 1)
                if (commit_lane[trace_lane]
                    && (!lane_is_store[trace_lane] || lane_bufferable[trace_lane])) begin
                    if (TRACE != 0)
                        $display("CPU_TRACE COMMIT seq=%0d id=%0d cycle=%0d pc=%08x insn=%08x rd=%0d value=%08x store=%0d addr=%08x data=%08x strb=%01x",
                                 trace_retired + 64'(trace_event_count),
                                 trace_id[head_rob_lane[trace_lane]], trace_cycle,
                                 lane_pc[trace_lane], lane_insn[trace_lane],
                                 lane_rd[trace_lane],
                                 lane_rd[trace_lane] == 0 ? 32'b0 : prf[lane_dst[trace_lane]],
                                 lane_is_store[trace_lane], lane_addr[trace_lane],
                                 lane_data[trace_lane], lane_strb[trace_lane]);
                    trace_event_count = trace_event_count + 1;
                end
            if (TRACE != 0 && d_req_valid && d_req_ready && d_req_write
                && !mq_committed[mq_send]) begin
                $display("CPU_TRACE COMMIT seq=%0d id=%0d cycle=%0d pc=%08x insn=%08x rd=0 value=00000000 store=1 addr=%08x data=%08x strb=%01x",
                         trace_retired + 64'(trace_event_count),
                         trace_mq_id[mq_send], trace_cycle,
                         trace_mq_pc[mq_send], trace_mq_insn[mq_send],
                         d_req_addr, d_req_wdata, d_req_wstrb);
                trace_event_count = trace_event_count + 1;
            end
            trace_retired <= trace_retired + 64'(trace_event_count);

            if (!halted) begin
                assert (head_onehot == ({{(ROB_DEPTH-1){1'b0}}, 1'b1} << rob_head));
                assert (rat[0] == 0 && rrat[0] == 0 && prf[0] == 0 && prf_ready[0] && !free_regs[0]);
                assert (int'(rob_count) <= ROB_DEPTH && int'(lsq_count) <= LSQ_DEPTH);
                assert (int'(dispatch_count) <= W && int'(commit_count) <= W);
                assert (int'(uq_count) <= UQ_DEPTH);
                if (mem_enqueue) assert (load_available == load_enqueue);
                if (mem_space) assert (!mq_valid[mq_tail]);
                assert (mq_count <= MCW'(MEM_QUEUE_DEPTH) && mq_unsent <= mq_count);
                for (integer l = 0; l < W; l = l + 1) begin
                    if (issue_valid[l])
                        assert (rob_valid[issue_rob[l]] && !rob_done[issue_rob[l]]);
                    if (wb_valid[l])
                        assert (rob_valid[wb_rob[l]] && rob_dst[wb_rob[l]] == wb_dst[l]);
                    if (dispatch && l < dispatch_count)
                        assert (!rob_valid[dispatch_rob_lane[l]]);
                end
                for (integer q = 0; q < IQ_DEPTH; q = q + 1)
                    if (iq_valid[q] && iq_kind[q] == 1)
                        for (integer r = 0; r < ROB_DEPTH; r = r + 1)
                            if (rob_valid[r] && rob_is_store[r]
                                && older(RW'(r), iq_rob[q], rob_head))
                                assert (iq_stores[q][r]);
                for (integer m = 0; m < MEM_QUEUE_DEPTH; m = m + 1)
                    if (flush && mq_valid[m] && !mq_committed[m]) assert (!mq_write[m]);
                if (d_req_valid && d_req_write) begin
                    assert (!mq_killed[mq_send]);
                    if (!mq_committed[mq_send]) assert (mq_rob[mq_send] == rob_head);
                end
                if (mem_response && mem_write && mq_committed[mq_head] && d_rsp_error)
                    $fatal(1, "CPU fault=%0d pc=%08x instruction=%08x buffered_store=1",
                           FAULT_STORE, trace_mq_pc[mq_head], trace_mq_insn[mq_head]);
                if (!flush && rob_count != 0 && lane_done[0] && lane_fault[0] != FAULT_NONE)
                    $fatal(1, "CPU fault=%0d pc=%08x instruction=%08x",
                           lane_fault[0], lane_pc[0], lane_insn[0]);
            end
        end
    end
`endif
endmodule
