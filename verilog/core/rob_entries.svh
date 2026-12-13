// Per-entry ROB allocation, completion, Store state and selective recovery.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 1215-1338.

`ifdef SYNTHESIS
`line 1214 "cpu_core.sv" 0
`endif
        for (genvar r = 0; r < ROB_DEPTH; r = r + 1) begin : reorder_entries
            wire allocate1 = dispatch && rob_tail == RW'(r);
            wire allocate2 = dispatch2 && tail2_index == RW'(r);
            wire allocate = allocate1 || allocate2;
            // The tail slot is unallocated whenever the ROB is not full.
            // Prewrite its payload even while rename is stalled; validity is
            // still set exclusively by dispatch, and flush clears validity.
            wire prepare_payload = rob_count < CW'(ROB_DEPTH) && rob_tail == RW'(r);
            wire retire = (commit_fire && rob_head == RW'(r)) || (commit2 && head2_index == RW'(r));
            wire complete_main = wb_valid && wb_rob == RW'(r);
            wire complete_second = second_wb && second_rob == RW'(r);
            wire complete = complete_main || (ex_wb_valid && issue_rob == RW'(r)) || complete_second;
            wire execute = issue_valid && issue_rob == RW'(r);
            wire store_source_wb = wb_valid && wb_dst != 0 && wb_dst == rob_store_source[r];
            wire store_source_ex = ex_wb_valid && issue_dst != 0 && issue_dst == rob_store_source[r];
            wire store_source_second = second_wb && second_dst != 0 && second_dst == rob_store_source[r];
            wire store_data_capture = rob_valid[r] && rob_is_store[r] && rob_store_address_ready[r] && !rob_done[r]
                && (store_source_wb || store_source_ex || store_source_second);
            wire [31:0] captured_store_data = store_source_wb ? wb_value : store_source_ex ? issue_value : second_result;
            wire [31:0] captured_store_aligned;
            store_byte_align late_store_alignment (
                .value(captured_store_data), .offset(rob_store_offset[r]), .aligned(captured_store_aligned)
            );
            wire store_complete = mem_response && mem_write && !mq_committed[mq_head] && !mem_killed && mem_rob == RW'(r);
`ifndef SYNTHESIS
            always @(posedge clock) if (!reset && !halted && TRACE != 0) begin
                if (execute && issue_op == OP_STORE && issue_fault == FAULT_NONE) begin
                    $display("CPU_TRACE STORE_ADDR id=%0d cycle=%0d pc=%08x addr=%08x strb=%01x ready=%0d psrc=%0d",
                        trace_id[r], trace_cycle, rob_pc[r], {issue_address[31:2], 2'b0},
                        issue_store_strb, issue_store_value_ready, issue_store_source);
                    if (issue_store_value_ready)
                        $display("CPU_TRACE STORE_DATA id=%0d cycle=%0d pc=%08x data=%08x late=0 psrc=%0d",
                            trace_id[r], trace_cycle, rob_pc[r], issue_store_data, issue_store_source);
                end
                if (store_data_capture && !(flush && (EARLY_RECOVERY == 0 || recovery_kill[r])))
                    $display("CPU_TRACE STORE_DATA id=%0d cycle=%0d pc=%08x data=%08x late=1 psrc=%0d",
                        trace_id[r], trace_cycle, rob_pc[r], captured_store_data << {rob_store_offset[r], 3'b000},
                        rob_store_source[r]);
            end
`endif
            always_ff @(posedge clock) begin
                if (reset || (flush && (EARLY_RECOVERY == 0 || recovery_kill[r]))) begin
                    rob_valid[r] <= 1'b0;
                    rob_done[r] <= 1'b0;
                    rob_redirect[r] <= 1'b0;
                    rob_store_done[r] <= 1'b0;
                    rob_store_sent[r] <= 1'b0;
                    rob_is_store[r] <= 1'b0;
                    rob_is_load[r] <= 1'b0;
                    rob_store_address_ready[r] <= 0;
                end else begin
                    if (flush && EARLY_RECOVERY != 0 && recovery_rob == RW'(r)) rob_redirect[r] <= 0;
                    if (retire) begin
                        rob_store_address_ready[r] <= 0;
                        rob_valid[r] <= 1'b0;
                        rob_done[r] <= 1'b0;
                        rob_is_store[r] <= 1'b0;
                        rob_is_load[r] <= 1'b0;
                    end
                    if (allocate) begin
                        rob_store_address_ready[r] <= 0;
                        rob_valid[r] <= 1'b1;
                        rob_done[r] <= 1'b0;
                        rob_redirect[r] <= 1'b0;
                        rob_store_done[r] <= 1'b0;
                        rob_store_sent[r] <= 1'b0;
                        rob_is_store[r] <= (allocate1 && dispatch_op == OP_STORE) || (allocate2 && dec2_op == OP_STORE);
                        rob_is_load[r] <= (allocate1 && dispatch_op == OP_LOAD) || (allocate2 && dec2_op == OP_LOAD);
                    end
                    if (execute && issue_op == OP_STORE && issue_fault == FAULT_NONE) begin
                        rob_store_address_ready[r] <= 1;
                        rob_done[r] <= issue_store_value_ready;
                    end
                    if (store_data_capture) rob_done[r] <= 1;
                    if (execute && issue_simple) rob_redirect[r] <= issue_redirect && issue_fault == FAULT_NONE;
                    if (complete_second && second_control)
                        rob_redirect[r] <= second_target != second_prediction && second_fault == FAULT_NONE;
                    if (complete) rob_done[r] <= 1'b1;
                    if (store_start && selected_store_rob == RW'(r)) rob_store_sent[r] <= 1'b1;
                    if (store_complete) rob_store_done[r] <= 1'b1;
                end
                if (prepare_payload) begin
                    rob_checkpoint[r] <= checkpoint_index;
                    rob_pc[r] <= fetch_buffer_pc;
                    rob_insn[r] <= fetch_buffer_insn;
                    rob_op[r] <= dispatch_op;
                    rob_rd[r] <= dec_has_dst ? dec_rd : 5'b0;
                    rob_dst[r] <= dec_has_dst ? free_index : {PW{1'b0}};
                    rob_old[r] <= dec_has_dst ? rat[dec_rd] : {PW{1'b0}};
                    rob_fault[r] <= fetch_buffer_error ? FAULT_FETCH : dec_illegal ? FAULT_ILLEGAL : FAULT_NONE;
                end
                if (rob_count < CW'(ROB_DEPTH-1) && tail2_index == RW'(r) && RENAME_WIDTH == 2) begin
                    rob_checkpoint[r] <= checkpoint_index;
                    rob_pc[r] <= fetch2_pc;
                    rob_insn[r] <= fetch2_insn;
                    rob_op[r] <= dec2_op;
                    rob_rd[r] <= dec2_has_dst ? dec2_rd : 5'b0;
                    rob_dst[r] <= dec2_has_dst ? free2_index : PW'(0);
                    rob_old[r] <= dec2_has_dst ? dispatch2_old : PW'(0);
                    rob_fault[r] <= FAULT_NONE;
                end
                if (complete) rob_fault[r] <= complete_second ? second_fault : complete_main ? wb_fault : issue_fault;
                if (store_complete && d_rsp_error) rob_fault[r] <= FAULT_STORE;
                if (execute && issue_op == OP_STORE && issue_fault == FAULT_NONE) begin
                    rob_store_source[r] <= issue_store_source;
                    rob_store_offset[r] <= issue_address[1:0];
                    rob_addr[r] <= {issue_address[31:2], 2'b0};
                    rob_data[r] <= issue_store_data;
                    rob_strb[r] <= issue_store_strb;
                end
                if (execute && issue_simple) begin
                    rob_target[r] <= issue_target;
                    rob_branch_dest[r] <= issue_branch_dest;
                    rob_taken[r] <= issue_op != OP_BRANCH || issue_branch_taken;
                end
                if (store_data_capture)
                    rob_data[r] <= captured_store_aligned;
                if (complete_second && second_control) begin
                    rob_target[r] <= second_target;
                    rob_branch_dest[r] <= second_branch_dest;
                    rob_taken[r] <= second_taken;
                end
            end
        end
