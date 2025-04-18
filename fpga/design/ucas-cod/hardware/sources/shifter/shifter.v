`timescale 10 ns / 1 ns

`define DATA_WIDTH 32

module shifter (
	input  [`DATA_WIDTH - 1:0] A,
	input  [              4:0] B,
	input  [              1:0] Shiftop,
	output [`DATA_WIDTH - 1:0] Result
);
	// TODO: Please add your logic code here

	// op values
	`define L_SHIFT 2'b00
	`define ARITH_R_SHIFT  2'b11
	`define LOG_R_SHIFT  2'b10

	assign Result = (Shiftop == `L_SHIFT) ? A[`DATA_WIDTH - 1:0] << B[4:0] :
					(Shiftop == `LOG_R_SHIFT) ? A[`DATA_WIDTH - 1:0] >> B[4:0] :
					(Shiftop == `ARITH_R_SHIFT) ? (A[`DATA_WIDTH - 1:0] >> B[4:0]) | (A[`DATA_WIDTH - 1] ? (32'hFFFFFFFF << (32 - B[4:0])): 0):
					0;
	
endmodule
