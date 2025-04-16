`timescale 10 ns / 1 ns

`define DATA_WIDTH 32

module alu(
	input  [`DATA_WIDTH - 1:0]  A,
	input  [`DATA_WIDTH - 1:0]  B,
	input  [              2:0]  ALUop,
	output                      Overflow,
	output                      CarryOut,
	output                      Zero,
	output [`DATA_WIDTH - 1:0]  Result
);
	`define opAND 3'b000
	`define opOR  3'b001
	`define opADD 3'b010
	`define opSUB 3'b110
	`define opSLT 3'b111
	`define opXOR 3'b100
	`define opNOR 3'b101
	`define opSLTU 3'b011

	// TODO: Please add your logic design here

	// 定义中间信号
	wire cin;
	wire [`DATA_WIDTH :0] B_in;
	wire [`DATA_WIDTH :0] sum;

	assign B_in = (ALUop == `opSUB || ALUop == `opSLT || ALUop == `opSLTU) ? (~B): B;

	assign cin = (ALUop == `opSUB || ALUop == `opSLT || ALUop == `opSLTU) ? 1 : 0;
	
	// 加法器
	assign sum = A + B_in + cin;

	//选择器实现不同输出端口在不同操作时的不同值
	assign Result = (ALUop == `opAND) ? (A & B) :
	                (ALUop == `opOR) ? (A | B) :
	                (ALUop == `opADD) ? sum[`DATA_WIDTH - 1:0] :
	                (ALUop == `opSUB) ? sum[`DATA_WIDTH - 1:0] :
	                (ALUop == `opSLT) ? ((A[31]== 0 && B[31] == 1)? 0 :(A[31]== 1 && B[31] == 0)? 1:sum[`DATA_WIDTH - 1]):
					(ALUop == `opXOR) ? (A ^ B):
					(ALUop == `opNOR) ? ~(A | B):
					(ALUop == `opSLTU) ? sum[`DATA_WIDTH - 1]:
	                0;

	assign Overflow = (ALUop == `opADD) ? (~(A[`DATA_WIDTH - 1] ^ B[`DATA_WIDTH - 1]) & (A[`DATA_WIDTH - 1] ^ sum[`DATA_WIDTH - 1])) :
	                  (ALUop == `opSUB) ? ((A[`DATA_WIDTH - 1] ^ B[`DATA_WIDTH - 1]) & (A[`DATA_WIDTH - 1] ^ sum[`DATA_WIDTH - 1])) :
	                  0;

	assign CarryOut = (ALUop == `opADD) ? sum[`DATA_WIDTH] :
                  (ALUop == `opSUB) ? sum[`DATA_WIDTH] :
                  0;

	assign Zero = (Result == 0);

endmodule
