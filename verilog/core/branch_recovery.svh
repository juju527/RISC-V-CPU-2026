// Branch checkpoints, surviving state and execute-stage redirect detection.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 457-523.

`ifdef SYNTHESIS
`line 456 "cpu_core.sv" 0
`endif
    always_comb begin
        checkpoint_found = 0;
        checkpoint_index = 0;
        for (integer c = BRANCH_CHECKPOINTS-1; c >= 0; c = c - 1)
            if (!checkpoint_valid[c]) begin
                checkpoint_found = 1;
                checkpoint_index = CPW'(c);
            end
        dec_control = !fetch_buffer_error && !dec_illegal
                   && (dec_op == OP_BRANCH || dec_op == OP_JAL || dec_op == OP_JALR);
        recovery_kill = 0;
        recovery_free = free_regs;
        recovery_count = 0;
        recovery_lsq_count = 0;
        for (integer r = 0; r < ROB_DEPTH; r = r + 1) begin
            recovery_kill[r] = rob_valid[r] && older(recovery_rob, RW'(r), rob_head);
            if (recovery_kill[r] && rob_rd[r] != 0) recovery_free[rob_dst[r]] = 1;
            if (rob_valid[r] && !recovery_kill[r]) begin
                recovery_count = recovery_count + 1'b1;
                if (rob_is_load[r] || rob_is_store[r]) recovery_lsq_count = recovery_lsq_count + 1'b1;
            end
        end
        for (integer a = 0; a < 32; a = a + 1) begin
            recovery_map[a] = 0;
            for (integer c = 0; c < BRANCH_CHECKPOINTS; c = c + 1)
                recovery_map[a] |= checkpoint_map[c*32+a] & {PW{recovery_checkpoint == CPW'(c)}};
        end
    end
    generate
        for (genvar c = 0; c < BRANCH_CHECKPOINTS; c = c + 1) begin : checkpoints
            always_ff @(posedge clock) begin
                if (reset) checkpoint_valid[c] <= 0;
                else begin
                    if (flush && (EARLY_RECOVERY == 0 || recovery_kill[checkpoint_owner[c]]))
                        checkpoint_valid[c] <= 0;
                    if (commit_fire && (head_op == OP_BRANCH || head_op == OP_JAL || head_op == OP_JALR)
                        && rob_checkpoint[rob_head] == CPW'(c)) checkpoint_valid[c] <= 0;
                    if (retire_control_second && rob_checkpoint[head2_index] == CPW'(c))
                        checkpoint_valid[c] <= 0;
                    if (((dispatch && dec_control) || (dispatch2 && dec2_control)) && checkpoint_index == CPW'(c))
                        checkpoint_valid[c] <= 1;
                end
                if (!checkpoint_valid[c]) checkpoint_owner[c] <= dec2_control && !dec_control ? tail2_index : rob_tail;
            end
            for (genvar a = 0; a < 32; a = a + 1) begin : mappings
                always_ff @(posedge clock) if (!checkpoint_valid[c])
                    checkpoint_map[c*32+a] <= dec2_control && !dec_control && dec2_has_dst && dec2_rd == 5'(a)
                        ? free2_index : dec_has_dst && dec_rd == 5'(a) ? free_index : rat[a];
            end
        end
    endgenerate

    assign flush = recovery_pending;
    assign branch_valid = ISSUE_WIDTH == 2 ? second_wb && second_control
        : issue_valid && (issue_op == OP_BRANCH || issue_op == OP_JAL || issue_op == OP_JALR);
    assign branch_rob = ISSUE_WIDTH == 2 ? second_rob : issue_rob;
    assign branch_pc = ISSUE_WIDTH == 2 ? second_pc : issue_pc;
    assign branch_target = ISSUE_WIDTH == 2 ? second_target : issue_target;
    assign branch_dest = ISSUE_WIDTH == 2 ? second_branch_dest : issue_branch_dest;
    assign branch_op = ISSUE_WIDTH == 2 ? second_op : issue_op;
    assign branch_fault = ISSUE_WIDTH == 2 ? second_fault : issue_fault;
    assign branch_taken = ISSUE_WIDTH == 2 ? second_taken : issue_op != OP_BRANCH || issue_branch_taken;
    assign branch_redirect = ISSUE_WIDTH == 2 ? second_target != second_prediction : issue_redirect;
    assign early_detect = (EARLY_FETCH != 0 || EARLY_RECOVERY != 0) && branch_valid
        && branch_fault == FAULT_NONE && branch_redirect
        && !(rob_count != 0 && head_done && head_fault == FAULT_NONE && head_redirect)
        && (!early_pending || older(branch_rob, early_rob, rob_head));
