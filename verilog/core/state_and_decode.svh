// Shared state, ROB head reads, integer age predicates and decoder instances.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 53-402.

`ifdef SYNTHESIS
`line 52 "cpu_core.sv" 0
`endif
    localparam integer CPW = BRANCH_CHECKPOINTS > 1 ? $clog2(BRANCH_CHECKPOINTS) : 1;
    localparam integer RW = (ROB_DEPTH > 1) ? $clog2(ROB_DEPTH) : 1;
    localparam integer PW = (PRF_SIZE > 1) ? $clog2(PRF_SIZE) : 1;
    localparam integer QW = (IQ_DEPTH > 1) ? $clog2(IQ_DEPTH) : 1;
    localparam integer CW = $clog2(ROB_DEPTH + 1);
    localparam integer LW = $clog2(LSQ_DEPTH + 1);
    localparam integer MW = MEM_QUEUE_DEPTH > 1 ? $clog2(MEM_QUEUE_DEPTH) : 1;
    localparam integer MCW = $clog2(MEM_QUEUE_DEPTH + 1);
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
    logic [ROB_DEPTH-1:0] rob_store_address_ready;
    logic [PW-1:0] rob_store_source [0:ROB_DEPTH-1];
    logic [1:0] rob_store_offset [0:ROB_DEPTH-1];
    logic [PW-1:0] issue_store_source;
    logic issue_store_ready, issue_store_value_ready, load_data_hazard;
    logic [31:0] issue_store_value;
    logic [RW-1:0] rob_head, rob_tail;
    logic [CW-1:0] rob_count;
    logic [LW-1:0] lsq_count;
    logic [31:0] rob_pc [0:ROB_DEPTH-1], rob_insn [0:ROB_DEPTH-1];
    logic [31:0] rob_target [0:ROB_DEPTH-1];
    logic [31:0] rob_branch_dest [0:ROB_DEPTH-1];
    logic [31:0] rob_addr [0:ROB_DEPTH-1], rob_data [0:ROB_DEPTH-1];
    logic [3:0] rob_strb [0:ROB_DEPTH-1], rob_fault [0:ROB_DEPTH-1];
    logic [4:0] rob_op [0:ROB_DEPTH-1], rob_rd [0:ROB_DEPTH-1];
    logic [PW-1:0] rob_dst [0:ROB_DEPTH-1], rob_old [0:ROB_DEPTH-1];

    logic [CPW-1:0] rob_checkpoint [0:ROB_DEPTH-1];
    logic [BRANCH_CHECKPOINTS-1:0] checkpoint_valid;
    logic [RW-1:0] checkpoint_owner [0:BRANCH_CHECKPOINTS-1];
    logic [PW-1:0] checkpoint_map [0:BRANCH_CHECKPOINTS*32-1];
    logic [PW-1:0] recovery_map [0:31];
    logic checkpoint_found, dec_control;
    logic [CPW-1:0] checkpoint_index, recovery_checkpoint;
    logic [RW-1:0] recovery_rob;
    logic [ROB_DEPTH-1:0] recovery_kill;
    logic [PRF_SIZE-1:0] recovery_free;
    logic [CW-1:0] recovery_count;
    logic [LW-1:0] recovery_lsq_count;
    logic [ROB_DEPTH-1:0] head_onehot, head2_onehot;
    logic [RW-1:0] head2_index, tail2_index;
    logic head2_done;
    logic [3:0] head2_fault;
    logic [4:0] head2_op, head2_rd;
    logic [PW-1:0] head2_dst, head2_old;
    logic [31:0] head2_pc, head2_insn, head2_branch_dest;
    logic head2_taken, head2_redirect;
    logic [31:0] head2_addr, head2_data;
    logic [3:0] head2_strb;
    logic head2_store_sent;
    logic store_select_second, selected_store_valid, selected_store_done, selected_store_sent;
    logic [3:0] selected_store_fault, selected_store_strb;
    logic [31:0] selected_store_addr, selected_store_data, selected_store_pc, selected_store_insn;
    logic [RW-1:0] selected_store_rob;
    assign head2_onehot = {head_onehot[ROB_DEPTH-2:0], head_onehot[ROB_DEPTH-1]};
    assign head2_index = next_rob(rob_head);
    assign tail2_index = next_rob(rob_tail);
    always_comb begin
        head2_done = 0; head2_fault = 0; head2_op = 0; head2_rd = 0;
        head2_dst = 0; head2_old = 0; head2_pc = 0; head2_insn = 0;
        head2_branch_dest = 0; head2_taken = 0; head2_redirect = 0;
        head2_addr = 0; head2_data = 0; head2_strb = 0; head2_store_sent = 0;
        for (integer r = 0; r < ROB_DEPTH; r = r + 1) begin
            head2_done |= rob_done[r] && head2_onehot[r];
            head2_fault |= rob_fault[r] & {4{head2_onehot[r]}};
            head2_op |= rob_op[r] & {5{head2_onehot[r]}};
            head2_rd |= rob_rd[r] & {5{head2_onehot[r]}};
            head2_dst |= rob_dst[r] & {PW{head2_onehot[r]}};
            head2_old |= rob_old[r] & {PW{head2_onehot[r]}};
            head2_pc |= rob_pc[r] & {32{head2_onehot[r]}};
            head2_insn |= rob_insn[r] & {32{head2_onehot[r]}};
            head2_branch_dest |= rob_branch_dest[r] & {32{head2_onehot[r]}};
            head2_taken |= rob_taken[r] && head2_onehot[r];
            head2_redirect |= rob_redirect[r] && head2_onehot[r];
            head2_addr |= rob_addr[r] & {32{head2_onehot[r]}};
            head2_data |= rob_data[r] & {32{head2_onehot[r]}};
            head2_strb |= rob_strb[r] & {4{head2_onehot[r]}};
            head2_store_sent |= rob_store_sent[r] && head2_onehot[r];
        end
    end
    logic [32-1:0] head_addr;
    logic [32-1:0] head_branch_dest;
    logic [32-1:0] head_data;
    logic head_done;
    logic [PW-1:0] head_dst;
    logic [4-1:0] head_fault;
    logic [32-1:0] head_insn;
    logic head_is_load;
    logic head_is_store;
    logic [PW-1:0] head_old;
    logic [5-1:0] head_op;
    logic [32-1:0] head_pc;
    logic [5-1:0] head_rd;
    logic head_redirect;
    logic head_store_done;
    logic head_store_sent;
    logic [4-1:0] head_strb;
    logic head_taken;
    logic [32-1:0] head_target;
    // Rotate the actual head token; wide commit reads do not repeatedly
    // decode the binary age pointer into a high-fanout row enable.
    always_comb begin
        head_addr = 0;
        head_branch_dest = 0;
        head_data = 0;
        head_done = 0;
        head_dst = 0;
        head_fault = 0;
        head_insn = 0;
        head_is_load = 0;
        head_is_store = 0;
        head_old = 0;
        head_op = 0;
        head_pc = 0;
        head_rd = 0;
        head_redirect = 0;
        head_store_done = 0;
        head_store_sent = 0;
        head_strb = 0;
        head_taken = 0;
        head_target = 0;
        for (integer r = 0; r < ROB_DEPTH; r = r + 1) begin
            head_addr = head_addr | (rob_addr[r] & {32{head_onehot[r]}});
            head_branch_dest = head_branch_dest | (rob_branch_dest[r] & {32{head_onehot[r]}});
            head_data = head_data | (rob_data[r] & {32{head_onehot[r]}});
            head_done = head_done | (rob_done[r] && head_onehot[r]);
            head_dst = head_dst | (rob_dst[r] & {PW{head_onehot[r]}});
            head_fault = head_fault | (rob_fault[r] & {4{head_onehot[r]}});
            head_insn = head_insn | (rob_insn[r] & {32{head_onehot[r]}});
            head_is_load = head_is_load | (rob_is_load[r] && head_onehot[r]);
            head_is_store = head_is_store | (rob_is_store[r] && head_onehot[r]);
            head_old = head_old | (rob_old[r] & {PW{head_onehot[r]}});
            head_op = head_op | (rob_op[r] & {5{head_onehot[r]}});
            head_pc = head_pc | (rob_pc[r] & {32{head_onehot[r]}});
            head_rd = head_rd | (rob_rd[r] & {5{head_onehot[r]}});
            head_redirect = head_redirect | (rob_redirect[r] && head_onehot[r]);
            head_store_done = head_store_done | (rob_store_done[r] && head_onehot[r]);
            head_store_sent = head_store_sent | (rob_store_sent[r] && head_onehot[r]);
            head_strb = head_strb | (rob_strb[r] & {4{head_onehot[r]}});
            head_taken = head_taken | (rob_taken[r] && head_onehot[r]);
            head_target = head_target | (rob_target[r] & {32{head_onehot[r]}});
        end
    end

    localparam integer IQ_PAYLOAD_BITS = 5 + PW + 3 + 4 + 32*3 + 1;
    localparam integer IQ_IMMEDIATE_LSB = 33;
    logic [IQ_PAYLOAD_BITS-1:0] iq_payload [0:IQ_DEPTH-1];
    logic [31:0] iq_load_address [0:IQ_DEPTH-1];
    wire [31:0] iq_wakeup_address [0:IQ_DEPTH-1];
    wire [31:0] iq_effective_address [0:IQ_DEPTH-1];
    wire [ROB_DEPTH-1:0] iq_store_word_match [0:IQ_DEPTH-1];
    logic [ROB_DEPTH-1:0] primary_store_word_match, load_store_word_match;
    logic [IQ_PAYLOAD_BITS-1:0] selected_payload;
    logic [PW-1:0] selected_src1, selected_src2;
    logic [IQ_DEPTH-1:0] wb_match1, wb_match2, ex_match1, ex_match2;
    logic [IQ_DEPTH-1:0] iq_nonzero1, iq_nonzero2;
    logic [IQ_DEPTH-1:0] second_match1, second_match2;
    logic [IQ_DEPTH-1:0] iq_older [0:IQ_DEPTH-1];
    logic [IQ_DEPTH-1:0] second_candidate, second_grant, integer_candidate, branch_candidate;
    logic [IQ_DEPTH-1:0] primary_grant, address_candidate;
    logic [IQ_PAYLOAD_BITS-1:0] primary_payload;
    logic [PW-1:0] primary_src1, primary_dst;
    logic [RW-1:0] primary_rob;
    logic [ROB_DEPTH-1:0] primary_stores;
    logic [31:0] primary_a, primary_pc, primary_imm, primary_prediction;
    logic [4:0] primary_op;
    logic [2:0] primary_funct3;
    logic [3:0] primary_fault;
    logic primary_use_imm, primary_select;
    wire [IQ_DEPTH-1:0] integer_older_none, integer_older_one;
    generate
        for (genvar q = 0; q < IQ_DEPTH; q = q + 1) begin : integer_age
            wire [IQ_DEPTH-1:0] older_candidates;
            for (genvar k = 0; k < IQ_DEPTH; k = k + 1) begin : older_mask
                assign older_candidates[k] = integer_candidate[k] && iq_older[k][q];
            end
            zero_one_tree #(.WIDTH(IQ_DEPTH)) count_predicates (
                .bits(older_candidates), .none(integer_older_none[q]), .one(integer_older_one[q])
            );
        end
    endgenerate
    logic [IQ_PAYLOAD_BITS-1:0] second_payload;
    logic [PW-1:0] second_src1, second_src2, second_dst;
    logic [RW-1:0] second_selected_rob, second_rob;
    logic [31:0] second_a, second_b, second_pc, second_imm, second_result;
    logic [4:0] second_op;
    logic second_use_imm, second_valid, second_select, second_wb;
    logic second_wb1, second_wb2, second_ex1, second_ex2, second_own1, second_own2;
    logic [2:0] second_funct3;
    logic [3:0] second_initial_fault, second_fault;
    logic [31:0] second_alu_result, second_target, second_branch_dest;
    logic second_control, second_taken;
    logic branch_valid, branch_redirect, branch_taken;
    logic [RW-1:0] branch_rob;
    logic [31:0] branch_pc, branch_target, branch_dest;
    logic [4:0] branch_op;
    logic [3:0] branch_fault;
    logic [31:0] second_prediction;
    logic selected_wb1, selected_wb2, selected_ex1, selected_ex2;
    logic [31:0] selected_a, selected_b, selected_pc, selected_imm, selected_prediction, selected_address;
    logic [4:0] selected_op;
    logic [PW-1:0] selected_dst;
    logic [2:0] selected_funct3;
    logic [3:0] selected_fault;
    logic selected_use_imm, selected_misaligned, selected_load_hazard, early_load, load_payload_early;
    logic [31:0] load_address;
    logic [RW-1:0] load_rob;
    logic [PW-1:0] load_dst;
    logic [2:0] load_funct3;
    logic [ROB_DEPTH-1:0] load_stores;
    logic [RW-1:0] selected_rob;
    logic [ROB_DEPTH-1:0] selected_stores;
    logic [IQ_DEPTH-1:0] iq_valid;
    logic [RW-1:0] iq_rob [0:IQ_DEPTH-1];
    logic [PW-1:0] iq_src1 [0:IQ_DEPTH-1], iq_src2 [0:IQ_DEPTH-1];

    logic [IQ_DEPTH-1:0] iq_ready1, iq_ready2;
    logic [1:0] iq_kind [0:IQ_DEPTH-1]; // 0: ordinary, 1: load, 2: MDU
    logic [ROB_DEPTH-1:0] iq_stores [0:IQ_DEPTH-1];
    logic [ROB_DEPTH-1:0] retiring_store;
    logic [31:0] fetch_buffer_pc, fetch_buffer_insn, fetch_predicted;
    logic fetch_buffer_valid, fetch_buffer_error;
    logic fetch2_valid, fetch2_error;
    logic [31:0] fetch2_pc, fetch2_insn, fetch2_prediction;
    logic [4:0] dec2_op, dec2_rs1, dec2_rs2, dec2_rd;
    logic dec2_use_rs1, dec2_use_rs2, dec2_writes_rd, dec2_use_imm, dec2_illegal, dec2_has_dst;
    logic [31:0] dec2_imm;
    logic [2:0] dec2_funct3;
    logic dispatch2, commit2, commit2_register;
    logic dec2_memory, dec2_control;
    logic head_control, head2_control, retire_control_second;
    logic free2_found, iq_free2_found, dec2_dependency1, dec2_dependency2;
    logic [PW-1:0] free2_index, dispatch2_src1, dispatch2_src2, dispatch2_old;
    logic [QW-1:0] iq_free2_index;
    decoder decode2 (
        .instruction(fetch2_insn), .op(dec2_op), .rs1(dec2_rs1), .rs2(dec2_rs2), .rd(dec2_rd),
        .use_rs1(dec2_use_rs1), .use_rs2(dec2_use_rs2), .writes_rd(dec2_writes_rd),
        .use_imm(dec2_use_imm), .immediate(dec2_imm), .funct3(dec2_funct3), .illegal(dec2_illegal)
    );
    logic halted, recovery_pending;
    logic early_pending, early_pulse, recovery_prepared;
    logic [RW-1:0] early_rob;
    logic [31:0] early_target;
    logic early_detect;
    logic [31:0] recovery_pc;

    logic [4:0] dec_op, dec_rs1, dec_rs2, dec_rd;
    logic dec_use_rs1, dec_use_rs2, dec_writes_rd, dec_use_imm, dec_illegal;
    logic [31:0] dec_imm;
    logic [2:0] dec_funct3;
    decoder decode (
        .instruction(fetch_buffer_insn), .op(dec_op),
        .rs1(dec_rs1), .rs2(dec_rs2), .rd(dec_rd),
        .use_rs1(dec_use_rs1), .use_rs2(dec_use_rs2), .writes_rd(dec_writes_rd),
        .use_imm(dec_use_imm), .immediate(dec_imm),
        .funct3(dec_funct3), .illegal(dec_illegal)
    );

    // Ordered memory descriptors outlive ROB allocations, including killed
    // requests. Send and response pointers advance independently; no finite
    // generation tag can alias a late response after a branch recovery.
    logic [MW-1:0] mq_head, mq_send, mq_tail;
    logic [MEM_QUEUE_DEPTH-1:0] mq_head_onehot;
    logic [MW-1:0] mq_store_tail;
    logic [1:0] mem_enqueue_count;
    logic [MCW-1:0] mq_count, mq_unsent;
    wire [MCW-1:0] mq_unsent_inc1, mq_unsent_inc2, mq_unsent_dec1;
    logic [MCW-1:0] mq_unsent_next;
    logic [MEM_QUEUE_DEPTH-1:0] mq_valid, mq_killed, mq_write, mq_committed;
    logic [31:0] mq_addr [0:MEM_QUEUE_DEPTH-1], mq_data [0:MEM_QUEUE_DEPTH-1];
    logic [31:0] mq_load_addr [0:MEM_QUEUE_DEPTH-1], mq_store_addr [0:MEM_QUEUE_DEPTH-1];
    logic [RW-1:0] mq_load_rob [0:MEM_QUEUE_DEPTH-1], mq_store_rob [0:MEM_QUEUE_DEPTH-1];
    logic [31:0] mq_forward [0:MEM_QUEUE_DEPTH-1];
    logic [3:0] mq_strb [0:MEM_QUEUE_DEPTH-1], mq_mask [0:MEM_QUEUE_DEPTH-1];
    logic [1:0] mq_offset [0:MEM_QUEUE_DEPTH-1];
    logic [2:0] mq_funct3 [0:MEM_QUEUE_DEPTH-1];
    logic [RW-1:0] mq_rob [0:MEM_QUEUE_DEPTH-1];
    logic [PW-1:0] mq_dst [0:MEM_QUEUE_DEPTH-1];
    wire mem_busy = mq_count != 0;
    wire mem_sent = mq_count > mq_unsent;
    logic mem_killed, mem_write, mem_committed;
    logic [RW-1:0] mem_rob;
    logic [PW-1:0] mem_dst;
    logic [3:0] mem_forward_mask;
    logic [31:0] mem_forward_data;
    logic [1:0] mem_offset;
    logic [2:0] mem_funct3;
    logic [IQ_DEPTH-1:0] mem_match1, mem_match2;
    logic load_request_bypass;
    logic load_request_payload;
    logic mem_response, mem_completion_pending, load_completion, mem_space, mem_enqueue, load_enqueue, load_available;
    logic [31:0] load_shifted, load_value, load_merged;
    logic [ROB_DEPTH-1:0] issue_stores;
    logic [31:0] forward_data;
    logic [3:0] forward_mask;
    logic [ROB_DEPTH-1:0] forward_match [0:3];

    logic mdu_req_valid, mdu_req_available, mdu_result_pending, mdu_result_valid, mdu_result_ready;
    logic [31:0] mdu_result;
    logic [RW-1:0] mdu_rob;
    logic [PW-1:0] mdu_dst;

    logic commit_fire, commit_register, flush, store_start, store_bufferable, dispatch;
    logic dec_has_dst, dec_memory;
    logic free_found, iq_free_found;
    logic [PW-1:0] free_index;
    logic [QW-1:0] iq_free_index;
    logic [PW-1:0] dispatch_src1, dispatch_src2;
    logic [4:0] dispatch_op;

    logic issue_valid, ex_valid, select_fire, select_found, execute_slot_ready, execute_resources_ready;
    logic [IQ_DEPTH-1:0] candidate, grant;
    logic [PW-1:0] issue_dst;
    logic [2:0] issue_funct3;
    logic [3:0] issue_initial_fault;
    logic [31:0] issue_pc, issue_imm, issue_predicted, issue_branch_dest;
    logic issue_use_imm;
    logic [QW-1:0] issue_index;
    logic [RW-1:0] issue_rob;
    logic [4:0] issue_op;
    logic [31:0] issue_a, issue_b, alu_lhs, alu_rhs, alu_result;
    logic [31:0] issue_address, issue_store_data, issue_target, issue_value;
    logic [3:0] issue_store_strb, issue_fault;
    logic issue_misaligned, issue_branch_taken, issue_redirect, issue_simple;

    logic wb_valid, wb_available, ex_wb_valid, ex_wb_available;
    logic [RW-1:0] wb_rob;
    logic [PW-1:0] wb_dst;
    logic [31:0] wb_value;
    logic [3:0] wb_fault;
    function automatic [RW-1:0] next_rob(input [RW-1:0] index);
        next_rob = (index == RW'(ROB_DEPTH-1)) ? '0 : index + 1'b1;
    endfunction

    function automatic older(input [RW-1:0] a, b, head);
        if ((a >= head) != (b >= head)) older = a >= head;
        else older = a < b;
    endfunction

