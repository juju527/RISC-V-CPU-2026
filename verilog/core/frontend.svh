// Frontend wiring, redirect selection and committed predictor training.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 403-443.

`ifdef SYNTHESIS
`line 402 "cpu_core.sv" 0
`endif
    assign head_control = head_op == OP_BRANCH || head_op == OP_JAL || head_op == OP_JALR;
    assign head2_control = head2_op == OP_BRANCH || head2_op == OP_JAL || head2_op == OP_JALR;
    assign retire_control_second = commit2 && head2_control;
    wire train_second_payload = !head_control && head2_control;
    localparam bit DIRECT_EXECUTE_REDIRECT = EXECUTE_REDIRECT != 0 && EARLY_RECOVERY != 0;
    localparam bit TRAIN_EARLY = TRAIN_EXECUTE != 0 && RAS_DEPTH == 0;
    wire frontend_redirect_valid = (DIRECT_EXECUTE_REDIRECT && early_detect)
        || early_pulse || (flush && !recovery_prepared);
    // Recovery owns its registered payload. Otherwise a direct redirect can
    // only belong to the executing branch; prepare its target before the
    // target/prediction comparison authorizes the redirect.
    wire [31:0] frontend_redirect_pc = DIRECT_EXECUTE_REDIRECT
        ? (flush ? recovery_pc : branch_target)
        : (flush && !recovery_prepared ? recovery_pc : early_target);
    fetch_frontend #(
        .DECODE_WIDTH(RENAME_WIDTH), .FETCH_WIDTH(FETCH_WIDTH),
        .FETCH_QUEUE_DEPTH(FETCH_QUEUE_DEPTH), .FETCH_OUTSTANDING(FETCH_OUTSTANDING),
        .BTB_ENTRIES(BTB_ENTRIES), .BTB_INDEX_XOR(BTB_INDEX_XOR), .LOCAL_HISTORY_BITS(LOCAL_HISTORY_BITS),
        .REDIRECT_OVERLAP(REDIRECT_OVERLAP), .RESPONSE_BYPASS(RESPONSE_BYPASS), .REDIRECT_REQUEST(REDIRECT_REQUEST), .RAS_DEPTH(RAS_DEPTH), .PREDICT_ENABLE(PREDICT_ENABLE)
    ) frontend (
        .clock(clock), .reset(reset),
        .redirect_valid(frontend_redirect_valid),
        .redirect_pc(frontend_redirect_pc),
        .instruction_valid(fetch_buffer_valid), .instruction_ready(dispatch),
        .instruction2_valid(fetch2_valid), .instruction2_ready(dispatch2),
        .instruction2_pc(fetch2_pc), .instruction2_data(fetch2_insn),
        .instruction2_predicted_pc(fetch2_prediction), .instruction2_error(fetch2_error),
        .instruction_pc(fetch_buffer_pc), .instruction_data(fetch_buffer_insn),
        .instruction_predicted_pc(fetch_predicted), .instruction_error(fetch_buffer_error),
        .i_req_valid(i_req_valid), .i_req_ready(i_req_ready), .i_req_addr(i_req_addr),
        .i_rsp_valid(i_rsp_valid), .i_rsp_ready(i_rsp_ready),
        .i_rsp_data(i_rsp_data), .i_rsp_data2(i_rsp_data2), .i_rsp_error(i_rsp_error),
        .update_valid(TRAIN_EARLY ? branch_valid && branch_fault == FAULT_NONE
                     : (commit_fire && head_control) || retire_control_second),
        .update_pc(TRAIN_EARLY ? branch_pc : train_second_payload ? head2_pc : head_pc),
        .update_insn(TRAIN_EARLY ? rob_insn[branch_rob] : train_second_payload ? head2_insn : head_insn),
        .update_target(TRAIN_EARLY ? branch_dest : train_second_payload ? head2_branch_dest : head_branch_dest),
        .update_conditional(TRAIN_EARLY ? branch_op == OP_BRANCH : train_second_payload ? head2_op == OP_BRANCH : head_op == OP_BRANCH),
        .update_taken(TRAIN_EARLY ? branch_taken : train_second_payload ? head2_taken : head_taken)
    );

