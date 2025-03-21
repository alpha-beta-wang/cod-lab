`timescale 10 ns / 1 ns

`define DATA_WIDTH 32

`define opAND 3'b000
`define opOR  3'b001
`define opADD 3'b001
`define opSUB 3'b110
`define opSLT 3'b111

module alu(
	input  [`DATA_WIDTH - 1:0]  A,
	input  [`DATA_WIDTH - 1:0]  B,
	input  [              2:0]  ALUop,
	output                      Overflow,
	output                      CarryOut,
	output                      Zero,
	output [`DATA_WIDTH - 1:0]  Result
);
	// TODO: Please add your logic design here
	wire [`DATA_WIDTH - 1:0] A_complement, B_complement;
	wire [`DATA_WIDTH :0] sum;

	case(ALUop)
		`opAND: begin
		    assign Result <= A & B;
			assign Overflow <= 0;
			assign CarryOut <= 0;
		end
		`opOR: begin
			assign Result <= A | B;
			assign Overflow <= 0;
			assign CarryOut <= 0;
		end
		`opADD: begin
			assign sum = A + B;
			assign Result = sum[`DATA_WIDTH - 1:0];
			assign Overflow <= (A[`DATA_WIDTH - 1] ^ B[`DATA_WIDTH - 1]) & (A[`DATA_WIDTH - 1] ^ sum[`DATA_WIDTH - 1]);
			assign CarryOut <= (A[`DATA_WIDTH - 1] & B[`DATA_WIDTH - 1]) | (A[`DATA_WIDTH - 1] & sum[`DATA_WIDTH - 1]) | (B[`DATA_WIDTH - 1] & sum[`DATA_WIDTH - 1]);
		end
		`opSUB: begin
			assign A_complement = ~A + 1;
			assign B_complement = ~B + 1;
			assign sum = A + B_complement;
			assign Result <= sum[`DATA_WIDTH - 1:0];
			assign Overflow <= (A[`DATA_WIDTH - 1] ^ B[`DATA_WIDTH - 1]) & (A[`DATA_WIDTH - 1] ^ sum[`DATA_WIDTH - 1]);
			assign CarryOut <= (A[`DATA_WIDTH - 1] & B[`DATA_WIDTH - 1]) | (A[`DATA_WIDTH - 1] & sum[`DATA_WIDTH - 1]) | (B[`DATA_WIDTH - 1] & sum[`DATA_WIDTH - 1]);
		end
		`opSLT: begin
			assign A_complement = ~A + 1;
			assign B_complement = ~B + 1;
			assign sum = A + B_complement;
			assign Result = sum[`DATA_WIDTH];
			assign Overflow <= 0;
			assign CarryOut <= 0;
		end
		default: begin
			assign Result = 0;
			assign Overflow = 0;
			assign CarryOut = 0;
		end

		assign zero = (Result == 0);
endmodule
