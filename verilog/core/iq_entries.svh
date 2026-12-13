// Per-entry IQ allocation, readiness, age and Load-address state updates.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 1339-1403.

`ifdef SYNTHESIS
`line 1338 "cpu_core.sv" 0
`endif
        for (genvar q = 0; q < IQ_DEPTH; q = q + 1) begin : issue_entries
            wire allocate1 = dispatch && iq_free_index == QW'(q);
            wire allocate2 = dispatch2 && iq_free2_index == QW'(q);
            wire allocate = allocate1 || allocate2;
            always_ff @(posedge clock) begin
                if (reset || (flush && (EARLY_RECOVERY == 0 || recovery_kill[iq_rob[q]]))) iq_valid[q] <= 1'b0;
                else begin
                    if (select_fire && issue_index == QW'(q) && selected_op != OP_LOAD) iq_valid[q] <= 1'b0;
                    if (iq_valid[q] && load_enqueue && load_rob == iq_rob[q]) iq_valid[q] <= 0;
                    if (iq_valid[q] && issue_valid && issue_op == OP_LOAD && issue_fault != FAULT_NONE
                        && issue_rob == iq_rob[q]) iq_valid[q] <= 0;
                    if (second_select && second_grant[q]) iq_valid[q] <= 1'b0;
                    if (allocate) iq_valid[q] <= 1'b1;
                end
                iq_stores[q] <= iq_stores[q] & ~retiring_store & ~(flush ? recovery_kill : {ROB_DEPTH{1'b0}});
                if ((wb_valid && wb_dst == iq_src1[q]) || (ex_wb_valid && issue_dst == iq_src1[q]) || (second_wb && second_dst == iq_src1[q])) iq_ready1[q] <= 1'b1;
                if ((wb_valid && wb_dst == iq_src2[q]) || (ex_wb_valid && issue_dst == iq_src2[q]) || (second_wb && second_dst == iq_src2[q])) iq_ready2[q] <= 1'b1;
                if (iq_valid[q] && !iq_ready1[q]
                    && ((wb_valid && wb_dst == iq_src1[q])
                        || (ex_wb_valid && issue_dst == iq_src1[q])
                        || (second_wb && second_dst == iq_src1[q])))
                    iq_load_address[q] <= iq_wakeup_address[q];
                for (integer k = 0; k < IQ_DEPTH; k = k + 1) begin
                    if (allocate2) iq_older[q][k] <= 0;
                    else if (allocate1) iq_older[q][k] <= dispatch2 && iq_free2_index == QW'(k);
                    else if ((dispatch && iq_free_index == QW'(k)) || (dispatch2 && iq_free2_index == QW'(k)))
                        iq_older[q][k] <= iq_valid[q];
                end
                // Invalid slots may prepare payload independently of global
                // rename/flush control; the chosen slot becomes valid on dispatch.
                if (!iq_valid[q]) begin
                    iq_load_address[q] <= rename_load_address;
                    iq_rob[q] <= rob_tail;
                    iq_payload[q] <= {dispatch_op, dec_has_dst ? free_index : {PW{1'b0}},
                        dec_funct3, fetch_buffer_error ? FAULT_FETCH : dec_illegal ? FAULT_ILLEGAL : FAULT_NONE,
                        fetch_buffer_pc, dec_imm, dec_use_imm, fetch_predicted};
                    iq_src1[q] <= dispatch_src1;
                    iq_src2[q] <= dispatch_src2;
                    iq_ready1[q] <= prf_ready[dispatch_src1] || (wb_valid && wb_dst == dispatch_src1)
                                  || (ex_wb_valid && issue_dst == dispatch_src1) || (second_wb && second_dst == dispatch_src1);
                    iq_ready2[q] <= prf_ready[dispatch_src2] || (wb_valid && wb_dst == dispatch_src2)
                                  || (ex_wb_valid && issue_dst == dispatch_src2) || (second_wb && second_dst == dispatch_src2);
                    iq_kind[q] <= dispatch_op == OP_LOAD ? 2'd1 : dispatch_op == OP_MULDIV ? 2'd2 : 2'd0;
                    iq_stores[q] <= rob_is_store & ~retiring_store;
                    if (RENAME_WIDTH == 2 && iq_free2_index == QW'(q) && iq_free2_found) begin
                        iq_load_address[q] <= rename2_load_address;
                        iq_rob[q] <= tail2_index;
                        iq_payload[q] <= {dec2_op, dec2_has_dst ? free2_index : PW'(0),
                            dec2_funct3, FAULT_NONE, fetch2_pc, dec2_imm, dec2_use_imm, fetch2_prediction};
                        iq_src1[q] <= dispatch2_src1;
                        iq_src2[q] <= dispatch2_src2;
                        iq_ready1[q] <= !dec2_dependency1 && (prf_ready[dispatch2_src1]
                            || (wb_valid && wb_dst == dispatch2_src1) || (ex_wb_valid && issue_dst == dispatch2_src1)
                            || (second_wb && second_dst == dispatch2_src1));
                        iq_ready2[q] <= !dec2_dependency2 && (prf_ready[dispatch2_src2]
                            || (wb_valid && wb_dst == dispatch2_src2) || (ex_wb_valid && issue_dst == dispatch2_src2)
                            || (second_wb && second_dst == dispatch2_src2));
                        iq_kind[q] <= dec2_op == OP_LOAD ? 2'd1 : dec2_op == OP_MULDIV ? 2'd2 : 2'd0;
                        iq_stores[q] <= (rob_is_store & ~retiring_store)
                            | (({{(ROB_DEPTH-1){1'b0}}, 1'b1} << rob_tail)
                                & {ROB_DEPTH{dispatch_op == OP_STORE}});
                    end
                end
            end
        end
