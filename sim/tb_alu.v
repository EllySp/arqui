`timescale 1ns / 1ps
// ============================================================================
// Testbench de la ALU: prueba las 10 operaciones + flag zero
// ============================================================================
module tb_alu;

reg  [31:0] a, b;
reg  [3:0]  op;
wire [31:0] result;
wire        zero;

alu dut (
    .in_a(a), .in_b(b), .in_op(op),
    .out_result(result), .out_zero(zero)
);

localparam ALU_ADD=4'b0000, ALU_SUB=4'b0001, ALU_AND=4'b0010, ALU_OR=4'b0011;
localparam ALU_XOR=4'b0100, ALU_SLL=4'b0101, ALU_SRL=4'b0110, ALU_SRA=4'b0111;
localparam ALU_SLT=4'b1000, ALU_SLTU=4'b1001, ALU_PASS_B=4'b1010;

integer errors = 0;

task check(input [31:0] ta, tb2, top2, input [31:0] expected);
begin
    a = ta; b = tb2; op = top2[3:0];
    #10;
    if (result !== expected) begin
        errors = errors + 1;
        $display("ERROR: op=%b a=%h b=%h -> %h (esperado %h)",
                 op, ta, tb2, result, expected);
    end
end
endtask

initial begin
    $display("=== TB ALU ===");
    check(10, 20, ALU_ADD, 30);
    check(10, 20, ALU_SUB, -10);
    check(32'hF0F0, 32'h0FF0, ALU_AND, 32'h00F0);
    check(32'hF0F0, 32'h0FF0, ALU_OR,  32'hFFF0);
    check(32'hF0F0, 32'h0FF0, ALU_XOR, 32'hF000);
    check(3, 4, ALU_SLL, 48);
    check(32'h80000000, 4, ALU_SRL, 32'h08000000);
    check(32'h80000000, 4, ALU_SRA, 32'hF8000000);  // replica el signo
    check(-5, 3, ALU_SLT, 1);                       // signed: -5 < 3
    check(32'hFFFFFFFB, 3, ALU_SLTU, 0);            // unsigned: 4294967291 > 3
    check(32'hAAAAAAAA, 32'h12345678, ALU_PASS_B, 32'h12345678);
    // flag zero
    a = 5; b = 5; op = ALU_SUB; #10;
    if (zero !== 1'b1) begin errors = errors + 1; $display("ERROR: zero flag"); end

    if (errors == 0) $display("ALU: TODAS LAS PRUEBAS PASARON");
    else             $display("ALU: %0d ERRORES", errors);
    $finish;
end

endmodule
