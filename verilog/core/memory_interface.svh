// D-cache request/response handshakes and Load result extraction.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 740-780.

`ifdef SYNTHESIS
`line 739 "cpu_core.sv" 0
`endif
    always_comb begin
        // Uncached/MMIO is an ordering barrier: every preceding response must
        // have completed successfully before this request reaches the cache.
        // With no queued unsent request, a RAM Load can start its synchronous
        // cache lookup on the same edge that reserves its persistent context.
        // Backpressure falls back to the queue; MMIO keeps the ordered barrier.
        // A bypass is RAM-only, so its local admission already satisfies the
        // RAM-or-no-older-Store condition in execute_resources_ready. Derive
        // it directly instead of traversing that shared, wide payload select.
        load_request_bypass = LOAD_REQUEST_BYPASS != 0 && mq_unsent == 0
                            && load_available && mem_space && !reset && !halted && !flush
                            && load_address[31:28] == 0;
        d_req_valid = load_request_bypass || (!reset && mq_unsent != 0
            && (mq_addr[mq_send][31:28] == 0 || (mq_count == mq_unsent && !halted)));
        // Queue ownership is known before Load admission. Invalid pre-read
        // payloads may change, but an unsent queue entry always owns the port.
        load_request_payload = LOAD_REQUEST_BYPASS != 0 && mq_unsent == 0;
        d_req_write = !load_request_payload && mq_write[mq_send];
        d_req_addr = load_request_payload ? {load_address[31:2], 2'b0} : mq_addr[mq_send];
        d_req_wdata = load_request_payload ? 32'b0 : mq_data[mq_send];
        d_req_wstrb = load_request_payload ? 4'b0 : mq_strb[mq_send];
        d_rsp_ready = !reset && !flush && mem_busy && mem_sent;
        mem_response = d_rsp_valid && d_rsp_ready;
        mem_completion_pending = d_rsp_valid && mem_busy && mem_sent && !mem_write && !mem_killed;
        load_completion = mem_response && !mem_write && !mem_killed && !flush;

        load_merged = d_rsp_data;
        for (integer b = 0; b < 4; b = b + 1)
            if (mem_forward_mask[b]) load_merged[b*8 +: 8] = mem_forward_data[b*8 +: 8];
        load_shifted = load_merged >> {mem_offset, 3'b000};
        case (mem_funct3)
            3'b000: load_value = {{24{load_shifted[7]}}, load_shifted[7:0]};
            3'b001: load_value = {{16{load_shifted[15]}}, load_shifted[15:0]};
            3'b010: load_value = load_shifted;
            3'b100: load_value = {24'b0, load_shifted[7:0]};
            3'b101: load_value = {16'b0, load_shifted[15:0]};
            default: load_value = 32'b0;
        endcase
        mdu_result_ready = !reset && !halted && !flush && !load_completion;
    end

