// Simulation-only instruction tracing and architectural invariants.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 1594-1924.

`ifdef SYNTHESIS
`line 1593 "cpu_core.sv" 0
`endif
`ifndef SYNTHESIS
    // Debug-only identities never affect architectural execution or synthesis.
    logic [63:0] trace_cycle, trace_next_id, trace_retired;
    logic [63:0] trace_mq_id [0:MEM_QUEUE_DEPTH-1];
    logic [31:0] trace_mq_pc [0:MEM_QUEUE_DEPTH-1], trace_mq_insn [0:MEM_QUEUE_DEPTH-1];
    wire [63:0] trace_mem_id = trace_mq_id[mq_head];
    wire [31:0] trace_mem_pc = trace_mq_pc[mq_head];
    logic [31:0] trace_recovery_pc;
    logic [63:0] trace_recovery_id;
    logic [63:0] trace_id [0:ROB_DEPTH-1];
    integer t;
    initial begin
        if (ROB_DEPTH < 2 || PRF_SIZE < 33 || IQ_DEPTH < 1 || LSQ_DEPTH < 1
            || LSQ_DEPTH > ROB_DEPTH || (ISSUE_WIDTH != 1 && ISSUE_WIDTH != 2)
            || (RENAME_WIDTH != 1 && RENAME_WIDTH != 2) || (COMMIT_WIDTH != 1 && COMMIT_WIDTH != 2)
            || (FETCH_WIDTH != 1 && FETCH_WIDTH != 2) || MEM_QUEUE_DEPTH < 1 || BRANCH_CHECKPOINTS < 1)
            $fatal(1, "Unsupported core parameters");
    end
    always @(posedge clock) begin
        if (reset) begin
            trace_cycle <= 0;
            trace_next_id <= 0;
            trace_retired <= 0;
            trace_recovery_id <= 0;
            trace_recovery_pc <= 0;
            for (t = 0; t < ROB_DEPTH; t = t + 1) trace_id[t] <= 0;
        end else begin
            trace_cycle <= trace_cycle + 1;
            if (TRACE != 0 && trace_cycle == 0)
                $display("CPU_TRACE CONFIG id=0 cycle=0 pc=00000000 early_recovery=%0d dual_wb=%0d version=7 select_width=%0d rename_width=%0d commit_width=%0d checkpoints=%0d select_load=%0d execute_redirect=%0d",
                         EARLY_RECOVERY != 0, PARALLEL_COMPLETION != 0, ISSUE_WIDTH, RENAME_WIDTH,
                         COMMIT_WIDTH, BRANCH_CHECKPOINTS, SELECT_LOAD, EXECUTE_REDIRECT);
            if (dispatch) begin
                trace_id[rob_tail] <= trace_next_id;
                trace_next_id <= trace_next_id + 1;
                if (TRACE != 0)
                    $display("CPU_TRACE DISPATCH id=%0d cycle=%0d pc=%08x insn=%08x rd=%0d pdst=%0d slot=%0d",
                             trace_next_id, trace_cycle, fetch_buffer_pc, fetch_buffer_insn,
                             dec_has_dst ? dec_rd : 5'b0, dec_has_dst ? free_index : {PW{1'b0}}, rob_tail);
            end
            if (dispatch2) begin
                trace_id[tail2_index] <= trace_next_id + 1;
                trace_next_id <= trace_next_id + 2;
                if (TRACE != 0)
                    $display("CPU_TRACE DISPATCH id=%0d cycle=%0d pc=%08x insn=%08x rd=%0d pdst=%0d slot=%0d",
                        trace_next_id + 1, trace_cycle, fetch2_pc, fetch2_insn,
                        dec2_has_dst ? dec2_rd : 5'b0, dec2_has_dst ? free2_index : PW'(0), tail2_index);
            end
            if (TRACE != 0 && select_fire)
                $display("CPU_TRACE SELECT id=%0d cycle=%0d pc=%08x insn=%08x lane=0 fast=%0d",
                    trace_id[selected_rob], trace_cycle, selected_pc, rob_insn[selected_rob], early_load);
            if (TRACE != 0 && second_select)
                $display("CPU_TRACE SELECT id=%0d cycle=%0d pc=%08x insn=%08x lane=1 fast=0",
                    trace_id[second_selected_rob], trace_cycle, rob_pc[second_selected_rob], rob_insn[second_selected_rob]);
            if (TRACE != 0 && !halted && !flush && ex_valid && issue_op == OP_LOAD && !execute_resources_ready)
                $display("CPU_TRACE LOAD_RETRY id=%0d cycle=%0d pc=%08x hazard=%0d space=%0d",
                    trace_id[issue_rob], trace_cycle, issue_pc, load_data_hazard, mem_space);
            if (TRACE != 0 && flush && EARLY_RECOVERY != 0 && ex_valid && !recovery_kill[issue_rob])
                $display("CPU_TRACE EX_KEEP id=%0d cycle=%0d pc=%08x insn=%08x",
                    trace_id[issue_rob], trace_cycle, issue_pc, rob_insn[issue_rob]);
            if (TRACE != 0 && early_load)
                $display("CPU_TRACE ISSUE id=%0d cycle=%0d pc=%08x insn=%08x",
                    trace_id[selected_rob], trace_cycle, selected_pc, rob_insn[selected_rob]);
            if (TRACE != 0 && issue_valid)
                $display("CPU_TRACE ISSUE id=%0d cycle=%0d pc=%08x insn=%08x",
                         trace_id[issue_rob], trace_cycle, rob_pc[issue_rob], rob_insn[issue_rob]);
            if (TRACE != 0 && second_wb) begin
                $display("CPU_TRACE ISSUE id=%0d cycle=%0d pc=%08x insn=%08x", trace_id[second_rob], trace_cycle, second_pc, rob_insn[second_rob]);
                $display("CPU_TRACE COMPLETE id=%0d cycle=%0d pc=%08x insn=%08x", trace_id[second_rob], trace_cycle, second_pc, rob_insn[second_rob]);
                if (wb_valid) $display("CPU_TRACE WB_PAIR id=%0d cycle=%0d pc=%08x load_id=%0d ex_id=%0d memory=%0d",
                    trace_id[second_rob], trace_cycle, second_pc, trace_id[wb_rob], trace_id[second_rob],
                    mem_response && !mem_write && !mem_killed);
            end
            if (TRACE != 0 && early_detect)
                $display("CPU_TRACE EARLY_FETCH id=%0d cycle=%0d pc=%08x target=%08x prev_id=%0d override=%0d",
                         trace_id[branch_rob], trace_cycle, branch_pc, branch_target,
                         early_pending ? trace_id[early_rob] : 64'b0, early_pending);
            if (TRACE != 0 && EARLY_FETCH != 0 && branch_valid
                && branch_fault == FAULT_NONE && branch_redirect && commit_fire && head_redirect)
                $display("CPU_TRACE EARLY_BLOCK id=%0d cycle=%0d pc=%08x head_id=%0d",
                         trace_id[branch_rob], trace_cycle, branch_pc, trace_id[rob_head]);
            if (TRACE != 0 && !flush && !halted && ex_valid && issue_simple
                && !issue_valid && (load_completion || mdu_result_valid))
                $display("CPU_TRACE WB_STALL id=%0d cycle=%0d pc=%08x source=%0d",
                         trace_id[issue_rob], trace_cycle, issue_pc, load_completion ? 1 : 2);
            if (TRACE != 0 && dispatch &&
                ((wb_valid && wb_dst != 0 && (dispatch_src1 == wb_dst || dispatch_src2 == wb_dst)) ||
                 (ex_wb_valid && issue_dst != 0 && (dispatch_src1 == issue_dst || dispatch_src2 == issue_dst)) ||
                 (second_wb && second_dst != 0 && (dispatch_src1 == second_dst || dispatch_src2 == second_dst))))
                $display("CPU_TRACE RENAME_BYPASS id=%0d cycle=%0d pc=%08x source=%0d",
                    trace_next_id, trace_cycle, fetch_buffer_pc,
                    (((wb_valid && wb_dst != 0 && dispatch_src1 == wb_dst) ||
                      (ex_wb_valid && issue_dst != 0 && dispatch_src1 == issue_dst) ||
                      (second_wb && second_dst != 0 && dispatch_src1 == second_dst)) ? 1 : 0) +
                    (((wb_valid && wb_dst != 0 && dispatch_src2 == wb_dst) ||
                      (ex_wb_valid && issue_dst != 0 && dispatch_src2 == issue_dst) ||
                      (second_wb && second_dst != 0 && dispatch_src2 == second_dst)) ? 2 : 0));
            if (TRACE != 0 && dispatch2 &&
                ((wb_valid && wb_dst != 0 && (dispatch2_src1 == wb_dst || dispatch2_src2 == wb_dst)) ||
                 (ex_wb_valid && issue_dst != 0 && (dispatch2_src1 == issue_dst || dispatch2_src2 == issue_dst)) ||
                 (second_wb && second_dst != 0 && (dispatch2_src1 == second_dst || dispatch2_src2 == second_dst))))
                $display("CPU_TRACE RENAME_BYPASS id=%0d cycle=%0d pc=%08x source=%0d",
                    trace_next_id + 1, trace_cycle, fetch2_pc,
                    (((wb_valid && wb_dst != 0 && dispatch2_src1 == wb_dst) ||
                      (ex_wb_valid && issue_dst != 0 && dispatch2_src1 == issue_dst) ||
                      (second_wb && second_dst != 0 && dispatch2_src1 == second_dst)) ? 1 : 0) +
                    (((wb_valid && wb_dst != 0 && dispatch2_src2 == wb_dst) ||
                      (ex_wb_valid && issue_dst != 0 && dispatch2_src2 == issue_dst) ||
                      (second_wb && second_dst != 0 && dispatch2_src2 == second_dst)) ? 2 : 0));
            if (TRACE != 0 && d_req_valid && d_req_ready)
                $display("CPU_TRACE MEM_REQUEST id=%0d cycle=%0d pc=%08x write=%0d addr=%08x killed=%0d",
                         load_request_bypass ? trace_id[load_rob] : trace_mq_id[mq_send], trace_cycle,
                         load_request_bypass ? rob_pc[load_rob] : trace_mq_pc[mq_send],
                         d_req_write, d_req_addr, !load_request_bypass && mq_killed[mq_send]);
            if (TRACE != 0 && mem_response)
                $display("CPU_TRACE MEM_RESPONSE id=%0d cycle=%0d pc=%08x write=%0d killed=%0d",
                         trace_mem_id, trace_cycle, trace_mem_pc, mem_write, mem_killed || (flush && !mq_committed[mq_head]));
            if (TRACE != 0 && ((commit_fire && head_is_store) || (commit2 && head2_op == OP_STORE)))
                $display("CPU_TRACE STORE_RETIRE id=%0d cycle=%0d pc=%08x",
                         trace_id[selected_store_rob], trace_cycle, selected_store_pc);
            if (TRACE != 0 && wb_valid)
                $display("CPU_TRACE COMPLETE id=%0d cycle=%0d pc=%08x insn=%08x",
                         trace_id[wb_rob], trace_cycle, rob_pc[wb_rob], rob_insn[wb_rob]);
            if (TRACE != 0 && ex_wb_valid) begin
                $display("CPU_TRACE COMPLETE id=%0d cycle=%0d pc=%08x insn=%08x",
                         trace_id[issue_rob], trace_cycle, issue_pc, rob_insn[issue_rob]);
                if (wb_valid) $display("CPU_TRACE WB_PAIR id=%0d cycle=%0d pc=%08x load_id=%0d ex_id=%0d memory=%0d",
                         trace_id[issue_rob], trace_cycle, issue_pc, trace_id[wb_rob], trace_id[issue_rob],
                         mem_response && !mem_write && !mem_killed);
            end
            if (mem_enqueue) begin
                trace_mq_id[mq_tail] <= trace_id[load_enqueue ? load_rob : selected_store_rob];
                trace_mq_pc[mq_tail] <= rob_pc[load_enqueue ? load_rob : selected_store_rob];
                trace_mq_insn[mq_tail] <= rob_insn[load_enqueue ? load_rob : selected_store_rob];
                if (TRACE != 0 && load_enqueue)
                    $display("CPU_TRACE LOAD_QUEUE id=%0d cycle=%0d pc=%08x mask=%01x depth=%0d addr=%08x data=%08x fast=%0d",
                             trace_id[load_rob], trace_cycle, rob_pc[load_rob], forward_mask, mq_count,
                             {load_address[31:2], 2'b0}, forward_data, early_load);
            end
            if (load_enqueue && store_start) begin
                trace_mq_id[mq_store_tail] <= trace_id[selected_store_rob];
                trace_mq_pc[mq_store_tail] <= selected_store_pc;
                trace_mq_insn[mq_store_tail] <= selected_store_insn;
                if (TRACE != 0) $display("CPU_TRACE MEM_PAIR id=%0d cycle=%0d pc=%08x load_id=%0d store_id=%0d",
                    trace_id[selected_store_rob], trace_cycle, selected_store_pc, trace_id[load_rob], trace_id[selected_store_rob]);
            end
            if (EARLY_RECOVERY == 0 && commit_fire && head_redirect) begin
                trace_recovery_id <= trace_id[rob_head];
                trace_recovery_pc <= head_pc;
            end
            if (EARLY_RECOVERY != 0 && early_detect) begin
                trace_recovery_id <= trace_id[branch_rob];
                trace_recovery_pc <= branch_pc;
            end
            if (TRACE != 0 && flush)
                $display("CPU_TRACE FLUSH id=%0d cycle=%0d pc=%08x target=%08x load_pending=%0d prepared=%0d selective=%0d head_id=%0d kept=%0d killed=%0d",
                         trace_recovery_id, trace_cycle, trace_recovery_pc, recovery_pc,
                         mq_count != 0 && !(mq_count == 1 && mem_response), recovery_prepared, EARLY_RECOVERY != 0, trace_id[rob_head],
                         EARLY_RECOVERY != 0 ? recovery_count : 0,
                         EARLY_RECOVERY != 0 ? rob_count - recovery_count : rob_count);
            if (TRACE != 0 && flush && EARLY_RECOVERY != 0) begin
                if (mem_completion_pending && !recovery_kill[mem_rob])
                    $display("CPU_TRACE RECOVERY_HOLD id=%0d cycle=%0d pc=%08x source=1",
                             trace_mem_id, trace_cycle, trace_mem_pc);
                if (mdu_result_pending && !recovery_kill[mdu_rob])
                    $display("CPU_TRACE RECOVERY_HOLD id=%0d cycle=%0d pc=%08x source=2",
                             trace_id[mdu_rob], trace_cycle, rob_pc[mdu_rob]);
            end
            if (TRACE != 0 && flush && !mdu_req_available
                && (EARLY_RECOVERY == 0 || recovery_kill[mdu_rob]))
                $display("CPU_TRACE DROP_MDU id=%0d cycle=%0d pc=%08x",
                         trace_id[mdu_rob], trace_cycle, rob_pc[mdu_rob]);
            if (TRACE != 0 && mem_response && !mem_write && (mem_killed || flush))
                $display("CPU_TRACE DROP_LOAD id=%0d cycle=%0d pc=%08x",
                         trace_mem_id, trace_cycle, trace_mem_pc);
            // RAM stores retire into the persistent queue. MMIO remains at
            // the ROB head until its response; trace its irrevocable request
            // so exit MMIO is included before the harness ends at B.
            if (store_start && store_bufferable && !store_select_second) begin
                if (TRACE != 0)
                    $display("CPU_TRACE COMMIT seq=%0d id=%0d cycle=%0d pc=%08x insn=%08x rd=0 value=00000000 store=1 addr=%08x data=%08x strb=%01x",
                             trace_retired, trace_id[rob_head], trace_cycle,
                             head_pc, head_insn, head_addr, head_data, head_strb);
                trace_retired <= trace_retired + 1;
            end else if (d_req_valid && d_req_ready && d_req_write && !mq_committed[mq_send]) begin
                if (TRACE != 0)
                    $display("CPU_TRACE COMMIT seq=%0d id=%0d cycle=%0d pc=%08x insn=%08x rd=0 value=00000000 store=1 addr=%08x data=%08x strb=%01x",
                             trace_retired, trace_mq_id[mq_send], trace_cycle,
                             trace_mq_pc[mq_send], trace_mq_insn[mq_send], d_req_addr, d_req_wdata, d_req_wstrb);
                trace_retired <= trace_retired + 1;
            end else if (commit_fire && head_op != OP_STORE) begin
                if (TRACE != 0)
                    $display("CPU_TRACE COMMIT seq=%0d id=%0d cycle=%0d pc=%08x insn=%08x rd=%0d value=%08x store=0 addr=00000000 data=00000000 strb=0",
                             trace_retired, trace_id[rob_head], trace_cycle,
                             head_pc, head_insn, head_rd,
                             head_rd == 0 ? 32'b0 : prf[head_dst]);
                trace_retired <= trace_retired + 1;
            end
            if (commit2) begin
                if (TRACE != 0) begin
                    if (head2_op == OP_STORE)
                        $display("CPU_TRACE COMMIT seq=%0d id=%0d cycle=%0d pc=%08x insn=%08x rd=0 value=00000000 store=1 addr=%08x data=%08x strb=%01x",
                            trace_retired + 1, trace_id[head2_index], trace_cycle, head2_pc, head2_insn,
                            head2_addr, head2_data, head2_strb);
                    else
                        $display("CPU_TRACE COMMIT seq=%0d id=%0d cycle=%0d pc=%08x insn=%08x rd=%0d value=%08x store=0 addr=00000000 data=00000000 strb=0",
                            trace_retired + 1, trace_id[head2_index], trace_cycle, head2_pc, head2_insn,
                            head2_rd, head2_rd == 0 ? 32'b0 : prf[head2_dst]);
                end
                trace_retired <= trace_retired + 2;
            end
            if (!halted) begin
                if (dispatch2) begin
                    assert (dispatch && iq_free_index != iq_free2_index && rob_tail != tail2_index);
                    assert (!dec_has_dst || !dec2_has_dst || free_index != free2_index);
                end
                if (commit2) assert (commit_fire && rob_count >= 2 && (head2_op != OP_STORE || (store_start && store_select_second && store_bufferable)) && !head2_redirect && !(head_control && head2_control));
                assert ($onehot0(grant) && $onehot0(second_grant));
                if (frontend_redirect_valid)
                    assert (frontend_redirect_pc == (DIRECT_EXECUTE_REDIRECT && early_detect
                        ? branch_target : flush && !recovery_prepared ? recovery_pc : early_target));
                assert (execute_slot_ready == (!ex_valid || execute_resources_ready || issue_op == OP_LOAD));
                assert ($onehot0(primary_grant));
                for (integer q = 0; q < IQ_DEPTH; q = q + 1) if (iq_valid[q]) begin
                    // Loads carry x0 as their unused second source. Make the
                    // invariant explicit while bypassing that wakeup network.
                    if (iq_payload[q][IQ_PAYLOAD_BITS-1 -: 5] == OP_LOAD)
                        assert (iq_src2[q] == 0 && iq_ready2[q]);
                    if (iq_payload[q][IQ_PAYLOAD_BITS-1 -: 5] == OP_LOAD && iq_ready1[q])
                        assert (iq_load_address[q] == prf[iq_src1[q]]
                            + iq_payload[q][IQ_IMMEDIATE_LSB +: 32]);
                    assert (mem_match1[q] == (mem_dst == iq_src1[q]));
                    assert (mem_match2[q] == (mem_dst == iq_src2[q]));
                    assert (wb_match1[q] == (wb_available && wb_dst == iq_src1[q]));
                    assert (wb_match2[q] == (wb_available && wb_dst == iq_src2[q]));
                end
                if (!TRAIN_EARLY && ((commit_fire && head_control) || retire_control_second))
                    assert (train_second_payload == retire_control_second);
                if (|primary_grant && mem_space) begin
                    assert (primary_grant == grant && primary_payload == selected_payload);
                    assert (primary_a == selected_a && primary_rob == selected_rob);
                    assert (primary_stores == selected_stores);
                    assert (selected_address == selected_a + selected_imm);
                end
                if (|primary_grant) begin
                    assert (primary_prf_value == prf[primary_src1]);
                    assert (primary_imm == primary_load_immediate);
                end
                if (early_load) assert (select_fire && selected_op == OP_LOAD);
                if (load_enqueue && ex_valid && issue_op == OP_LOAD) begin
                    assert (!load_payload_early && !early_load);
                    assert (load_rob == issue_rob && load_address == issue_address);
                end
                if (load_enqueue) begin
                    // Early Loads are RAM-only. An uncached EX Load waits
                    // for every older Store to retire, so it cannot forward.
                    // Store RAM classification is stable before the AGU; the
                    // late upper carry bits need not reach each byte selector.
                    assert (load_address[31:28] == 0 || load_stores == 0);
                    for (integer b = 0; b < 4; b = b + 1)
                        for (integer r = 0; r < ROB_DEPTH; r = r + 1)
                            assert (forward_match[b][r] == (load_stores[r] && rob_valid[r] && rob_done[r]
                                && rob_fault[r] == FAULT_NONE && rob_strb[r][b]
                                && rob_addr[r] == {load_address[31:2],2'b0}));
                end
                if (d_req_valid && mq_unsent != 0) begin
                    assert (!load_request_payload && !load_request_bypass);
                    assert ({d_req_write,d_req_addr,d_req_wdata,d_req_wstrb}
                        == {mq_write[mq_send],mq_addr[mq_send],mq_data[mq_send],mq_strb[mq_send]});
                end
                if (second_wb) begin
                    assert (rob_valid[second_rob] && !rob_done[second_rob] && rob_dst[second_rob] == second_dst);
                    assert (!wb_valid || wb_rob != second_rob);
                    assert (!ex_wb_valid || issue_rob != second_rob);
                end
                if (flush && EARLY_RECOVERY != 0) begin
                    assert (checkpoint_valid[recovery_checkpoint]);
                    assert (checkpoint_owner[recovery_checkpoint] == recovery_rob);
                end
                assert (commit_register == (commit_fire && head_rd != 0));
                if (load_enqueue && store_start) begin
                    assert (PARALLEL_STORE_ENQUEUE != 0 && store_bufferable);
                    assert (mq_store_tail != mq_tail && !mq_valid[mq_store_tail]);
                end
                if (load_request_bypass) begin
                    assert (load_enqueue && mem_enqueue && mq_unsent == 0 && mq_send == mq_tail);
                    assert (!d_req_write && load_address[31:28] == 0);
                    assert (load_request_payload && d_req_addr == {load_address[31:2],2'b0});
                end
                if (mem_enqueue) assert (load_available == load_enqueue);
                if (mem_space) assert (!mq_valid[mq_tail]);
                assert (mq_count <= MCW'(MEM_QUEUE_DEPTH) && mq_unsent <= mq_count);
                assert (mq_head_onehot == ({{(MEM_QUEUE_DEPTH-1){1'b0}}, 1'b1} << mq_head));
                assert ({mem_write, mem_killed, mem_committed, mem_rob, mem_dst,
                         mem_forward_mask, mem_forward_data, mem_offset, mem_funct3}
                    == {mq_write[mq_head], mq_killed[mq_head], mq_committed[mq_head],
                        mq_rob[mq_head], mq_dst[mq_head], mq_mask[mq_head],
                        mq_forward[mq_head], mq_offset[mq_head], mq_funct3[mq_head]});
                for (integer q = 0; q < IQ_DEPTH; q = q + 1)
                    if (iq_valid[q] && iq_kind[q] == 1)
                        for (integer r = 0; r < ROB_DEPTH; r = r + 1)
                            if (rob_valid[r] && rob_is_store[r] && older(RW'(r), iq_rob[q], rob_head))
                                assert (iq_stores[q][r]);
                assert (head_onehot == ({{(ROB_DEPTH-1){1'b0}}, 1'b1} << rob_head));
                assert (rat[0] == 0 && rrat[0] == 0 && prf[0] == 0 && prf_ready[0] && !free_regs[0]);
                assert (int'(rob_count) <= ROB_DEPTH && int'(lsq_count) <= LSQ_DEPTH);
                if (early_load) assert (rob_valid[selected_rob] && !rob_done[selected_rob]);
                if (issue_valid) assert (rob_valid[issue_rob] && !rob_done[issue_rob]);
                if (wb_valid) assert (rob_valid[wb_rob] && rob_dst[wb_rob] == wb_dst);
                if (ex_wb_valid) begin
                    assert (rob_valid[issue_rob] && rob_dst[issue_rob] == issue_dst);
                    if (wb_valid) assert (wb_rob != issue_rob);
                    if (wb_valid) assert (wb_dst == 0 || issue_dst == 0 || wb_dst != issue_dst);
                end
                for (integer m = 0; m < MEM_QUEUE_DEPTH; m = m + 1)
                    if (flush && mq_valid[m] && !mq_committed[m]
                        && (EARLY_RECOVERY == 0 || recovery_kill[mq_rob[m]])) assert (!mq_write[m]);
                if (d_req_valid && d_req_write) begin
                    assert (!mq_killed[mq_send]);
                    if (!mq_committed[mq_send]) assert (mq_rob[mq_send] == rob_head);
                end
                if (mem_response && mem_write && mq_committed[mq_head] && d_rsp_error)
                    $fatal(1, "CPU fault=%0d pc=%08x instruction=%08x buffered_store=1",
                           FAULT_STORE, trace_mq_pc[mq_head], trace_mq_insn[mq_head]);
                if (!flush && rob_count != 0 && head_done && head_fault != FAULT_NONE)
                    $fatal(1, "CPU fault=%0d pc=%08x instruction=%08x",
                           head_fault, head_pc, head_insn);
            end
        end
    end
`endif
