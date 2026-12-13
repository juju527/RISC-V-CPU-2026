// Older-Store hazard checks and youngest matching byte forwarding.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 1076-1112.

`ifdef SYNTHESIS
`line 1075 "cpu_core.sv" 0
`endif
    always_comb begin
        for (integer r = 0; r < ROB_DEPTH; r = r + 1)
            load_store_word_match[r] = load_payload_early ? primary_store_word_match[r]
                : issue_stores[r] && rob_addr[r][27:2] == issue_address[27:2];
        for (integer b = 0; b < 4; b = b + 1) begin
            forward_match[b] = '0;
            for (integer r = 0; r < ROB_DEPTH; r = r + 1)
                forward_match[b][r] = load_store_word_match[r] && rob_valid[r] && rob_done[r]
                    && rob_fault[r] == FAULT_NONE && rob_strb[r][b]
                    && rob_addr[r][31:28] == 0;
        end
    end
`ifndef SYNTHESIS
    always @(posedge clock) if (!reset && load_enqueue) begin
        for (integer r = 0; r < ROB_DEPTH; r = r + 1) begin
            assert (primary_store_word_match[r] == (primary_stores[r]
                && rob_addr[r][27:2] == selected_address[27:2]));
            assert (load_store_word_match[r] == (load_stores[r]
                && rob_addr[r][27:2] == load_address[27:2]));
        end
    end
`endif
    generate
        for (genvar b = 0; b < 4; b = b + 1) begin : forwarding_bytes
            wire [ROB_DEPTH*8-1:0] byte_values;
            for (genvar r = 0; r < ROB_DEPTH; r = r + 1) begin : sources
                assign byte_values[r*8 +: 8] = rob_data[r][b*8 +: 8];
            end
            // mq_mask owns each byte's validity; load_merged never consumes
            // an unmatched byte. Avoid duplicating that mask on the late data.
            youngest_match #(.WIDTH(ROB_DEPTH), .ZERO_WHEN_INVALID(0)) select_byte (
                .match_bits(forward_match[b]), .data(byte_values), .head(rob_head),
                .valid(forward_mask[b]), .result(forward_data[b*8 +: 8])
            );
        end
    endgenerate

