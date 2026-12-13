// IQ wakeup, age selection and primary-lane operand selection.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 781-898.

`ifdef SYNTHESIS
`line 780 "cpu_core.sv" 0
`endif
    // Readiness is broadcast into the IQ; each load snapshots older store
    // slots at rename. A retired store clears its bit before that slot is reused.
    always_comb begin
        candidate = '0;
        grant = '0;
        for (integer q = 0; q < IQ_DEPTH; q = q + 1) begin
            // Reuse local wakeup comparisons for operand bypass. Do not turn
            // the grant back into a binary register number and compare again.
            // Compare registered destination identities before the late Load
            // response arbitration. Selecting a binary destination first
            // serializes its mux and the wakeup equality comparators.
            iq_nonzero1[q] = iq_src1[q] != 0;
            iq_nonzero2[q] = iq_src2[q] != 0;
            mem_match1[q] = 0;
            mem_match2[q] = 0;
            for (integer m = 0; m < MEM_QUEUE_DEPTH; m = m + 1) begin
                mem_match1[q] |= mq_head_onehot[m] && mq_dst[m] == iq_src1[q];
                mem_match2[q] |= mq_head_onehot[m] && mq_dst[m] == iq_src2[q];
            end
            if (PARALLEL_COMPLETION != 0) begin
                wb_match1[q] = (mem_completion_pending && mem_match1[q])
                    || (!mem_completion_pending && mdu_result_pending && mdu_dst == iq_src1[q]);
                wb_match2[q] = (mem_completion_pending && mem_match2[q])
                    || (!mem_completion_pending && mdu_result_pending && mdu_dst == iq_src2[q]);
            end else begin
                wb_match1[q] = wb_available && wb_dst == iq_src1[q];
                wb_match2[q] = wb_available && wb_dst == iq_src2[q];
            end
            ex_match1[q] = ex_wb_available && issue_dst == iq_src1[q];
            ex_match2[q] = ex_wb_available && issue_dst == iq_src2[q];
            second_match1[q] = second_valid && second_dst != 0 && second_dst == iq_src1[q];
            second_match2[q] = second_valid && second_dst != 0 && second_dst == iq_src2[q];
            candidate[q] = iq_valid[q]
                && !(ex_valid && issue_op == OP_LOAD && iq_rob[q] == issue_rob)
                && (iq_ready1[q] || wb_match1[q] || ex_match1[q] || second_match1[q])
                && (iq_payload[q][IQ_PAYLOAD_BITS-1 -: 5] == OP_STORE
                    || iq_payload[q][IQ_PAYLOAD_BITS-1 -: 5] == OP_LOAD
                    || iq_ready2[q] || wb_match2[q] || ex_match2[q] || second_match2[q]);
            if (iq_kind[q] == 1)
                // Select on the old context's response cycle. Operands enter
                // EX at that edge, after the LSU context has become free.
                candidate[q] = candidate[q] && !(|(iq_stores[q] & ~rob_store_address_ready));
            if (iq_kind[q] == 2)
                candidate[q] = candidate[q] && mdu_req_available
                             && !(ex_valid && issue_op == OP_MULDIV);
            // Queue credit decides admission, not the prospective address.
            // If credit exists these masks are identical; otherwise no early
            // Load can be accepted and its prepared payload is irrelevant.
            address_candidate[q] = candidate[q];
            if (iq_kind[q] == 1) candidate[q] = candidate[q] && mem_space;
        end
        for (integer q = 0; q < IQ_DEPTH; q = q + 1) begin
            integer_candidate[q] = ISSUE_WIDTH == 2 && candidate[q]
                && iq_payload[q][IQ_PAYLOAD_BITS-1 -: 5] <= OP_AUIPC;
            branch_candidate[q] = ISSUE_WIDTH == 2 && candidate[q]
                && (iq_payload[q][IQ_PAYLOAD_BITS-1 -: 5] == OP_BRANCH
                    || iq_payload[q][IQ_PAYLOAD_BITS-1 -: 5] == OP_JAL
                    || iq_payload[q][IQ_PAYLOAD_BITS-1 -: 5] == OP_JALR);
            if (integer_candidate[q] || branch_candidate[q]) candidate[q] = 0;
            if (ISSUE_WIDTH == 2 && iq_payload[q][IQ_PAYLOAD_BITS-1 -: 5] <= OP_BRANCH)
                address_candidate[q] = 0;
        end
        second_candidate = |branch_candidate ? branch_candidate : integer_candidate;
        // Pairwise age comparisons avoid a serial best-age priority chain.
        for (integer q = 0; q < IQ_DEPTH; q = q + 1) begin
            // Only a Load consumes this preparation path. Older Store/MDU
            // candidates still suppress it, exactly as on the execution lane.
            // Their payloads need not drive the early address arithmetic.
            primary_grant[q] = address_candidate[q]
                && iq_payload[q][IQ_PAYLOAD_BITS-1 -: 5] == OP_LOAD;
            grant[q] = candidate[q];
            for (integer k = 0; k < IQ_DEPTH; k = k + 1)
                if (address_candidate[k] && iq_older[k][q]) primary_grant[q] = 1'b0;
            for (integer k = 0; k < IQ_DEPTH; k = k + 1)
                if (candidate[k] && iq_older[k][q]) grant[q] = 1'b0;
            // Fill the primary lane with the oldest integer when the branch lane
            // is occupied, otherwise take the second-oldest integer.
            if (ISSUE_WIDTH == 2 && !(|candidate) && integer_candidate[q]) begin
                grant[q] = |branch_candidate ? integer_older_none[q] : integer_older_one[q];
            end
        end
        selected_wb1 = |(grant & wb_match1 & iq_nonzero1);
        selected_wb2 = |(grant & wb_match2 & iq_nonzero2);
        selected_ex1 = issue_dst != 0 && |(grant & ex_match1);
        selected_ex2 = issue_dst != 0 && |(grant & ex_match2);
        selected_payload = '0;
        selected_src1 = 0;
        selected_src2 = 0;
        selected_rob = 0;
        selected_stores = 0;
        primary_payload = 0;
        primary_src1 = 0;
        primary_rob = 0;
        primary_stores = 0;
        selected_address = 0;
        for (integer q = 0; q < IQ_DEPTH; q = q + 1) begin
            selected_payload |= iq_payload[q] & {IQ_PAYLOAD_BITS{grant[q]}};
            selected_src1 |= iq_src1[q] & {PW{grant[q]}};
            selected_src2 |= iq_src2[q] & {PW{grant[q]}};
            selected_rob |= iq_rob[q] & {RW{grant[q]}};
            selected_stores |= iq_stores[q] & {ROB_DEPTH{grant[q]}};
            primary_payload |= iq_payload[q] & {IQ_PAYLOAD_BITS{primary_grant[q]}};
            primary_src1 |= iq_src1[q] & {PW{primary_grant[q]}};
            primary_rob |= iq_rob[q] & {RW{primary_grant[q]}};
            primary_stores |= iq_stores[q] & {ROB_DEPTH{primary_grant[q]}};
            // Address arithmetic overlaps wakeup/age selection. A ready
            // source's address is retained; a same-cycle wakeup uses its
            // prepared bypass address without adding a scheduling cycle.
            selected_address |= iq_effective_address[q] & {32{primary_grant[q]}};
        end
        issue_index = '0;
        for (integer q = 0; q < IQ_DEPTH; q = q + 1)
            issue_index = issue_index | (QW'(q) & {QW{grant[q]}});
        select_found = |grant;
        select_fire = select_found && execute_slot_ready && !reset && !halted && !flush
                   && !(EARLY_RECOVERY != 0 && early_detect);
    end

