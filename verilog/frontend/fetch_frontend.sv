// Ordered I-cache requests feed a separate instruction FIFO. A request covers
// FETCH_WIDTH consecutive words inside an aligned block, so a hit can enqueue
// more than one instruction per cycle. Redirects clear queued instructions and
// drain all accepted old requests before sending the latest target.
module fetch_frontend #(
    parameter integer PREDICT_ENABLE = 1,
    parameter integer BTB_ENTRIES = 64,
    parameter integer FETCH_QUEUE_DEPTH = 8,
    parameter integer FETCH_OUTSTANDING = 4,
    parameter integer RAS_DEPTH = 16,
    parameter integer FETCH_WIDTH = 1,
    parameter integer CONSUME_WIDTH = (FETCH_WIDTH > 1) ? $clog2(FETCH_WIDTH + 1) : 1
) (
    input logic clock,
    input logic reset,
    input logic redirect_valid,
    input logic [31:0] redirect_pc,

    output logic [FETCH_WIDTH-1:0] instruction_valid,
    input logic [CONSUME_WIDTH-1:0] instruction_consume,
    output logic [FETCH_WIDTH*32-1:0] instruction_pc,
    output logic [FETCH_WIDTH*32-1:0] instruction_data,
    output logic [FETCH_WIDTH*32-1:0] instruction_predicted_pc,
    output logic [FETCH_WIDTH-1:0] instruction_error,

    output logic i_req_valid,
    input logic i_req_ready,
    output logic [31:0] i_req_addr,
    input logic i_rsp_valid,
    output logic i_rsp_ready,
    input logic [FETCH_WIDTH*32-1:0] i_rsp_data,
    input logic i_rsp_error,

    input logic update_valid,
    input logic [31:0] update_pc,
    input logic [31:0] update_insn,
    input logic [31:0] update_target,
    input logic update_conditional,
    input logic update_taken
);
    localparam integer FW = FETCH_WIDTH;
    localparam integer QW = (FETCH_QUEUE_DEPTH > 1) ? $clog2(FETCH_QUEUE_DEPTH) : 1;
    localparam integer QCW = $clog2(FETCH_QUEUE_DEPTH + 1);
    localparam integer OW = (FETCH_OUTSTANDING > 1) ? $clog2(FETCH_OUTSTANDING) : 1;
    localparam integer OCW = $clog2(FETCH_OUTSTANDING + 1);
    localparam integer TOTAL_W = $clog2(FETCH_QUEUE_DEPTH + FETCH_OUTSTANDING * FW + 1);
    localparam integer BW = (BTB_ENTRIES > 1) ? $clog2(BTB_ENTRIES) : 1;
    localparam integer RS = RAS_DEPTH > 0 ? RAS_DEPTH : 1;
    localparam integer RW = RS > 1 ? $clog2(RS) : 1;
    localparam integer RCW = $clog2(RS + 1);
    localparam integer BLOCK_BYTES = FW * 4;
    localparam integer BLOCK_SHIFT = (BLOCK_BYTES > 1) ? $clog2(BLOCK_BYTES) : 2;
    localparam integer OFFSET_W = (FW > 1) ? $clog2(FW) : 1;

    logic [31:0] next_pc;
    logic draining;
    logic [QW-1:0] queue_head, queue_tail;
    logic [QCW-1:0] queue_count;
    logic [31:0] queue_pc [0:FETCH_QUEUE_DEPTH-1];
    logic [31:0] queue_data [0:FETCH_QUEUE_DEPTH-1];
    logic [31:0] queue_prediction [0:FETCH_QUEUE_DEPTH-1];
    logic [FETCH_QUEUE_DEPTH-1:0] queue_error;
    logic [QW-1:0] queue_read_index [0:FW-1];

    logic [OW-1:0] request_head, request_tail;
    logic [OCW-1:0] request_count;
    logic [31:0] request_pc [0:FETCH_OUTSTANDING-1];
    logic [OFFSET_W-1:0] request_offset [0:FETCH_OUTSTANDING-1];
    logic [CONSUME_WIDTH-1:0] request_lanes [0:FETCH_OUTSTANDING-1];
    logic [FW-1:0][31:0] request_prediction [0:FETCH_OUTSTANDING-1];

    logic [BTB_ENTRIES-1:0] btb_valid, btb_conditional;
    logic [31:0] btb_pc [0:BTB_ENTRIES-1];
    logic [31:0] btb_target [0:BTB_ENTRIES-1];
    logic [1:0] btb_counter [0:BTB_ENTRIES-1];
    logic [1:0] btb_ras_action [0:BTB_ENTRIES-1];
    logic [BW-1:0] update_index;
    logic [BTB_ENTRIES-1:0] train_enable;
    logic [31:0] train_pc, train_target;
    logic train_conditional, train_taken;
    logic [1:0] train_ras_action, update_ras_action;
    logic [1:0] prediction_ras_action;

    logic [BW-1:0] lookup_index [0:FW-1];
    logic [BTB_ENTRIES-1:0] prediction_match [0:FW-1];
    logic [31:0] prediction_target [0:FW-1];
    logic [1:0] prediction_ras [0:FW-1];
    logic prediction_hit [0:FW-1];

    logic [31:0] lane_pc [0:FW-1];
    logic [31:0] lane_next_pc [0:FW-1];
    logic [FW-1:0][31:0] lane_prediction;
    logic [OFFSET_W-1:0] next_offset;
    logic [CONSUME_WIDTH-1:0] available_lanes;
    logic [CONSUME_WIDTH-1:0] lane_count;
    logic [FW-1:0] lane_valid;
    logic [FW-1:0] lane_taken;
    logic [31:0] next_pc_after;
    logic block_fetch;

    // The committed stack is the recovery base. Speculative pushes shadow
    // individual slots; recovery only clears these small valid bits, avoiding
    // a global flush mux on every return-address payload register.
    logic [31:0] ras_committed [0:RS-1];
    logic [31:0] ras_shadow [0:RS-1];
    logic [RS-1:0] ras_shadow_valid;
    logic [RW-1:0] ras_commit_pointer, ras_spec_pointer;
    logic [RCW-1:0] ras_commit_count, ras_spec_count;
    logic [RW-1:0] ras_commit_next_pointer, ras_spec_next_pointer;
    logic [RCW-1:0] ras_commit_next_count, ras_spec_next_count;
    logic [RW-1:0] ras_commit_write_slot, ras_spec_write_slot, ras_top_slot;
    logic ras_commit_write, ras_spec_write;
    logic [31:0] ras_top;

    logic request_fire, response_fire, queue_push, instruction_fire;
    logic [TOTAL_W-1:0] reserved_slots, request_lane_sum;
    logic [CONSUME_WIDTH-1:0] consume_count, push_count;
    integer prediction_lane, prediction_entry;
    integer output_lane, output_entry;
    integer response_word;

    function automatic [QW-1:0] next_queue(input [QW-1:0] pointer);
        next_queue = pointer == QW'(FETCH_QUEUE_DEPTH-1) ? '0 : pointer + 1'b1;
    endfunction

    function automatic [QW-1:0] queue_advance(input [QW-1:0] pointer,
                                                input [CONSUME_WIDTH-1:0] steps);
        integer i;
        begin
            queue_advance = pointer;
            for (i = 0; i < FW; i = i + 1)
                if (i < steps)
                    queue_advance = next_queue(queue_advance);
        end
    endfunction

    function automatic [OW-1:0] next_request(input [OW-1:0] pointer);
        next_request = pointer == OW'(FETCH_OUTSTANDING-1) ? '0 : pointer + 1'b1;
    endfunction

    function automatic [RW-1:0] next_ras(input [RW-1:0] pointer);
        next_ras = pointer == RW'(RS-1) ? '0 : pointer + 1'b1;
    endfunction

    function automatic [RW-1:0] previous_ras(input [RW-1:0] pointer);
        previous_ras = pointer == 0 ? RW'(RS-1) : pointer - 1'b1;
    endfunction

    // RISC-V implicit hints: bit 1 pushes, bit 0 pops. Different link
    // registers in JALR pop then push (coroutines); identical ones only push.
    function automatic [1:0] ras_action(input [31:0] insn);
        logic rd_link, rs1_link;
        begin
            rd_link = insn[11:7] == 5'd1 || insn[11:7] == 5'd5;
            rs1_link = insn[19:15] == 5'd1 || insn[19:15] == 5'd5;
            ras_action = 2'b00;
            if (insn[6:0] == 7'b1101111)
                ras_action = {rd_link, 1'b0};
            else if (insn[6:0] == 7'b1100111 && insn[14:12] == 3'b000)
                ras_action = {rd_link, rs1_link && (!rd_link || insn[11:7] != insn[19:15])};
        end
    endfunction

    // Fold unused binary indices once for non-power-of-two BTBs. Store the
    // complete PC so folding/aliasing can only affect prediction accuracy.
    function automatic [BW-1:0] btb_index(input [BW-1:0] raw_index);
        begin
            if (BTB_ENTRIES == 1) btb_index = '0;
            else if ({1'b0, raw_index} >= (BW+1)'(BTB_ENTRIES))
                btb_index = raw_index - BW'(BTB_ENTRIES);
            else btb_index = raw_index;
        end
    endfunction

    generate
        if (FETCH_QUEUE_DEPTH < 1 || FETCH_OUTSTANDING < 1
            || BTB_ENTRIES < 1 || BTB_ENTRIES > 65536 || RAS_DEPTH < 0
            || (FETCH_WIDTH != 1 && FETCH_WIDTH != 2 && FETCH_WIDTH != 4)) begin : invalid_parameters
            fetch_frontend_requires_positive_supported_sizes invalid_configuration();
        end
        for (genvar l = 0; l < FW; l = l + 1) begin : read_pointer_lanes
            if (l == 0) assign queue_read_index[l] = queue_head;
            else assign queue_read_index[l] = next_queue(queue_read_index[l-1]);
        end
    endgenerate

    always_comb begin
        block_fetch = (FW > 1) && next_pc[31:28] == 0 && next_pc[1:0] == 0;
        next_offset = block_fetch ? OFFSET_W'((next_pc >> 2) & (FW - 1)) : '0;
        available_lanes = (FW > 1 && next_pc[31:28] == 0 && next_pc[1:0] == 0)
                        ? CONSUME_WIDTH'(FW - next_offset) : CONSUME_WIDTH'(1);

        for (prediction_lane = 0; prediction_lane < FW; prediction_lane = prediction_lane + 1) begin
            lane_pc[prediction_lane] = next_pc + 32'(prediction_lane) * 4;
            lane_valid[prediction_lane] = prediction_lane < available_lanes;
            lookup_index[prediction_lane] = btb_index(lane_pc[prediction_lane][BW+1:2]);
            prediction_target[prediction_lane] = 32'b0;
            prediction_ras[prediction_lane] = 2'b00;
            prediction_match[prediction_lane] = '0;
            for (prediction_entry = 0; prediction_entry < BTB_ENTRIES; prediction_entry = prediction_entry + 1) begin
                prediction_match[prediction_lane][prediction_entry] =
                    PREDICT_ENABLE != 0
                    && lookup_index[prediction_lane] == BW'(prediction_entry)
                    && btb_valid[prediction_entry]
                    && btb_pc[prediction_entry] == lane_pc[prediction_lane]
                    && (!btb_conditional[prediction_entry] || btb_counter[prediction_entry][1]);
                prediction_target[prediction_lane] = prediction_target[prediction_lane]
                    | (btb_target[prediction_entry]
                       & {32{prediction_match[prediction_lane][prediction_entry]}});
                prediction_ras[prediction_lane] = prediction_ras[prediction_lane]
                    | (btb_ras_action[prediction_entry]
                       & {2{prediction_match[prediction_lane][prediction_entry]}});
            end
            prediction_hit[prediction_lane] = |prediction_match[prediction_lane];
            lane_prediction[prediction_lane] = prediction_hit[prediction_lane]
                ? prediction_target[prediction_lane] : lane_pc[prediction_lane] + 32'd4;
        end

        // Lane 0 consumes the speculative RAS. Later lanes use BTB targets.
        if (RAS_DEPTH > 0 && prediction_ras[0][0] && ras_spec_count != 0)
            lane_prediction[0] = ras_top;

        for (integer l = 0; l < FW; l = l + 1)
            lane_taken[l] = lane_prediction[l] != lane_pc[l] + 32'd4;

        // A taken control transfer ends the useful part of this fetch block.
        for (integer l = 1; l < FW; l = l + 1)
            if (!lane_valid[l-1] || lane_taken[l-1])
                lane_valid[l] = 1'b0;

        lane_count = '0;
        for (integer l = 0; l < FW; l = l + 1)
            if (lane_valid[l]) lane_count = CONSUME_WIDTH'(l + 1);

        next_pc_after = next_pc + 32'(FW - next_offset) * 4;
        for (integer l = 0; l < FW; l = l + 1)
            if (lane_valid[l] && lane_taken[l])
                next_pc_after = lane_prediction[l];

        prediction_ras_action = prediction_ras[0];

        instruction_valid = '0;
        instruction_pc = '0;
        instruction_data = '0;
        instruction_predicted_pc = '0;
        instruction_error = '0;
        if (!reset && !redirect_valid) begin
            for (output_lane = 0; output_lane < FW; output_lane = output_lane + 1) begin
                instruction_valid[output_lane] = queue_count > QCW'(output_lane);
                for (output_entry = 0; output_entry < FETCH_QUEUE_DEPTH; output_entry = output_entry + 1) begin
                    if (queue_read_index[output_lane] == QW'(output_entry)) begin
                        instruction_pc[output_lane*32 +: 32] = queue_pc[output_entry];
                        instruction_data[output_lane*32 +: 32] = queue_data[output_entry];
                        instruction_predicted_pc[output_lane*32 +: 32] = queue_prediction[output_entry];
                        instruction_error[output_lane] = queue_error[output_entry];
                    end
                end
            end
        end

        consume_count = instruction_consume;
        instruction_fire = consume_count != 0;

        i_rsp_ready = !reset && request_count != 0
                   && TOTAL_W'(queue_count) + TOTAL_W'(request_lanes[request_head])
                      <= TOTAL_W'(FETCH_QUEUE_DEPTH) + TOTAL_W'(instruction_consume);
        response_fire = i_rsp_valid && i_rsp_ready;

        // Reserve only the number of words this request will actually enqueue.
        // Taken branches often produce one useful word out of a wide block.
        reserved_slots = TOTAL_W'(queue_count) + request_lane_sum;
        i_req_valid = !reset && !redirect_valid && !draining
                   && request_count < OCW'(FETCH_OUTSTANDING)
                   && reserved_slots + TOTAL_W'(lane_count)
                      <= TOTAL_W'(FETCH_QUEUE_DEPTH) + TOTAL_W'(instruction_consume);
        i_req_addr = block_fetch
            ? {next_pc[31:BLOCK_SHIFT], {BLOCK_SHIFT{1'b0}}} : next_pc;
        request_fire = i_req_valid && i_req_ready;

        queue_push = response_fire && !draining && !redirect_valid;
        push_count = queue_push ? request_lanes[request_head] : '0;
    end

    always_comb begin
        update_ras_action = ras_action(update_insn);
        ras_commit_next_pointer = ras_commit_pointer;
        ras_commit_next_count = ras_commit_count;
        if (PREDICT_ENABLE != 0 && RAS_DEPTH > 0 && update_valid && update_ras_action[0]
            && ras_commit_count != 0) begin
            ras_commit_next_pointer = previous_ras(ras_commit_pointer);
            ras_commit_next_count = ras_commit_count - 1'b1;
        end
        ras_commit_write_slot = ras_commit_next_pointer;
        ras_commit_write = PREDICT_ENABLE != 0 && RAS_DEPTH > 0 && !reset
                         && update_valid && update_ras_action[1];
        if (ras_commit_write) begin
            ras_commit_next_pointer = next_ras(ras_commit_write_slot);
            if (ras_commit_next_count < RCW'(RS))
                ras_commit_next_count = ras_commit_next_count + 1'b1;
        end

        ras_spec_next_pointer = ras_spec_pointer;
        ras_spec_next_count = ras_spec_count;
        if (RAS_DEPTH > 0 && prediction_ras_action[0] && ras_spec_count != 0) begin
            ras_spec_next_pointer = previous_ras(ras_spec_pointer);
            ras_spec_next_count = ras_spec_count - 1'b1;
        end
        ras_spec_write_slot = ras_spec_next_pointer;
        ras_spec_write = RAS_DEPTH > 0 && request_fire && prediction_ras_action[1];
        if (RAS_DEPTH > 0 && prediction_ras_action[1]) begin
            ras_spec_next_pointer = next_ras(ras_spec_write_slot);
            if (ras_spec_next_count < RCW'(RS))
                ras_spec_next_count = ras_spec_next_count + 1'b1;
        end
    end

    always_comb begin
        ras_top_slot = previous_ras(ras_spec_pointer);
        ras_top = 32'b0;
        for (integer r = 0; r < RS; r = r + 1)
            ras_top = ras_top | ((ras_shadow_valid[r] ? ras_shadow[r] : ras_committed[r])
                                 & {32{ras_top_slot == RW'(r)}});
    end

    always_ff @(posedge clock) begin
        if (reset) begin
            ras_commit_pointer <= '0;
            ras_commit_count <= '0;
            ras_spec_pointer <= '0;
            ras_spec_count <= '0;
        end else begin
            ras_commit_pointer <= ras_commit_next_pointer;
            ras_commit_count <= ras_commit_next_count;
            if (redirect_valid) begin
                // Include a retirement on this same edge before recovery.
                ras_spec_pointer <= ras_commit_next_pointer;
                ras_spec_count <= ras_commit_next_count;
            end else if (request_fire) begin
                ras_spec_pointer <= ras_spec_next_pointer;
                ras_spec_count <= ras_spec_next_count;
            end
        end
    end
    generate
        for (genvar r = 0; r < RS; r = r + 1) begin : return_stack_rows
            always_ff @(posedge clock) begin
                if (ras_commit_write && ras_commit_write_slot == RW'(r))
                    ras_committed[r] <= update_pc + 32'd4;
                if (ras_spec_write && ras_spec_write_slot == RW'(r))
                    ras_shadow[r] <= next_pc + 32'd4;
                if (reset || redirect_valid)
                    ras_shadow_valid[r] <= 1'b0;
                else if (ras_spec_write && ras_spec_write_slot == RW'(r))
                    ras_shadow_valid[r] <= 1'b1;
            end
        end
    endgenerate

    always_ff @(posedge clock) begin
        if (reset) begin
            next_pc <= 32'b0;
            draining <= 1'b0;
            queue_head <= '0;
            queue_tail <= '0;
            queue_count <= '0;
            queue_error <= '0;
            request_head <= '0;
            request_tail <= '0;
            request_count <= '0;
            request_lane_sum <= '0;
        end else begin
            if (request_fire) begin
                request_pc[request_tail] <= next_pc;
                request_offset[request_tail] <= next_offset;
                request_lanes[request_tail] <= lane_count;
                request_prediction[request_tail] <= lane_prediction;
                request_tail <= next_request(request_tail);
                next_pc <= next_pc_after;
            end
            if (response_fire)
                request_head <= next_request(request_head);
            case ({request_fire, response_fire})
                2'b10: begin
                    request_count <= request_count + 1'b1;
                    request_lane_sum <= request_lane_sum + TOTAL_W'(lane_count);
                end
                2'b01: begin
                    request_count <= request_count - 1'b1;
                    request_lane_sum <= request_lane_sum
                                       - TOTAL_W'(request_lanes[request_head]);
                end
                2'b11: begin
                    request_lane_sum <= request_lane_sum + TOTAL_W'(lane_count)
                                       - TOTAL_W'(request_lanes[request_head]);
                end
                default: ;
            endcase

            if (redirect_valid) begin
                next_pc <= redirect_pc;
                queue_head <= '0;
                queue_tail <= '0;
                queue_count <= '0;
                // A response consumed on the redirect edge belongs to the old
                // path too, including when it is the final outstanding one.
                draining <= request_count != 0
                         && !(response_fire && request_count == OCW'(1));
            end else begin
                if (draining && response_fire && request_count == OCW'(1))
                    draining <= 1'b0;
                if (queue_push) begin
                    for (response_word = 0; response_word < FW; response_word = response_word + 1) begin
                        if (response_word < request_lanes[request_head]) begin
                            queue_pc[queue_advance(queue_tail, CONSUME_WIDTH'(response_word))]
                                <= request_pc[request_head] + 32'(response_word) * 4;
                            queue_data[queue_advance(queue_tail, CONSUME_WIDTH'(response_word))]
                                <= i_rsp_data[(request_offset[request_head] + OFFSET_W'(response_word))*32 +: 32];
                            queue_prediction[queue_advance(queue_tail, CONSUME_WIDTH'(response_word))]
                                <= request_prediction[request_head][response_word];
                            queue_error[queue_advance(queue_tail, CONSUME_WIDTH'(response_word))]
                                <= i_rsp_error || ((request_pc[request_head] + 32'(response_word) * 4) & 32'h3) != 0;
                        end
                    end
                    queue_tail <= queue_advance(queue_tail, push_count);
                end
                if (instruction_fire)
                    queue_head <= queue_advance(queue_head, consume_count);
                queue_count <= queue_count + QCW'(push_count) - QCW'(consume_count);
            end
        end
    end

    // Train committed control flow through a registered bundle. One-hot row
    // enables cut the ROB-head-to-BTB path and eliminate dynamic training reads.
    // A redirect must not cancel this already-committed update.
    always_ff @(posedge clock) begin
        train_pc <= update_pc;
        train_target <= update_target;
        train_conditional <= update_conditional;
        train_taken <= update_taken;
        train_ras_action <= update_ras_action;
    end
    generate
        for (genvar b = 0; b < BTB_ENTRIES; b = b + 1) begin : predictor_rows
            always_ff @(posedge clock) begin
                if (reset) begin
                    train_enable[b] <= 1'b0;
                    btb_valid[b] <= 1'b0;
                    btb_conditional[b] <= 1'b0;
                end else begin
                    train_enable[b] <= PREDICT_ENABLE != 0 && update_valid && update_index == BW'(b);
                    if (train_enable[b]) begin
                        btb_valid[b] <= 1'b1;
                        btb_conditional[b] <= train_conditional;
                    end
                end
                if (train_enable[b]) begin
                    btb_pc[b] <= train_pc;
                    btb_target[b] <= train_target;
                    btb_ras_action[b] <= train_ras_action;
                    if (!train_conditional)
                        btb_counter[b] <= 2'b11;
                    else if (btb_valid[b] && btb_pc[b] == train_pc && btb_conditional[b]) begin
                        if (train_taken && btb_counter[b] != 2'b11)
                            btb_counter[b] <= btb_counter[b] + 1'b1;
                        else if (!train_taken && btb_counter[b] != 2'b00)
                            btb_counter[b] <= btb_counter[b] - 1'b1;
                    end else btb_counter[b] <= train_taken ? 2'b10 : 2'b01;
                end
            end
        end
    endgenerate

    always_comb begin
        update_index = btb_index(update_pc[BW+1:2]);
    end

`ifndef SYNTHESIS
    logic stalled_request;
    logic [31:0] held_request_addr;
    initial begin
        if (FETCH_QUEUE_DEPTH < 1 || FETCH_OUTSTANDING < 1 || BTB_ENTRIES < 1
            || BTB_ENTRIES > 65536 || RAS_DEPTH < 0
            || (FETCH_WIDTH != 1 && FETCH_WIDTH != 2 && FETCH_WIDTH != 4))
            $fatal(1, "Unsupported fetch frontend parameters");
    end
    always @(posedge clock) begin
        if (reset) begin
            stalled_request <= 1'b0;
        end else begin
            assert (int'(queue_count) <= FETCH_QUEUE_DEPTH);
            assert (int'(request_count) <= FETCH_OUTSTANDING);
            assert (int'(reserved_slots) <= FETCH_QUEUE_DEPTH + FETCH_OUTSTANDING * FETCH_WIDTH);
            assert (int'(request_lane_sum) <= FETCH_OUTSTANDING * FETCH_WIDTH);
            assert (int'(ras_commit_count) <= RS && int'(ras_spec_count) <= RS);
            if (stalled_request && !redirect_valid)
                assert (i_req_valid && i_req_addr == held_request_addr);
            if (draining) assert (!i_req_valid && queue_count == 0);
            stalled_request <= i_req_valid && !i_req_ready;
            held_request_addr <= i_req_addr;
        end
    end
`endif
endmodule
