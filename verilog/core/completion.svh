// MDU instance and parallel Load/MDU/ALU completion arbitration.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 1113-1151.

`ifdef SYNTHESIS
`line 1112 "cpu_core.sv" 0
`endif
    muldiv_unit mdu (
        .clock(clock), .reset(reset), .flush(flush && (EARLY_RECOVERY == 0 || recovery_kill[mdu_rob])),
        .req_valid(mdu_req_valid), .req_ready(),
        .req_available(mdu_req_available), .result_pending(mdu_result_pending),
        .operation(issue_funct3), .operand_a(issue_a), .operand_b(issue_b),
        .result_valid(mdu_result_valid), .result_ready(mdu_result_ready), .result(mdu_result)
    );

    always_comb begin
        // Data selection and prospective wakeup are local resource signals.
        // Cancellation gates only real writes/selects, not invalid EX payload.
        wb_available = 1'b0;
        wb_rob = PARALLEL_COMPLETION != 0 ? mdu_rob : issue_rob;
        wb_dst = PARALLEL_COMPLETION != 0 ? mdu_dst : issue_dst;
        wb_value = PARALLEL_COMPLETION != 0 ? mdu_result : issue_value;
        wb_fault = PARALLEL_COMPLETION != 0 ? FAULT_NONE : issue_fault;
        if (mem_completion_pending) begin
            wb_available = 1'b1;
            wb_rob = mem_rob;
            wb_dst = mem_dst;
            wb_value = load_value;
            wb_fault = d_rsp_error ? FAULT_LOAD : FAULT_NONE;
        end else if (mdu_result_pending) begin
            wb_available = 1'b1;
            wb_rob = mdu_rob;
            wb_dst = mdu_dst;
            wb_value = mdu_result;
            wb_fault = FAULT_NONE;
        end else if (PARALLEL_COMPLETION == 0 && ex_valid && execute_resources_ready && issue_simple) begin
            wb_available = 1'b1;
        end
        // Parallel mode gives ordinary EX a dedicated completion port. Its
        // wakeup and data no longer depend on the memory/MDU arbiter at all.
        // Distinct live destinations cannot alias in the renamed PRF.
        ex_wb_available = PARALLEL_COMPLETION != 0 && ex_valid && issue_simple;
        ex_wb_valid = ex_wb_available && !reset && !halted && !flush;
        wb_valid = wb_available && !reset && !halted && !flush;
    end

