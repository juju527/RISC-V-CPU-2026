// Persistent memory descriptors, admission counts and send/response pointers.
// Textually included by cpu_core.sv; shares its scope and original ordering.
// Do not compile this fragment as a separate translation unit.
// Synthesis logical location: original cpu_core.sv lines 1486-1593.

`ifdef SYNTHESIS
`line 1485 "cpu_core.sv" 0
`endif
    // The cache handshake may arrive late. Prepare the possible count values
    // from the registered count, then select the net change. Bit expressions
    // keep synthesis from sharing these into a late-control arithmetic chain.
    generate
        for (genvar k = 0; k < MCW; k = k + 1) begin : unsent_count_values
            if (k == 0) begin : low_bit
                assign mq_unsent_inc1[k] = !mq_unsent[k];
                assign mq_unsent_dec1[k] = !mq_unsent[k];
                assign mq_unsent_inc2[k] = mq_unsent[k];
            end else begin : upper_bits
                assign mq_unsent_inc1[k] = mq_unsent[k] ^ (&mq_unsent[k-1:0]);
                assign mq_unsent_dec1[k] = mq_unsent[k] ^ (~|mq_unsent[k-1:0]);
                if (k == 1) assign mq_unsent_inc2[k] = !mq_unsent[k];
                else assign mq_unsent_inc2[k] = mq_unsent[k] ^ (&mq_unsent[k-1:1]);
            end
        end
    endgenerate
    always_comb begin
        case ({load_enqueue, store_start, d_req_valid && d_req_ready})
            3'b001: mq_unsent_next = mq_unsent_dec1;
            3'b010, 3'b100, 3'b111: mq_unsent_next = mq_unsent_inc1;
            3'b110: mq_unsent_next = mq_unsent_inc2;
            default: mq_unsent_next = mq_unsent;
        endcase
    end
`ifndef SYNTHESIS
    always @(posedge clock) if (!reset)
        assert (mq_unsent_next == mq_unsent + MCW'(mem_enqueue_count)
            - MCW'(d_req_valid && d_req_ready));
`endif

    always_ff @(posedge clock) begin
        if (reset) begin
            mq_head <= 0;
            mq_head_onehot <= {{(MEM_QUEUE_DEPTH-1){1'b0}}, 1'b1};
            mq_send <= 0;
            mq_tail <= 0;
            mq_count <= 0;
            mq_unsent <= 0;
        end else begin
            if (mem_enqueue) mq_tail <= mem_enqueue_count == 2 ? next_mem(next_mem(mq_tail)) : next_mem(mq_tail);
            if (d_req_valid && d_req_ready) mq_send <= next_mem(mq_send);
            if (mem_response) begin
                mq_head <= next_mem(mq_head);
                mq_head_onehot <= (mq_head_onehot << 1) | (mq_head_onehot >> (MEM_QUEUE_DEPTH-1));
            end
            mq_count <= mq_count + MCW'(mem_enqueue_count) - MCW'(mem_response);
            mq_unsent <= mq_unsent_next;
        end
    end
    generate
        for (genvar m = 0; m < MEM_QUEUE_DEPTH; m = m + 1) begin : memory_descriptors
            // Both payloads can be prepared before the late Load admission
            // predicate. The registered owner selects the accepted payload on
            // subsequent cycles, without adding queue latency.
            assign mq_addr[m] = mq_write[m] ? mq_store_addr[m] : mq_load_addr[m];
            assign mq_rob[m] = mq_write[m] ? mq_store_rob[m] : mq_load_rob[m];
            always_ff @(posedge clock) begin
                if (reset) begin
                    mq_valid[m] <= 0;
                    mq_killed[m] <= 0;
                end else begin
                    if (mem_response && mq_head == MW'(m)) mq_valid[m] <= 0;
                    if (flush && mq_valid[m] && !mq_committed[m]
                        && (EARLY_RECOVERY == 0 || recovery_kill[mq_rob[m]])) mq_killed[m] <= 1;
                    if ((load_enqueue && mq_tail == MW'(m)) || (store_start && mq_store_tail == MW'(m))) begin
                        mq_valid[m] <= 1;
                        mq_killed[m] <= 0;
                    end
                end
                // The free tail may prepare payload before admission. Only
                // mem_enqueue sets valid; occupied descriptors never change.
                // Raw Load selection keeps recovery off the wide data mux.
                if (mem_space && mq_tail == MW'(m)) begin
                    mq_write[m] <= !load_available;
                    mq_committed[m] <= !load_available && store_bufferable;
                    mq_load_addr[m] <= {load_address[31:2], 2'b0};
                    mq_store_addr[m] <= selected_store_addr;
                    mq_data[m] <= selected_store_data;
                    mq_strb[m] <= selected_store_strb;
                    mq_load_rob[m] <= load_rob;
                    mq_store_rob[m] <= selected_store_rob;
                    mq_dst[m] <= load_dst;
                    mq_offset[m] <= load_address[1:0];
                    mq_funct3[m] <= load_funct3;
                    mq_forward[m] <= forward_data;
                    mq_mask[m] <= forward_mask;
                end
                // A second admission lane lets a ready RAM Store retire while
                // EX enqueues a Load. The Load stays first and snapshots the
                // retiring Store's forwarded bytes before its ROB slot is freed.
                // With two free slots, prepare the second payload independently
                // of the admission handshake; only mq_valid authorizes use.
                if (PARALLEL_STORE_ENQUEUE != 0 && mq_count < MCW'(MEM_QUEUE_DEPTH-1)
                    && next_mem(mq_tail) == MW'(m)) begin
                    mq_write[m] <= 1;
                    mq_committed[m] <= 1;
                    mq_store_addr[m] <= selected_store_addr;
                    mq_data[m] <= selected_store_data;
                    mq_strb[m] <= selected_store_strb;
                    mq_store_rob[m] <= selected_store_rob;
                    mq_dst[m] <= 0;
                    mq_mask[m] <= 0;
                end
            end
        end
    endgenerate

