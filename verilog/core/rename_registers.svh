// Per-entry RAT/RRAT, PRF, readiness and free-register state updates.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 1155-1214.

`ifdef SYNTHESIS
`line 1154 "cpu_core.sv" 0
`endif
        for (genvar a = 0; a < 32; a = a + 1) begin : maps
            always_ff @(posedge clock) begin
                if (reset) begin
                    rat[a] <= PW'(a);
                    rrat[a] <= PW'(a);
                end else begin
                    if (flush) rat[a] <= EARLY_RECOVERY != 0 ? recovery_map[a] : rrat[a];
                    else begin
                        if (dispatch && dec_has_dst && dec_rd == 5'(a)) rat[a] <= free_index;
                        if (dispatch2 && dec2_has_dst && dec2_rd == 5'(a)) rat[a] <= free2_index;
                    end
                    if (commit_register && head_rd == 5'(a))
                        rrat[a] <= head_dst;
                    if (commit2_register && head2_rd == 5'(a)) rrat[a] <= head2_dst;
                end
            end
        end
        for (genvar p = 0; p < PRF_SIZE; p = p + 1) begin : physical_registers
            always_ff @(posedge clock) begin
                if (reset) prf[p] <= 32'b0;
                else begin
                    if (wb_valid && wb_dst == PW'(p) && p != 0) prf[p] <= wb_value;
                    if (ex_wb_valid && issue_dst == PW'(p) && p != 0) prf[p] <= issue_value;
                    if (second_wb && second_dst == PW'(p) && p != 0) prf[p] <= second_result;
                end
                if (reset) begin
                    committed_regs[p] <= p < 32;
                    free_regs[p] <= p >= 32;
                    prf_ready[p] <= 1'b1;
                end else begin
                    if (commit_register) begin
                        if (head_old == PW'(p)) committed_regs[p] <= 1'b0;
                        if (head_dst == PW'(p)) committed_regs[p] <= 1'b1;
                    end
                    if (commit2_register) begin
                        if (head2_old == PW'(p)) committed_regs[p] <= 1'b0;
                        if (head2_dst == PW'(p)) committed_regs[p] <= 1'b1;
                    end
                    if (flush) begin
                        free_regs[p] <= EARLY_RECOVERY != 0 ? recovery_free[p] : !committed_regs[p];
                        if (EARLY_RECOVERY == 0) prf_ready[p] <= 1'b1;
                    end else begin
                        if (commit_register && head_old == PW'(p))
                            free_regs[p] <= 1'b1;
                        if (commit2_register && head2_old == PW'(p)) free_regs[p] <= 1'b1;
                        if (dispatch2 && dec2_has_dst && free2_index == PW'(p)) begin
                            free_regs[p] <= 1'b0;
                            prf_ready[p] <= 1'b0;
                        end
                        if (dispatch && dec_has_dst && free_index == PW'(p)) begin
                            free_regs[p] <= 1'b0;
                            prf_ready[p] <= 1'b0;
                        end
                        if (wb_valid && wb_dst == PW'(p) && p != 0) prf_ready[p] <= 1'b1;
                        if (ex_wb_valid && issue_dst == PW'(p) && p != 0) prf_ready[p] <= 1'b1;
                        if (second_wb && second_dst == PW'(p) && p != 0) prf_ready[p] <= 1'b1;
                    end
                end
            end
        end
