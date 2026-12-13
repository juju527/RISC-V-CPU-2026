// Response ownership, operand bypass and early Load address preparation.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 524-648.

`ifdef SYNTHESIS
`line 523 "cpu_core.sv" 0
`endif
    assign mem_space = mq_count < MCW'(MEM_QUEUE_DEPTH);
    // Keep the response owner decoded across cycles. Selecting a binary
    // destination and then comparing it in every IQ entry serializes the
    // descriptor read and wakeup. Payload reads are parallel masked reductions.
    always_comb begin
        mem_killed = 0;
        mem_write = 0;
        mem_committed = 0;
        mem_rob = 0;
        mem_dst = 0;
        mem_forward_mask = 0;
        mem_forward_data = 0;
        mem_offset = 0;
        mem_funct3 = 0;
        for (integer m = 0; m < MEM_QUEUE_DEPTH; m = m + 1) begin
            mem_killed |= mq_killed[m] && mq_head_onehot[m];
            mem_write |= mq_write[m] && mq_head_onehot[m];
            mem_committed |= mq_committed[m] && mq_head_onehot[m];
            mem_rob |= mq_rob[m] & {RW{mq_head_onehot[m]}};
            mem_dst |= mq_dst[m] & {PW{mq_head_onehot[m]}};
            mem_forward_mask |= mq_mask[m] & {4{mq_head_onehot[m]}};
            mem_forward_data |= mq_forward[m] & {32{mq_head_onehot[m]}};
            mem_offset |= mq_offset[m] & {2{mq_head_onehot[m]}};
            mem_funct3 |= mq_funct3[m] & {3{mq_head_onehot[m]}};
        end
    end
    assign load_available = early_load || (ex_valid && execute_resources_ready
                         && issue_op == OP_LOAD && issue_fault == FAULT_NONE);
    assign {selected_op, selected_dst, selected_funct3, selected_fault,
            selected_pc, selected_imm, selected_use_imm, selected_prediction} = selected_payload;
    assign selected_a = selected_wb1 ? wb_value : selected_ex1 ? issue_value
        : |(grant & second_match1) ? second_result : prf[selected_src1];
    assign selected_b = selected_wb2 ? wb_value : selected_ex2 ? issue_value
        : |(grant & second_match2) ? second_result : prf[selected_src2];
    assign {primary_op, primary_dst, primary_funct3, primary_fault,
            primary_pc, primary_imm, primary_use_imm, primary_prediction} = primary_payload;
    // Noninteger selection never depends on the integer fill lane's rank.
    // Prepare the early Load operands from this grant, in parallel with the
    // ordinary execution payload. Both grants agree whenever a Load is chosen.
    // Reference operand view for the address-cache assertions. The actual
    // early address is selected from per-IQ prepared addresses below.
    logic [PRF_SIZE-1:0] primary_prf_select;
    logic [31:0] primary_prf_value;
    always_comb begin
        primary_prf_select = 0;
        primary_prf_value = 0;
        // Decode each stable IQ source before the late age grant. This avoids
        // grant -> binary source encoding -> PRF address decoding in the AGU.
        for (integer p = 0; p < PRF_SIZE; p = p + 1) begin
            for (integer q = 0; q < IQ_DEPTH; q = q + 1)
                primary_prf_select[p] |= primary_grant[q] && iq_src1[q] == PW'(p);
            primary_prf_value |= prf[p] & {32{primary_prf_select[p]}};
        end
    end
    assign primary_a = |(primary_grant & wb_match1 & iq_nonzero1) ? wb_value
        : (issue_dst != 0 && |(primary_grant & ex_match1)) ? issue_value
        : |(primary_grant & second_match1) ? second_result : primary_prf_value;
    assign primary_select = |primary_grant && execute_slot_ready && !reset && !halted && !flush
        && !(EARLY_RECOVERY != 0 && early_detect);
    // A Load's I-immediate has only 12 independent bits. Reconstruct its
    // extension after selection rather than carrying unrelated U/J immediate
    // bits through the address mux and upper carry network.
    wire [31:0] primary_load_immediate = {{20{primary_imm[11]}}, primary_imm[11:0]};
    wire [31:0] rename_load_base = dispatch_src1 == 0 ? 32'b0
        : wb_valid && wb_dst == dispatch_src1 ? wb_value
        : ex_wb_valid && issue_dst == dispatch_src1 ? issue_value
        : second_wb && second_dst == dispatch_src1 ? second_result : prf[dispatch_src1];
    wire [31:0] rename2_load_base = dispatch2_src1 == 0 ? 32'b0
        : wb_valid && wb_dst == dispatch2_src1 ? wb_value
        : ex_wb_valid && issue_dst == dispatch2_src1 ? issue_value
        : second_wb && second_dst == dispatch2_src1 ? second_result : prf[dispatch2_src1];
    wire [31:0] rename_load_address, rename2_load_address;
    address_adder rename_address (
        .a(rename_load_base), .b({{20{dec_imm[11]}},dec_imm[11:0]}),
        .carry_in(1'b0), .sum(rename_load_address));
    address_adder rename2_address (
        .a(rename2_load_base), .b({{20{dec2_imm[11]}},dec2_imm[11:0]}),
        .carry_in(1'b0), .sum(rename2_load_address));
    generate
        for (genvar q = 0; q < IQ_DEPTH; q = q + 1) begin : load_addresses
            wire [31:0] immediate = {{20{iq_payload[q][IQ_IMMEDIATE_LSB+11]}},
                iq_payload[q][IQ_IMMEDIATE_LSB +: 12]};
            wire [31:0] waking_base = iq_src1[q] == 0 ? 32'b0
                : wb_match1[q] ? wb_value : ex_match1[q] ? issue_value
                : second_match1[q] ? second_result : 32'b0;
            address_adder waking_address (.a(waking_base), .b(immediate),
                .carry_in(1'b0), .sum(iq_wakeup_address[q]));
            assign iq_effective_address[q] = iq_ready1[q]
                ? iq_load_address[q] : iq_wakeup_address[q];
            // Compare stable candidates before the late age grant. Selecting
            // a match bitmap avoids address selection followed by a high-fanout
            // broadcast into every Store comparator.
            for (genvar r = 0; r < ROB_DEPTH; r = r + 1) begin : store_words
                assign iq_store_word_match[q][r] = iq_stores[q][r]
                    && rob_addr[r][27:2] == iq_effective_address[q][27:2];
            end
        end
    endgenerate
    assign selected_misaligned = (primary_funct3[1:0] == 2'b01 && selected_address[0])
        || (primary_funct3[1:0] == 2'b10 && selected_address[1:0] != 0);
    always_comb begin
        primary_store_word_match = 0;
        for (integer q = 0; q < IQ_DEPTH; q = q + 1)
            primary_store_word_match |= iq_store_word_match[q] & {ROB_DEPTH{primary_grant[q]}};
        selected_load_hazard = 0;
        for (integer r = 0; r < ROB_DEPTH; r = r + 1)
            if (primary_store_word_match[r] && rob_valid[r] && !rob_done[r]
                && rob_addr[r][31:28] == 0) selected_load_hazard = 1;
    end
    assign early_load = SELECT_LOAD != 0 && mem_space && primary_select && primary_op == OP_LOAD
        && primary_fault == FAULT_NONE && !selected_misaligned && selected_address[31:28] == 0
        && !selected_load_hazard && !(ex_valid && issue_op == OP_LOAD);
    // Payload preparation is independent of recovery and admission. A live
    // old EX Load always owns this path; otherwise a selected Load may prepare
    // its data while only early_load authorizes queue/cache acceptance.
    assign load_payload_early = SELECT_LOAD != 0 && !(ex_valid && issue_op == OP_LOAD);
    assign load_address = load_payload_early ? selected_address : issue_address;
    assign load_rob = load_payload_early ? primary_rob : issue_rob;
    assign load_dst = load_payload_early ? primary_dst : issue_dst;
    assign load_funct3 = load_payload_early ? primary_funct3 : issue_funct3;
    assign load_stores = load_payload_early ? primary_stores : issue_stores;
    assign load_enqueue = load_available && !reset && !halted && !flush;
    assign mem_enqueue = load_enqueue || store_start;
    assign mem_enqueue_count = {1'b0, load_enqueue} + {1'b0, store_start};
    assign mq_store_tail = load_enqueue ? next_mem(mq_tail) : mq_tail;
