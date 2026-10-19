// Four total CPU request credits: queued responses, one synchronous SRAM lookup,
// and at most one miss. A request returns FETCH_WORDS consecutive words from an
// aligned block; a miss captures the whole requested block while refilling.
// Hits accept and return one block per clock. A miss stops new requests until
// all refill responses drain; older hit responses remain first.
module icache_pipeline #(
    parameter integer CACHE_BYTES = 2048,
    parameter integer LINE_BYTES = 16,
    parameter integer FETCH_WORDS = 1,
    parameter integer FETCH_BITS = (FETCH_WORDS > 0) ? FETCH_WORDS * 32 : 32
) (
    input wire clock, reset,
    input wire req_valid,
    output wire req_ready,
    input wire [31:0] req_addr,
    output wire rsp_valid,
    input wire rsp_ready,
    output wire [FETCH_BITS-1:0] rsp_data,
    output wire rsp_error,
    output wire mem_rd_valid,
    input wire mem_rd_ready,
    output wire [31:0] mem_rd_addr,
    input wire mem_rd_rsp_valid,
    output wire mem_rd_rsp_ready,
    input wire [31:0] mem_rd_rsp_data,
    input wire mem_rd_rsp_error
);
    localparam integer FW = FETCH_WORDS;
    localparam integer WORDS = CACHE_BYTES >= 4 ? CACHE_BYTES / 4 : 1;
    localparam integer LINES = LINE_BYTES >= 4 && CACHE_BYTES >= LINE_BYTES ? CACHE_BYTES / LINE_BYTES : 1;
    localparam integer LINE_WORDS = LINE_BYTES >= 4 ? LINE_BYTES / 4 : 1;
    localparam integer WORD_BITS = WORDS > 1 ? $clog2(WORDS) : 1;
    localparam integer SET_BITS = LINES > 1 ? $clog2(LINES) : 1;
    localparam integer COUNT_BITS = $clog2(LINE_WORDS + 1);
    localparam integer LINE_OFFSET = LINE_BYTES >= 4 ? $clog2(LINE_BYTES) : 2;
    localparam integer CACHE_OFFSET = CACHE_BYTES >= 4 ? $clog2(CACHE_BYTES) : 2;
    localparam integer TAG_BITS = 32 - CACHE_OFFSET;
    localparam integer BLOCK_SHIFT = (FW > 1) ? $clog2(FW * 4) : 2;
    generate
        if (CACHE_BYTES < 4 || CACHE_BYTES > 2097152 || LINE_BYTES < 4 ||
            LINE_BYTES > CACHE_BYTES || (CACHE_BYTES & (CACHE_BYTES - 1)) != 0 ||
            (LINE_BYTES & (LINE_BYTES - 1)) != 0 ||
            (FW != 1 && FW != 2 && FW != 4) ||
            (LINE_WORDS % FW) != 0) begin : invalid_parameters
            icache_requires_power_of_two_sizes invalid_configuration();
        end
    endgenerate

    reg [LINES-1:0] valid_bits;
    reg miss_active, miss_cacheable, miss_error;
    reg [31:0] miss_address;
    reg [31:0] requested_words [0:FW-1];
    reg [COUNT_BITS-1:0] issued_words, received_words;
    reg lookup_valid, lookup_error;
    reg [31:0] lookup_address;
    reg [FETCH_BITS-1:0] responses [0:3];
    reg [3:0] response_errors;
    reg [1:0] response_head, response_tail;
    reg [2:0] response_count;

    wire [31:0] aligned_req = (FW > 1 && req_addr[31:28] == 0 && req_addr[1:0] == 0)
        ? {req_addr[31:BLOCK_SHIFT], {BLOCK_SHIFT{1'b0}}} : req_addr;
    wire input_cacheable = req_addr[31:28] == 0;
    wire input_aligned = req_addr[1:0] == 0;
    wire [SET_BITS-1:0] input_set = SET_BITS'((aligned_req >> LINE_OFFSET) & (LINES - 1));
    wire [SET_BITS-1:0] lookup_set = SET_BITS'((lookup_address >> LINE_OFFSET) & (LINES - 1));
    wire lookup_cacheable = lookup_address[31:28] == 0;
    wire [TAG_BITS-1:0] tag_rdata;
    wire lookup_hit = valid_bits[lookup_set] && tag_rdata == lookup_address[31:CACHE_OFFSET];
    wire lookup_complete = lookup_valid && (lookup_error || (lookup_cacheable && lookup_hit));
    wire lookup_miss = lookup_valid && !lookup_error && !(lookup_cacheable && lookup_hit);
    wire [SET_BITS-1:0] miss_set = SET_BITS'((miss_address >> LINE_OFFSET) & (LINES - 1));
    wire [WORD_BITS-1:0] miss_word_index = WORD_BITS'((miss_address >> 2) & (WORDS - 1));
    wire [COUNT_BITS-1:0] requested_word = COUNT_BITS'((miss_address >> 2) & (LINE_WORDS - 1));
    wire [COUNT_BITS-1:0] needed_words = miss_cacheable ? COUNT_BITS'(LINE_WORDS) : COUNT_BITS'(1);
    wire response_pop = rsp_valid && rsp_ready;
    wire [3:0] reserved_responses = {1'b0, response_count} + {3'b0, lookup_valid};
    assign req_ready = !reset && !miss_active && !lookup_miss &&
        (reserved_responses < 4'd4 || response_pop);
    wire request_fire = req_valid && req_ready;
    wire read_fire = mem_rd_rsp_valid && mem_rd_rsp_ready;
    wire miss_complete = read_fire && received_words + 1'b1 == needed_words;
    wire response_push = lookup_complete || miss_complete;
    wire final_error = miss_error || mem_rd_rsp_error;
    wire tag_write = miss_complete && miss_cacheable && !final_error;
    wire tag_read = request_fire && input_aligned && input_cacheable;

    sram_fakeram #(.DEPTH(LINES), .WIDTH(TAG_BITS)) tag_array (
        .clk(clock), .en(!reset && (tag_read || tag_write)), .we(tag_write),
        .wmask(1'b1), .addr(tag_write ? miss_set : input_set),
        .wdata(miss_address[31:CACHE_OFFSET]), .rdata(tag_rdata)
    );

    wire [FETCH_BITS-1:0] ram_rdata;
    wire ram_read = tag_read;
    wire ram_write = miss_active && miss_cacheable && read_fire && !mem_rd_rsp_error;
    wire [WORD_BITS-1:0] ram_addr = ram_write
        ? (WORD_BITS'((miss_word_index & ~WORD_BITS'(LINE_WORDS - 1))
                      | (received_words & ~WORD_BITS'(FW - 1))))
        : WORD_BITS'(((aligned_req >> 2) & (WORDS - 1)) & ~WORD_BITS'(FW - 1));
    reg [FETCH_BITS-1:0] ram_wdata;
    reg [FW*4-1:0] ram_wmask;
    integer write_lane;
    integer word_lane;
    always_comb begin
        ram_wdata = {FW{mem_rd_rsp_data}};
        ram_wmask = '0;
        write_lane = int'(received_words) % FW;
        for (word_lane = 0; word_lane < FW; word_lane = word_lane + 1)
            if (word_lane == write_lane)
                ram_wmask[word_lane*4 +: 4] = 4'hf;
    end
    sram_fakeram #(.DEPTH(WORDS), .WIDTH(FETCH_BITS),
                   .WRITE_GRANULARITY(8)) data_array (
        .clk(clock), .en(!reset && (ram_read || ram_write)), .we(ram_write),
        .wmask(ram_wmask), .addr(ram_addr), .wdata(ram_wdata), .rdata(ram_rdata)
    );

    reg [FETCH_BITS-1:0] final_data;
    integer final_word;
    always_comb begin
        final_data = '0;
        for (final_word = 0; final_word < FW; final_word = final_word + 1) begin
            if (!miss_cacheable)
                final_data[final_word*32 +: 32] = final_word == 0 ? mem_rd_rsp_data : 32'b0;
            else if (received_words == COUNT_BITS'(requested_word + final_word))
                final_data[final_word*32 +: 32] = mem_rd_rsp_data;
            else
                final_data[final_word*32 +: 32] = requested_words[final_word];
        end
    end

    assign rsp_valid = !reset && response_count != 0;
    assign rsp_data = responses[response_head];
    assign rsp_error = response_errors[response_head];
    assign mem_rd_valid = !reset && miss_active && issued_words < needed_words;
    assign mem_rd_addr = miss_cacheable
        ? ((miss_address & ~32'(LINE_BYTES - 1)) | (32'(issued_words) << 2)) : miss_address;
    assign mem_rd_rsp_ready = !reset && miss_active;

    always @(posedge clock) begin
        if (reset) begin
            valid_bits <= {LINES{1'b0}};
            miss_active <= 0;
            miss_cacheable <= 0;
            miss_error <= 0;
            miss_address <= 0;
            issued_words <= 0;
            received_words <= 0;
            lookup_valid <= 0;
            lookup_error <= 0;
            lookup_address <= 0;
            response_errors <= 0;
            response_head <= 0;
            response_tail <= 0;
            response_count <= 0;
            for (integer r = 0; r < FW; r = r + 1) requested_words[r] <= 0;
        end else begin
            lookup_valid <= request_fire;
            if (request_fire) begin
                lookup_error <= !input_aligned;
                lookup_address <= aligned_req;
            end
            if (lookup_miss) begin
                miss_active <= 1;
                miss_cacheable <= lookup_cacheable;
                miss_address <= lookup_address;
                miss_error <= 0;
                issued_words <= 0;
                received_words <= 0;
                if (lookup_cacheable) valid_bits[lookup_set] <= 0;
            end
            if (mem_rd_valid && mem_rd_ready)
                issued_words <= issued_words + 1'b1;
            if (read_fire) begin
                received_words <= received_words + 1'b1;
                miss_error <= final_error;
                for (integer r = 0; r < FW; r = r + 1)
                    if (miss_cacheable && received_words == COUNT_BITS'(requested_word + r))
                        requested_words[r] <= mem_rd_rsp_data;
                if (miss_complete) begin
                    miss_active <= 0;
                    if (miss_cacheable) begin
                        valid_bits[miss_set] <= !final_error;
                    end
                end
            end
            if (response_push) begin
                // A pending hit has completed before a miss can receive data.
                responses[response_tail] <= miss_complete
                    ? final_data : (lookup_error ? {FETCH_BITS{1'b0}} : ram_rdata);
                response_errors[response_tail] <= miss_complete ? final_error : lookup_error;
                response_tail <= response_tail + 1'b1;
            end
            if (response_pop)
                response_head <= response_head + 1'b1;
            case ({response_push, response_pop})
                2'b10: response_count <= response_count + 1'b1;
                2'b01: response_count <= response_count - 1'b1;
                default: begin end
            endcase
        end
    end
endmodule
