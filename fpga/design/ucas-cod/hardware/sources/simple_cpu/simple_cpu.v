`timescale 10ns / 1ns

module simple_cpu(
	input             clk,
	input             rst,

	output [31:0]     PC,
	input  [31:0]     Instruction,

	output [31:0]     Address,
	output            MemWrite,
	output [31:0]     Write_data,
	output [ 3:0]     Write_strb,

	input  [31:0]     Read_data,
	output            MemRead
);

	// THESE THREE SIGNALS ARE USED IN OUR TESTBENCH
	// PLEASE DO NOT MODIFY SIGNAL NAMES
	// AND PLEASE USE THEM TO CONNECT PORTS
	// OF YOUR INSTANTIATION OF THE REGISTER FILE MODULE
	wire			RF_wen;
	wire [4:0]		RF_waddr;
	wire [31:0]		RF_wdata;

	// TODO: PLEASE ADD YOUR CODE BELOW

	wire [4:0] RF_raddr1;
	wire [31:0] RF_rdata1;
	wire [4:0] RF_raddr2;
	wire [31:0] RF_rdata2;

	// Instruction Type Code(for contrast)
	`define RType 6'b000000
	`define REGIMMType 6'b000001
	`define JType 5'b00001
	`define ITypeBran 4'b0001
	`define ITypeCal 3'b001
	`define ITypeMemR 1'b1 
	`define ITypeMemW 3'b101

	// Opration Decode
	`define Ralu 4'b0000
	`define Rsft 4'b0001
	`define Rjmp 4'b0010
	`define Rmov 4'b0011
	`define REGIMM 4'b0100 
	`define J 4'b0101 
	`define Ibranch 4'b0110 
	`define Ical 4'b0111 
	`define ImemR 4'b1000 
	`define ImemW 4'b1001

	// ALU Operation Code
	`define ALUopAND 3'b000
	`define ALUopOR  3'b001
	`define ALUopADD 3'b010
	`define ALUopSUB 3'b110
	`define ALUopSLT 3'b111
	`define ALUopXOR 3'b100
	`define ALUopNOR 3'b101
	`define ALUopSLTU 3'b011

	// Shifter Operation Code
	`define ShiftopSLL 2'b00
	`define ShiftopSRL 2'b10
	`define ShiftopSRA 2'b11

	// Rtype Instruction func code
	`define RAlu 1'b1
	`define RSft 3'b000 
	`define RJmp 4'b0010 
	`define RMov 4'b0011

	// Instruction Decoding
	wire [3:0] opType;

	wire [5:0] opcode = Instruction[31:26];
	wire [4:0] rs = Instruction[25:21];
	wire [4:0] rt = Instruction[20:16];
	wire [4:0] rd = Instruction[15:11];
	wire [4:0] REG = Instruction[20:16];
	wire [25:0] Instr_index = Instruction[25:0];// Instruction Cut
	// wire [4:0] base = Instruction[20:16];
	wire [4:0] shamt = Instruction[10:6];
	wire [5:0] funct = Instruction[5:0];
	wire [15:0] imme = Instruction[15:0];
	// wire [25:0] tarAddr = Instruction[25:0];// Instruction Cut  (  ?用否  )

	// assign opcode = Instruction[31:26];
	// assign rs = Instruction[25:21];
	// assign rt = Instruction[20:16];
	// assign rd = Instruction[15:11];
	// assign base = Instruction[20:16];
	// assign shamt = Instruction[10:6];
	// assign funct = Instruction[5:0];
	// assign imme = Instruction[15:0];
	// assign tarAddr = Instruction[25:0];

	assign opType = {4{(opcode == `RType) && (funct[5] == 1'b1)}} & `Ralu | {4{(opcode == `RType) && (funct[5:3] == 3'b000)}} & `Rsft |
					{4{(opcode == `RType) && ({funct[5:3], funct[1] }== 4'b0010)}} & `Rjmp | {4{(opcode == `RType) && ({funct[5:3], funct[1]} == 4'b0011)}} & `Rmov |
					{4{(opcode == `REGIMMType)}} & `REGIMM | {4{(opcode[5:1] == `JType)}} & `J | {4{(opcode[5:2] == `ITypeBran)}} & `Ibranch | 
					{4{(opcode[5:3] == `ITypeCal)}} & `Ical | {4{(opcode[5] == `ITypeMemR)}} & `ImemR | {4{(opcode[5:3] == `ITypeMemW)}} & `ImemW;// opType Decode(control + opcode)

	// RF control
	wire [31:0] Read_data_rf;// 用于ImemR指令的读数据

	assign RF_raddr1 = {5{opType == `Ralu}} & rs | {5{(opType == `Rsft) && (funct[5:2] == 4'b0001)}} & rs |
						{5{opType == `Rjmp}} & rs | {5{opType == `Rmov}} & rs | {5{opType == `REGIMM}} & rs |
						{5{opType == `Ibranch}} & rs | {5{opType == `Ical}} & rs | {5{opType == `ImemR}} & rs |
						{5{opType == `ImemW}} & rs;
	assign RF_raddr2 = {5{opType == `Ralu}} & rt | {5{opType == `Rsft}} & rt | {5{opType == `Rmov}} & rt |
						{5{opType == `Ibranch}} & rt | {5{opType == `ImemR}} & rt | {5{opType == `ImemW}} & rt;

	wire [31:0] aluResult;
	wire [31:0] shiftResult;
	wire [31:0] PCNext;
	wire [31:0] PCRt;
	
	assign RF_wen = (opType == `Ralu) | (opType == `Rsft) | (opType == `Rmov && funct[1:0] == 2'b10 && RF_rdata2 == 0) | 
					(opType == `Rmov && funct[1:0] == 2'b11 && RF_rdata2 != 0) | (opType == `Rjmp && funct[0] == 1'b1) |
					(opType == `J && opcode[0] == 1'b1) | (opType == `Ical) | (opType == `ImemR);
	assign RF_waddr = {5{opType == `Ralu}} & rd | {5{opType == `Rsft}} & rd | {5{opType == `Rmov}} & rd | {5{(opType == `Rjmp) && (funct[0] == 1'b1)}} & rd |
						{5{opType == `J && opcode[0] == 1'b1}} & 5'b11111 | {5{opType == `Ical}} & rt | {5{opType == `ImemR}} & rt;
	assign RF_wdata = {32{opType == `Ralu}} & aluResult | {32{opType == `Rsft}} & shiftResult | {32{opType == `Rmov}} & RF_rdata1 | 
						{32{opType == `J && opcode[0] == 1'b1}} & PCRt | {32{opType == `Ical && opcode[3:0] != 4'b1111}} & aluResult | 
						{32{opType == `Ical && opcode[3:0] == 4'b1111}} & {imme[15:0], 16'h0000} | 
						{32{opType == `Rjmp && funct[0] == 1'b1}} & PCRt | {32{opType == `ImemR}} & Read_data_rf;

	reg_file rf(
		.clk(clk),
		.waddr(RF_waddr),
		.raddr1(RF_raddr1),
		.raddr2(RF_raddr2),
		.wen(RF_wen),
		.wdata(RF_wdata),
		.rdata1(RF_rdata1),
		.rdata2(RF_rdata2)
	);

	// Imme Sign Extend
	wire [31:0] immeExtend;
	// assign immeExtend = (imme[15] == 0) ? {16'h0000, imme[15:0]} : {16'hFFFF, imme[15:0]};
	assign immeExtend = (opType == `Ical && opcode[2] == 1'b1) ? {16'h0000, imme[15:0]} : {{16{imme[15]}}, imme[15:0]};

	// shifter control
	wire [4:0] B_shamt = {5{opType == `Rsft && funct[5:2] == 4'b0000}} & shamt | {5{opType == `Rsft && funct[5:2] == 4'b0001}} & RF_rdata1;
	// wire [1:0] Shiftop = (2{opType == `Rsft && funct[1:0] == 2'b00}) & `ShiftopSLL | (2{opType == `Rsft && funct[1:0] == 2'b11}) & `ShiftopSRA | 
	// 					 (2{opType == `Rsft && funct[1:0] == 2'b10}) & `ShiftopSRL;
	wire [1:0] Shiftop = {2{opType == `Rsft}} & funct[1:0];
	// wire [31:0] shiftResult;                            

	shifter shifterImme(
		.A(RF_rdata2),//rt reg
		.B(B_shamt),
		.Shiftop(Shiftop),
		.Result(shiftResult)
	);

	// Alu Control
	wire [2:0] aluop = {3{opType == `Ralu && funct[3:2] == 2'b00}} & {funct[1], 2'b10} |
						 {3{opType == `Ralu && funct[3:2] == 2'b01}} & {funct[1], 1'b0, funct[0]} |
						 {3{opType == `Ralu && funct[3:2] == 2'b10}} & {~funct[0], 2'b11} | 
						 {3{opType == `REGIMM}} & `ALUopSLTU | 
						 {3{opType == `Ibranch && opcode[1] == 1'b0}} & `ALUopSUB | 
						 {3{opType == `Ibranch && opcode[1] == 1'b1}} & `ALUopSUB | 
						 {3{opType == `Ical && opcode[2:1] == 2'b00}} & {opcode[1], 2'b10} |
						 {3{opType == `Ical && opcode[2] == 1'b1}} & {opcode[1], 1'b0, opcode[0]} |
						 {3{opType == `Ical && opcode[2:1] == 2'b01}} & {~opcode[0], 2'b11} |
						 {3{opType == `ImemR}} & `ALUopADD | {3{opType == `ImemW}} & `ALUopADD;
	
	wire [31:0] aluNum1 = RF_rdata1;

	wire [31:0] aluNum2 = {32{opType == `Ical}} & immeExtend |
						  {32{opType == `Ralu}} & RF_rdata2 | 
						  {32{opType == `Ibranch && opcode[1] == 1'b0}} & RF_rdata2 | 
						  {32{opType == `ImemR}} & immeExtend | 
						  {32{opType == `ImemW}} & immeExtend;// alusrc  与0比较的分支指令自动赋0

	// wire [31:0] aluResult;
	wire aluzero;
	alu ALU(
		.A(aluNum1),
		.B(aluNum2),
		.ALUop(aluop),
		.Overflow(),
		.CarryOut(),
		.Zero(aluZero),
		.Result(aluResult)
	);

	// PC Logic
	// wire [31:0] PCNext;
	wire [31:0] PCOffset;
	wire [31:0] PCRegIBranch;

	assign PCNext = PC + 4;
	assign PCRt = PC + 8;
	
	wire [31:0] immeExShift;
	shifter shifterPC(
		.A(immeExtend),
		.B(5'b00010),
		.Shiftop(`ShiftopSLL),
		.Result(immeExShift)
	);// Sign Extend Shift(for PC)

	// alu aluPC(
	// 	.A(PCNext),
	// 	.B(immeExShift),
	// 	.ALUop(`ALUopADD),
	// 	.Overflow(),
	// 	.CarryOut(),
	// 	.Result(PCRegIBranch)
	// );

	assign PCOffset = {32{opType == `REGIMM && REG[0] == 1'b0 && aluZero == 0}} & immeExShift | 
					 {32{opType == `REGIMM && REG[0] == 1'b1 && aluZero == 1}} & immeExShift |
					//  {32{opType == `J}} & {PC[31:28], Instr_index[25:0], 2'b00} | 
					 {32{opType == `Ibranch && opcode[1:0] == 2'b00 && aluZero == 1}} & immeExShift | 
					 {32{opType == `Ibranch && opcode[1:0] == 2'b01 && aluZero == 0}} & immeExShift | 
					 {32{opType == `Ibranch && opcode[1:0] == 2'b10 && aluZero == 1}} & immeExShift | 
					 {32{opType == `Ibranch && opcode[1:0] == 2'b11 && aluZero == 0}} & immeExShift;

	reg [31:0] PC_reg;

	always @(posedge clk) begin
		if(rst) begin
		  	PC_reg <= 32'b0;
		end else begin
			PC_reg <= (opType == `Rjmp) ? RF_rdata1 : 
					  (opType == `J) ? {PC[31:28], Instr_index[25:0], 2'b00} : PCNext + PCOffset;
		end
	end

	assign PC = PC_reg;

	// mem control
	assign MemWrite = opcode[5] & opcode[3];
	assign MemRead = opcode[5] & (~opcode[3]);
	
	assign Address = {32{opType == `ImemR}} & aluResult | (({32{opType == `ImemW}} & aluResult) & 32'hFFFFFFFC); 
	
	assign Read_data_rf = {32{opType == `ImemR && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b00}} & {{24{Read_data[7]}}, (Read_data[7:0])} | // 掩码：&32'h000000FF
						 {32{opType == `ImemR && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b01}} & {{24{Read_data[15]}}, (Read_data[15:8])} | 
						 {32{opType == `ImemR && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b10}} & {{24{Read_data[23]}}, (Read_data[23:16])} | 
						 {32{opType == `ImemR && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b11}} & {{24{Read_data[31]}}, (Read_data[31:24])} | 
						 {32{opType == `ImemR && opcode[2:0] == 3'b001 && aluResult[1:0] == 2'b00}} & {{16{Read_data[15]}}, (Read_data[15:0])} | // lh
						 {32{opType == `ImemR && opcode[2:0] == 3'b001 && aluResult[1:0] == 2'b10}} & {{16{Read_data[31]}}, (Read_data[31:16])} |
						 {32{opType == `ImemR && opcode[2:0] == 3'b011}} & (Read_data & 32'hFFFFFFFF) | // lw
						 {32{opType == `ImemR && opcode[2:0] == 3'b100 && aluResult[1:0] == 2'b00}} & {{24{1'b0}}, Read_data[7:0]} | // lbu
						 {32{opType == `ImemR && opcode[2:0] == 3'b100 && aluResult[1:0] == 2'b01}} & {{24{1'b0}}, (Read_data[15:8])} |
						 {32{opType == `ImemR && opcode[2:0] == 3'b100 && aluResult[1:0] == 2'b10}} & {{24{1'b0}}, (Read_data[23:16])} |
						 {32{opType == `ImemR && opcode[2:0] == 3'b100 && aluResult[1:0] == 2'b11}} & {{24{1'b0}}, (Read_data[31:24])} |
						 {32{opType == `ImemR && opcode[2:0] == 3'b101 && aluResult[1:0] == 2'b00}} & {{16{1'b0}}, (Read_data[15:0])} | // lhu
						 {32{opType == `ImemR && opcode[2:0] == 3'b101 && aluResult[1:0] == 2'b10}} & {{16{1'b0}}, (Read_data[31:16])} |
						 {32{opType == `ImemR && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b11}} & {(Read_data[31:24]), RF_rdata2[23:0]} | // lwl
						 {32{opType == `ImemR && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b10}} & {(Read_data[31:16]), RF_rdata2[15:0]} | 
						 {32{opType == `ImemR && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b01}} & {(Read_data[31:8]), RF_rdata2[7:0]} | 
						 {32{opType == `ImemR && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b00}} & (Read_data[31:0]) | 
						 {32{opType == `ImemR && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b11}} & {RF_rdata2[31:8], (Read_data[7:0])} | // lwr
						 {32{opType == `ImemR && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b10}} & {RF_rdata2[31:16], (Read_data[15:0])} | 
						 {32{opType == `ImemR && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b01}} & {RF_rdata2[31:24], (Read_data[23:0])} | 
						 {32{opType == `ImemR && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b00}} & Read_data[31:0];

	assign Write_strb = {32{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b00}} & 4'b0001 | // sb
						{32{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b01}} & 4'b0010 | 
						{32{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b10}} & 4'b0100 | 
						{32{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b11}} & 4'b1000 | 
						{32{opType == `ImemW && opcode[2:0] == 3'b001 && aluResult[1:0] == 2'b00}} & 4'b0011 | // sh
						{32{opType == `ImemW && opcode[2:0] == 3'b001 && aluResult[1:0] == 2'b10}} & 4'b1100 | 
						{32{opType == `ImemW && opcode[2:0] == 3'b011}} & 4'b1111 | // sw
						{32{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b11}} & 4'b1111 | // swl
						{32{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b10}} & 4'b0111 | 
						{32{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b01}} & 4'b0011 | 
						{32{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b00}} & 4'b0001 | 
						{32{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b11}} & 4'b1000 | // swr
						{32{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b10}} & 4'b1100 | 
						{32{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b01}} & 4'b1110 | 
						{32{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b00}} & 4'b1111;
	
	assign Write_data = {32{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b00}} & {24'h000000, RF_rdata2[7:0]} | // sb
						{32{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b01}} & {16'h0000, RF_rdata2[7:0], 8'h00} | 
						{32{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b10}} & {8'h00, RF_rdata2[7:0], 16'h0000} | 
						{32{opType == `ImemW && opcode[2:0] == 3'b000 && aluResult[1:0] == 2'b11}} & {RF_rdata2[7:0], 24'h000000} | 
						{32{opType == `ImemW && opcode[2:0] == 3'b001 && aluResult[1:0] == 2'b00}} & {16'h0000, RF_rdata2[15:0]} | // sh
						{32{opType == `ImemW && opcode[2:0] == 3'b001 && aluResult[1:0] == 2'b10}} & {RF_rdata2[15:0], 16'h0000} | 
						{32{opType == `ImemW && opcode[2:0] == 3'b011}} & RF_rdata2 | // sw
						{32{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b00}} & {24'h000000, RF_rdata2[31:24]} | // swl
						{32{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b01}} & {16'h0000, RF_rdata2[31:16]} | 
						{32{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b10}} & {8'h00, RF_rdata2[31:8]} | 
						{32{opType == `ImemW && opcode[2:0] == 3'b010 && aluResult[1:0] == 2'b11}} & RF_rdata2 | 
						{32{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b11}} & {RF_rdata2[7:0], 24'h000000} | // swr
						{32{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b10}} & {RF_rdata2[15:0], 16'h0000} | 
						{32{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b01}} & {RF_rdata2[23:0], 8'h00} | 
						{32{opType == `ImemW && opcode[2:0] == 3'b110 && aluResult[1:0] == 2'b00}} & RF_rdata2;


endmodule
