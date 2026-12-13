// ROB/LSQ counters, retirement pointers, recovery state and MDU ownership.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 1406-1485.

`ifdef SYNTHESIS
`line 1405 "cpu_core.sv" 0
`endif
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
            recovery_rob <= 0;
            recovery_checkpoint <= 0;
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
                early_pulse <= !DIRECT_EXECUTE_REDIRECT;
                early_rob <= branch_rob;
                early_target <= branch_target;
                if (EARLY_RECOVERY != 0) begin
                    recovery_pending <= 1;
                    recovery_pc <= branch_target;
                    recovery_rob <= branch_rob;
                    recovery_checkpoint <= rob_checkpoint[branch_rob];
                    recovery_prepared <= DIRECT_EXECUTE_REDIRECT;
                end
            end
            if (mem_response && mem_write && mem_committed && d_rsp_error)
                halted <= 1'b1;
            if (flush) begin
                if (EARLY_RECOVERY != 0) begin
                    rob_tail <= next_rob(recovery_rob);
                    rob_count <= recovery_count;
                    lsq_count <= recovery_lsq_count;
                end else begin
                    rob_head <= '0;
                    head_onehot <= {{(ROB_DEPTH-1){1'b0}}, 1'b1};
                    rob_tail <= '0;
                    rob_count <= '0;
                    lsq_count <= '0;
                end
                recovery_pending <= 1'b0;
                recovery_prepared <= 0;
                early_pending <= 0;
                early_pulse <= 0;
            end else if (!halted) begin
                if (!flush && rob_count != 0 && head_done && head_fault != FAULT_NONE)
                    halted <= 1'b1;
                rob_count <= rob_count + CW'(dispatch) + CW'(dispatch2) - CW'(commit_fire) - CW'(commit2);
                lsq_count <= lsq_count + LW'(dispatch && dec_memory)
                    + LW'(dispatch2 && dec2_memory)
                    - LW'(commit_fire && (head_is_load || head_is_store))
                    - LW'(commit2 && (head2_op == OP_LOAD || head2_op == OP_STORE));
                if (commit_fire) begin
                    rob_head <= commit2 ? next_rob(head2_index) : head2_index;
                    head_onehot <= commit2 ? {head2_onehot[ROB_DEPTH-2:0], head2_onehot[ROB_DEPTH-1]} : head2_onehot;
                    // This commit updates RRAT and committed_regs first. The
                    // following recovery cycle prevents any younger retirement.
                    if (head_redirect && EARLY_RECOVERY == 0) begin
                        recovery_pending <= 1'b1;
                        recovery_pc <= head_target;
                        recovery_prepared <= early_pending && early_rob == rob_head;
                    end
                end
                if (dispatch) rob_tail <= dispatch2 ? next_rob(tail2_index) : tail2_index;
                if (issue_valid && issue_op == OP_MULDIV && issue_fault == FAULT_NONE) begin
                    mdu_rob <= issue_rob;
                    mdu_dst <= issue_dst;
                end
            end
        end
    end

