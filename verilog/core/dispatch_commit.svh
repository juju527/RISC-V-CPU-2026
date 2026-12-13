// Store authorization, in-order retirement and dual rename admission.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 649-739.

`ifdef SYNTHESIS
`line 648 "cpu_core.sv" 0
`endif
    assign store_select_second = COMMIT_WIDTH == 2 && rob_count >= 2 && !head_is_store
        && head_done && head_fault == FAULT_NONE && !head_redirect
        && head2_op == OP_STORE && head2_done && head2_fault == FAULT_NONE && head2_addr[31:28] == 0;
    assign selected_store_valid = store_select_second || (rob_count != 0 && head_is_store);
    assign selected_store_done = store_select_second ? head2_done : head_done;
    assign selected_store_sent = store_select_second ? head2_store_sent : head_store_sent;
    assign selected_store_fault = store_select_second ? head2_fault : head_fault;
    assign selected_store_addr = store_select_second ? head2_addr : head_addr;
    assign selected_store_data = store_select_second ? head2_data : head_data;
    assign selected_store_strb = store_select_second ? head2_strb : head_strb;
    assign selected_store_rob = store_select_second ? head2_index : rob_head;
    assign selected_store_pc = store_select_second ? head2_pc : head_pc;
    assign selected_store_insn = store_select_second ? head2_insn : head_insn;
    assign store_bufferable = selected_store_addr[31:28] == 0;
    always_comb begin
        store_start = !reset && !halted && !flush && mem_space
                   && (!load_enqueue || (PARALLEL_STORE_ENQUEUE != 0 && store_bufferable
                       && mq_count < MCW'(MEM_QUEUE_DEPTH-1))) && rob_count != 0
                   && selected_store_valid && selected_store_done
                   && !selected_store_sent && selected_store_fault == FAULT_NONE;
        commit_fire = !reset && !halted && !flush && rob_count != 0 && head_done
                   && head_fault == FAULT_NONE
                   && (!head_is_store || head_store_done || (store_start && store_bufferable));
        // A destination register excludes Store, so architectural register
        // retirement does not depend on the Store enqueue arbitration.
        commit_register = !reset && !halted && !flush && rob_count != 0
                        && head_done && head_fault == FAULT_NONE && head_rd != 0;
        commit2 = COMMIT_WIDTH == 2 && commit_fire && rob_count >= 2 && !head_redirect
            && head2_done && head2_fault == FAULT_NONE
            && (head2_op <= OP_AUIPC || head2_op == OP_LOAD || head2_op == OP_MULDIV || head2_control
                || (head2_op == OP_STORE && store_select_second && store_start))
            && !head2_redirect && !(head_control && head2_control)
            && (!head_is_store || store_bufferable);
        commit2_register = commit2 && head2_rd != 0;
        retiring_store = (head_onehot & {ROB_DEPTH{commit_fire && head_is_store}})
            | (head2_onehot & {ROB_DEPTH{commit2 && head2_op == OP_STORE}});
        free_found = 1'b0;
        free_index = '0;
        for (integer p = PRF_SIZE-1; p >= 1; p = p - 1)
            if (free_regs[p]) begin
                free_found = 1'b1;
                free_index = PW'(p);
            end
        iq_free_found = 1'b0;
        iq_free_index = '0;
        for (integer q = IQ_DEPTH-1; q >= 0; q = q - 1)
            if (!iq_valid[q]) begin
                iq_free_found = 1'b1;
                iq_free_index = QW'(q);
            end
        dec_has_dst = dec_writes_rd && dec_rd != 0 && !dec_illegal && !fetch_buffer_error;
        dec_memory = !dec_illegal && !fetch_buffer_error
                  && (dec_op == OP_LOAD || dec_op == OP_STORE);
        dispatch_op = (fetch_buffer_error || dec_illegal) ? 5'd31 : dec_op;
        dispatch_src1 = dec_use_rs1 && !dec_illegal && !fetch_buffer_error ? rat[dec_rs1] : '0;
        dispatch_src2 = dec_use_rs2 && !dec_illegal && !fetch_buffer_error ? rat[dec_rs2] : '0;
        dispatch = !reset && !halted && !flush && !early_pending && fetch_buffer_valid
                && rob_count < CW'(ROB_DEPTH) && iq_free_found
                && (!dec_has_dst || free_found)
                && (!dec_memory || lsq_count < LW'(LSQ_DEPTH))
                && (EARLY_RECOVERY == 0 || !dec_control || checkpoint_found);
        free2_found = 0;
        free2_index = 0;
        for (integer p = PRF_SIZE-1; p >= 1; p = p - 1)
            if (free_regs[p] && (!dec_has_dst || free_index != PW'(p))) begin
                free2_found = 1;
                free2_index = PW'(p);
            end
        iq_free2_found = 0;
        iq_free2_index = 0;
        for (integer q = IQ_DEPTH-1; q >= 0; q = q - 1)
            if (!iq_valid[q] && iq_free_index != QW'(q)) begin
                iq_free2_found = 1;
                iq_free2_index = QW'(q);
            end
        dec2_control = dec2_op == OP_BRANCH || dec2_op == OP_JAL || dec2_op == OP_JALR;
        dec2_memory = dec2_op == OP_LOAD || dec2_op == OP_STORE;
        dec2_has_dst = dec2_writes_rd && dec2_rd != 0 && !dec2_illegal && !fetch2_error;
        dec2_dependency1 = dec2_use_rs1 && dec_has_dst && dec2_rs1 == dec_rd;
        dec2_dependency2 = dec2_use_rs2 && dec_has_dst && dec2_rs2 == dec_rd;
        dispatch2_src1 = !dec2_use_rs1 ? PW'(0) : dec2_dependency1 ? free_index : rat[dec2_rs1];
        dispatch2_src2 = !dec2_use_rs2 ? PW'(0) : dec2_dependency2 ? free_index : rat[dec2_rs2];
        dispatch2_old = dec_has_dst && dec_rd == dec2_rd ? free_index : rat[dec2_rd];
        dispatch2 = RENAME_WIDTH == 2 && dispatch && fetch2_valid && !fetch2_error && !dec2_illegal
            && !fetch_buffer_error && !dec_illegal
            && (dec2_op <= OP_AUIPC || dec2_memory || dec2_op == OP_MULDIV || dec2_control)
            && (!dec2_control || (!dec_control && (EARLY_RECOVERY == 0 || checkpoint_found)))
            && (!dec2_memory || lsq_count < LW'(LSQ_DEPTH) - LW'(dec_memory))
            && rob_count < CW'(ROB_DEPTH-1) && iq_free2_found && (!dec2_has_dst || free2_found);
    end

