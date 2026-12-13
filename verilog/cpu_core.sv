// RV32IM core: implementation fragments share one module and original source order.
// Build scripts select this file's include directory; see core/README.md.
// SYNTHESIS-only logical locations preserve the pre-split optimizer ordering.
// Simulation diagnostics continue to point to the actual fragment files.
`ifdef SYNTHESIS
`line 3 "cpu_core.sv" 0
`endif
module cpu_core #(
    parameter integer FETCH_WIDTH = 1,
    parameter integer ROB_DEPTH = 16,
    parameter integer PRF_SIZE = 48,
    parameter integer IQ_DEPTH = 8,
    parameter integer LSQ_DEPTH = 8,
    parameter integer MEM_QUEUE_DEPTH = 8,
    parameter integer ISSUE_WIDTH = 1,
    parameter integer RENAME_WIDTH = 1,
    parameter integer COMMIT_WIDTH = 1,
    parameter integer FETCH_QUEUE_DEPTH = 8,
    parameter integer FETCH_OUTSTANDING = 4,
    parameter integer BTB_ENTRIES = 64,
    parameter integer BTB_INDEX_XOR = 0,
    parameter integer LOCAL_HISTORY_BITS = 0,
    parameter integer REDIRECT_OVERLAP = 0,
    parameter integer RESPONSE_BYPASS = 0,
    parameter integer REDIRECT_REQUEST = 0,
    parameter integer RAS_DEPTH = 0,
    parameter integer SELECT_LOAD = 1,
    parameter integer EXECUTE_REDIRECT = 1,
    parameter integer EARLY_FETCH = 1,
    parameter integer EARLY_RECOVERY = 1,
    parameter integer PARALLEL_COMPLETION = 1,
    parameter integer BRANCH_CHECKPOINTS = 4,
    parameter integer TRAIN_EXECUTE = 0,
    parameter integer LOAD_REQUEST_BYPASS = 0,
    parameter integer PARALLEL_STORE_ENQUEUE = 1,
    parameter integer PREDICT_ENABLE = 1,
    parameter integer TRACE = 0
) (
    input logic clock, reset,
    output logic i_req_valid,
    input logic i_req_ready,
    output logic [31:0] i_req_addr,
    input logic i_rsp_valid,
    output logic i_rsp_ready,
    input logic [31:0] i_rsp_data, i_rsp_data2,
    input logic i_rsp_error,
    output logic d_req_valid,
    input logic d_req_ready,
    output logic d_req_write,
    output logic [31:0] d_req_addr, d_req_wdata,
    output logic [3:0] d_req_wstrb,
    input logic d_rsp_valid,
    output logic d_rsp_ready,
    input logic [31:0] d_rsp_data,
    input logic d_rsp_error
);
    // Shared state, ROB head reads, integer age predicates and decoder instances.
    `include "core/state_and_decode.svh"

    // Frontend wiring, redirect selection and committed predictor training.
    `include "core/frontend.svh"

`ifdef SYNTHESIS
`line 443 "cpu_core.sv" 0
`endif
    generate
        if (ROB_DEPTH < 2 || PRF_SIZE < 33 || IQ_DEPTH < 1 || LSQ_DEPTH < 1
            || LSQ_DEPTH > ROB_DEPTH || (ISSUE_WIDTH != 1 && ISSUE_WIDTH != 2)
            || (RENAME_WIDTH != 1 && RENAME_WIDTH != 2) || (COMMIT_WIDTH != 1 && COMMIT_WIDTH != 2)
            || (FETCH_WIDTH != 1 && FETCH_WIDTH != 2) || MEM_QUEUE_DEPTH < 1 || BRANCH_CHECKPOINTS < 1) begin : invalid_parameters
            cpu_core_requires_valid_widths_and_queue_sizes invalid_configuration();
        end
    endgenerate

    function automatic [MW-1:0] next_mem(input [MW-1:0] index);
        next_mem = index == MW'(MEM_QUEUE_DEPTH-1) ? '0 : index + 1'b1;
    endfunction

    // Branch checkpoints, surviving state and execute-stage redirect detection.
    `include "core/branch_recovery.svh"

    // Response ownership, operand bypass and early Load address preparation.
    `include "core/operand_prepare.svh"

    // Store authorization, in-order retirement and dual rename admission.
    `include "core/dispatch_commit.svh"

    // D-cache request/response handshakes and Load result extraction.
    `include "core/memory_interface.svh"

    // IQ wakeup, age selection and primary-lane operand selection.
    `include "core/issue_select.svh"

    // A/B execution registers, secondary selection, ALUs and address generation.
    `include "core/execute.svh"

    // Older-Store hazard checks and youngest matching byte forwarding.
    `include "core/store_forward.svh"

    // MDU instance and parallel Load/MDU/ALU completion arbitration.
    `include "core/completion.svh"

`ifdef SYNTHESIS
`line 1151 "cpu_core.sv" 0
`endif
    // All wide metadata banks use per-entry enables. Reset/recovery only
    // clears their validity; it does not drive thousands of payload D inputs.
    generate
        // Per-entry RAT/RRAT, PRF, readiness and free-register state updates.
        `include "core/rename_registers.svh"

        // Per-entry ROB allocation, completion, Store state and selective recovery.
        `include "core/rob_entries.svh"

        // Per-entry IQ allocation, readiness, age and Load-address state updates.
        `include "core/iq_entries.svh"

`ifdef SYNTHESIS
`line 1403 "cpu_core.sv" 0
`endif
    endgenerate

    // ROB/LSQ counters, retirement pointers, recovery state and MDU ownership.
    `include "core/retire_control.svh"

    // Persistent memory descriptors, admission counts and send/response pointers.
    `include "core/memory_queue.svh"

    // Simulation-only instruction tracing and architectural invariants.
    `include "core/trace_assertions.svh"

`ifdef SYNTHESIS
`line 1924 "cpu_core.sv" 0
`endif
endmodule
