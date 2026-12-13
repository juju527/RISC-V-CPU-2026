// A/B execution registers, secondary selection, ALUs and address generation.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 899-1075.

`ifdef SYNTHESIS
`line 898 "cpu_core.sv" 0
`endif
    // Register operands and execution metadata to separate scheduling/PRF reads
    // from address calculation, ALU, completion arbitration and PRF writes.
    always_ff @(posedge clock) begin
        if (reset) ex_valid <= 1'b0;
        else if (flush) begin
            if (EARLY_RECOVERY == 0 || recovery_kill[issue_rob]) ex_valid <= 1'b0;
        end else if (execute_slot_ready) ex_valid <= select_fire && !early_load;
        // Only a live blocked EX must hold operands. Empty slots may sample
        // arbitrary candidates; ex_valid alone determines their relevance.
        issue_stores <= issue_stores & ~retiring_store & ~(flush ? recovery_kill : {ROB_DEPTH{1'b0}});
        if (!flush && execute_slot_ready) begin
            issue_stores <= selected_stores & ~retiring_store;
            issue_rob <= selected_rob;
            issue_store_source <= selected_src2;
            issue_store_ready <= |(grant & iq_ready2) || selected_wb2 || selected_ex2 || |(grant & second_match2);
            {issue_op, issue_dst, issue_funct3, issue_initial_fault,
             issue_pc, issue_imm, issue_use_imm, issue_predicted} <= selected_payload;
            issue_a <= selected_a;
            issue_b <= selected_b;
        end
    end
    // The secondary selector serves control flow first, then integer work.
    // The primary selector serves LSU/MDU work, filling idle slots with integers.
    always_comb begin
        second_grant = 0;
        for (integer q = 0; q < IQ_DEPTH; q = q + 1) begin
            second_grant[q] = second_candidate[q];
            for (integer k = 0; k < IQ_DEPTH; k = k + 1)
                if (second_candidate[k] && iq_older[k][q]) second_grant[q] = 0;
        end
        second_payload = 0;
        second_src1 = 0;
        second_src2 = 0;
        second_selected_rob = 0;
        for (integer q = 0; q < IQ_DEPTH; q = q + 1) begin
            second_payload |= iq_payload[q] & {IQ_PAYLOAD_BITS{second_grant[q]}};
            second_src1 |= iq_src1[q] & {PW{second_grant[q]}};
            second_src2 |= iq_src2[q] & {PW{second_grant[q]}};
            second_selected_rob |= iq_rob[q] & {RW{second_grant[q]}};
        end
        second_wb1 = |(second_grant & wb_match1 & iq_nonzero1);
        second_wb2 = |(second_grant & wb_match2 & iq_nonzero2);
        second_ex1 = issue_dst != 0 && |(second_grant & ex_match1);
        second_ex2 = issue_dst != 0 && |(second_grant & ex_match2);
        second_own1 = |(second_grant & second_match1);
        second_own2 = |(second_grant & second_match2);
        second_select = |second_grant && !reset && !halted && !flush
                      && !(EARLY_RECOVERY != 0 && early_detect);
    end
    always_ff @(posedge clock) begin
        if (reset || flush) second_valid <= 0;
        else second_valid <= second_select;
        second_rob <= second_selected_rob;
        {second_op, second_dst, second_funct3, second_initial_fault,
         second_pc, second_imm, second_use_imm, second_prediction} <= second_payload;
        second_a <= second_wb1 ? wb_value : second_ex1 ? issue_value
                  : second_own1 ? second_result : prf[second_src1];
        second_b <= second_wb2 ? wb_value : second_ex2 ? issue_value
                  : second_own2 ? second_result : prf[second_src2];
    end
    wire [31:0] second_pc_next, second_pc_relative, second_register_relative;
    address_adder branch_pc_increment (.a(second_pc), .b(32'd4), .carry_in(1'b0), .sum(second_pc_next));
    address_adder branch_pc_target (.a(second_pc), .b(second_imm), .carry_in(1'b0), .sum(second_pc_relative));
    address_adder branch_register_target (.a(second_a), .b(second_imm), .carry_in(1'b0), .sum(second_register_relative));
    alu second_alu (.op(second_op), .lhs(second_op == OP_AUIPC ? second_pc : second_a),
        .rhs(second_use_imm ? second_imm : second_b), .result(second_alu_result));
    always_comb begin
        second_control = second_op == OP_BRANCH || second_op == OP_JAL || second_op == OP_JALR;
        second_taken = second_op != OP_BRANCH;
        if (second_op == OP_BRANCH) begin
            case (second_funct3)
                3'b000: second_taken = second_a == second_b;
                3'b001: second_taken = second_a != second_b;
                3'b100: second_taken = $signed(second_a) < $signed(second_b);
                3'b101: second_taken = $signed(second_a) >= $signed(second_b);
                3'b110: second_taken = second_a < second_b;
                3'b111: second_taken = second_a >= second_b;
                default: second_taken = 0;
            endcase
        end
        second_branch_dest = second_op == OP_JALR
            ? second_register_relative & 32'hffff_fffe : second_pc_relative;
        second_target = second_control && second_taken ? second_branch_dest : second_pc_next;
        second_fault = second_initial_fault;
        if (second_initial_fault == FAULT_NONE && second_control && second_target[1:0] != 0)
            second_fault = FAULT_ALIGN;
        second_result = second_op == OP_JAL || second_op == OP_JALR ? second_pc_next : second_alu_result;
    end
    assign second_wb = second_valid && !reset && !flush && !halted;

    assign alu_lhs = (issue_op == OP_AUIPC) ? issue_pc : issue_a;
    assign alu_rhs = issue_use_imm ? issue_imm : issue_b;
    alu integer_alu (.op(issue_op), .lhs(alu_lhs), .rhs(alu_rhs), .result(alu_result));

    wire [31:0] issue_pc_next, issue_pc_relative;
    address_adder execute_pc_increment (.a(issue_pc), .b(32'd4), .carry_in(1'b0), .sum(issue_pc_next));
    address_adder execute_pc_target (.a(issue_pc), .b(issue_imm), .carry_in(1'b0), .sum(issue_pc_relative));
    address_adder execute_address (.a(issue_a), .b(issue_imm), .carry_in(1'b0), .sum(issue_address));
    store_byte_align execute_store_alignment (
        .value(issue_store_value), .offset(issue_address[1:0]), .aligned(issue_store_data)
    );
    always_comb begin
        issue_store_value_ready = issue_store_ready
            || (wb_available && wb_dst != 0 && wb_dst == issue_store_source)
            || (second_valid && second_dst != 0 && second_dst == issue_store_source);
        issue_store_value = issue_store_ready ? issue_b
            : (wb_available && wb_dst != 0 && wb_dst == issue_store_source) ? wb_value : second_result;
        load_data_hazard = 0;
        for (integer r = 0; r < ROB_DEPTH; r = r + 1)
            if (issue_stores[r] && rob_valid[r] && !rob_done[r]
                && rob_addr[r] == {issue_address[31:2], 2'b0}) load_data_hazard = 1;
        case (issue_funct3[1:0])
            2'b00: issue_store_strb = 4'b0001 << issue_address[1:0];
            2'b01: issue_store_strb = 4'b0011 << issue_address[1:0];
            default: issue_store_strb = 4'b1111;
        endcase
        issue_misaligned = (issue_funct3[1:0] == 2'b01 && issue_address[0])
                         || (issue_funct3[1:0] == 2'b10 && issue_address[1:0] != 0);
        case (issue_funct3)
            3'b000: issue_branch_taken = issue_a == issue_b;
            3'b001: issue_branch_taken = issue_a != issue_b;
            3'b100: issue_branch_taken = $signed(issue_a) < $signed(issue_b);
            3'b101: issue_branch_taken = $signed(issue_a) >= $signed(issue_b);
            3'b110: issue_branch_taken = issue_a < issue_b;
            3'b111: issue_branch_taken = issue_a >= issue_b;
            default: issue_branch_taken = 1'b0;
        endcase
        issue_target = issue_pc_next;
        if (issue_op == OP_JAL || (issue_op == OP_BRANCH && issue_branch_taken))
            issue_target = issue_pc_relative;
        if (issue_op == OP_JALR)
            issue_target = issue_address & 32'hffff_fffe;
        issue_branch_dest = (issue_op == OP_JALR)
                          ? issue_address & 32'hffff_fffe : issue_pc_relative;
        issue_redirect = issue_target != issue_predicted;
        issue_value = (issue_op == OP_JAL || issue_op == OP_JALR)
                    ? issue_pc_next : alu_result;
        issue_fault = issue_initial_fault;
        if (issue_fault == FAULT_NONE) begin
            if ((issue_op == OP_LOAD || issue_op == OP_STORE) && issue_misaligned)
                issue_fault = FAULT_ALIGN;
            if ((issue_op == OP_JAL || issue_op == OP_JALR || issue_op == OP_BRANCH)
                && issue_target[1:0] != 0)
                issue_fault = FAULT_ALIGN;
        end
        // Branches/jumps always use ordinary writeback, including a target
        // alignment fault. Their 32-bit comparison need not control EX holding.
        // Only memory alignment/initial faults change a special unit into WB.
        issue_simple = (issue_op != OP_LOAD && issue_op != OP_STORE && issue_op != OP_MULDIV)
                    || issue_initial_fault != FAULT_NONE
                    || ((issue_op == OP_LOAD || issue_op == OP_STORE) && issue_misaligned);
        // Resource availability excludes global cancellation. Invalid payload
        // may be sampled during recovery; only issue/select handshakes authorize
        // effects. This keeps recovery out of candidate selection and EX data.
        execute_resources_ready = 1'b1;
        if (issue_simple) execute_resources_ready =
            PARALLEL_COMPLETION != 0 || (!mem_completion_pending && !mdu_result_pending);
        // Load enqueue wins arbitration with a committing Store. Admission
        // uses local resources; Store start checks the actual Load handshake,
        // avoiding a ROB-head dependency on the scheduling/EX critical path.
        else if (issue_op == OP_LOAD) execute_resources_ready = mem_space && !load_data_hazard
            && (issue_address[31:28] == 0 || !(|issue_stores));
        else if (issue_op == OP_MULDIV) execute_resources_ready = mdu_req_available;
        issue_valid = ex_valid && execute_resources_ready && !reset && !halted && !flush;
        // A blocked Load stays in its IQ entry and retries, allowing older
        // data producers to use EX instead of deadlocking behind the Load.
        // In parallel-completion mode only a nonfaulting MDU operation can
        // hold EX. A Load always retries from its IQ entry, so its address,
        // Store-alias checks and queue admission must not gate replacement of
        // the EX slot. Spell this out before resource arbitration.
        if (PARALLEL_COMPLETION != 0)
            execute_slot_ready = !ex_valid || issue_op != OP_MULDIV
                || issue_initial_fault != FAULT_NONE || mdu_req_available;
        else execute_slot_ready = !ex_valid || execute_resources_ready || issue_op == OP_LOAD;
        mdu_req_valid = issue_valid && issue_op == OP_MULDIV && issue_fault == FAULT_NONE;
    end

