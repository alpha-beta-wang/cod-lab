`timescale 10ns / 1ns

module custom_cpu(
	input         clk,
	input         rst,

	//Instruction request channel
	output reg [31:0] PC,
	output        Inst_Req_Valid,
	input         Inst_Req_Ready,

	//Instruction response channel
	input  [31:0] Instruction,
	input         Inst_Valid,
	output        Inst_Ready,

	//Memory request channel
	output [31:0] Address,
	output        MemWrite,
	output [31:0] Write_data,
	output [ 3:0] Write_strb,
	output        MemRead,
	input         Mem_Req_Ready,

	//Memory data response channel
	input  [31:0] Read_data,
	input         Read_data_Valid,
	output        Read_data_Ready,

	input         intr,

	output [31:0] cpu_perf_cnt_0,
	output [31:0] cpu_perf_cnt_1,
	output [31:0] cpu_perf_cnt_2,
	output [31:0] cpu_perf_cnt_3,
	output [31:0] cpu_perf_cnt_4,
	output [31:0] cpu_perf_cnt_5,
	output [31:0] cpu_perf_cnt_6,
	output [31:0] cpu_perf_cnt_7,
	output [31:0] cpu_perf_cnt_8,
	output [31:0] cpu_perf_cnt_9,
	output [31:0] cpu_perf_cnt_10,
	output [31:0] cpu_perf_cnt_11,
	output [31:0] cpu_perf_cnt_12,
	output [31:0] cpu_perf_cnt_13,
	output [31:0] cpu_perf_cnt_14,
	output [31:0] cpu_perf_cnt_15,

	output [69:0] inst_retire
);

/* The following signal is leveraged for behavioral simulation, 
* which is delivered to testbench.
*
* STUDENTS MUST CONTROL LOGICAL BEHAVIORS of THIS SIGNAL.
*
* inst_retired (70-bit): detailed information of the retired Instruction,
* mainly including (in order) 
* { 
*   reg_file write-back enable  (69:69,  1-bit),
*   reg_file write-back address (68:64,  5-bit), 
*   reg_file write-back data    (63:32, 32-bit),  
*   retired PC                  (31: 0, 32-bit)
* }
*
*/
//	wire [69:0] inst_retire;

	localparam 	
		INIT 	= 9'b000000001,
		IF 	= 9'b000000010,
		IW	= 9'b000000100,
		ID	= 9'b000001000,
		EX	= 9'b000010000,
		ST	= 9'b000100000,
		LD	= 9'b001000000,
		RDW	= 9'b010000000,
		WB	= 9'b100000000;

	reg [8:0] current_state;
	reg [8:0] next_state;

	always @ (posedge clk)
		begin
			if (rst == 1'b1)
				current_state <= INIT;
			else
				current_state <= next_state;
		end
	assign Inst_Req_Valid = (current_state == IF) ;
	assign Inst_Ready=	current_state==IW||current_state==INIT;

	wire [6:0] func7;
	wire [2:0] func3;
	wire [6:0] opcode;
	wire [4:0] rs2;
	wire [4:0] rs1;
	wire [4:0] rd;
	wire [11:0] I_imm;
	wire [11:0] S_imm;
	wire [12:0] B_imm;
	wire [31:0] U_imm;
	wire [20:0] J_imm;
	wire [4:0] shamt;
	reg [31:0] IR;

	always @(posedge clk)
	begin
		if (rst) IR<=32'b0;
		else if (current_state==IW&&Inst_Valid) IR<= Instruction;
		else IR<= IR;
	end

	reg [31:0] MDR;

	always @(posedge clk)
	begin
		if (rst) MDR<=32'b0;
		else if (current_state==RDW&&Read_data_Valid) MDR<= Read_data;
		else MDR<= MDR;
	end
	assign opcode= 	IR[6:0];
	assign rs1= 	IR[19:15];
	assign rs2= 	IR[24:20];
	assign rd= 	IR[11:7];
	assign shamt= 	IR[24:20];
	assign func7= 	IR[31:25];
	assign func3=	IR[14:12];
	assign I_imm= 	IR[31:20];
	assign S_imm=	{IR[31:25],IR[11:7]};
	assign B_imm=	{IR[31],IR[7],IR[30:25],IR[11:8],1'b0};
	assign U_imm=	{IR[31:12],12'b0};
	assign J_imm=	{IR[31],IR[19:12],IR[20],IR[30:21],1'b0};

	wire is_cal;
	wire is_calu;
	wire is_shi;
	wire is_b;
	wire is_jal;
	wire is_jalr;
	wire is_loa;
	wire is_sto;
	wire is_aui;
	wire is_auipc;
	wire is_mul;

	assign is_cal=(opcode==7'b0110011&&func7[0]==0&&((func7[5]==0&&func3!=3'b001&&func3!=3'b101)||(func7[5]==1&&func3==000)));
	assign is_calu=(opcode==7'b0010011&&func3!=3'b001&&func3!=3'b101);
	assign is_shi=(func3[1:0]==2'b01&&(opcode==7'b0010011||opcode==7'b0110011));
	assign is_b=(opcode==7'b1100011);
	assign is_jal=(opcode==7'b1101111);
	assign is_jalr=(opcode==7'b1100111);
	assign is_loa=(opcode==7'b0000011);
	assign is_sto=(opcode==7'b0100011);
	assign is_aui=(opcode==7'b0110111);
	assign is_auipc=(opcode==7'b0010111);
	assign is_mul=(opcode==7'b0110011&&func7[0]==1);

	always @(*)
	begin
		case(current_state)
			INIT: begin
				next_state=IF;
			end
			IF: begin
				if (Inst_Req_Ready) next_state=IW;
				else next_state=IF;
			end
			IW: begin
				if (Inst_Valid) next_state=ID;
				else next_state=IW;
			end
			ID: begin
				if (IR==0) next_state=IF;
				else next_state=EX;
			end
			EX: begin
				if (is_b) next_state=IF;
				else if (is_sto) next_state=ST;
				else if (is_loa) next_state=LD;
				else next_state=WB;
			end
			ST: begin
				if (Mem_Req_Ready) next_state=IF;
				else next_state=ST;
			end
			WB: begin
				next_state=IF;
			end
			LD: begin
				if (Mem_Req_Ready) next_state=RDW;
				else next_state=LD;
			end
			RDW: begin
				if (Read_data_Valid) next_state=WB;
				else next_state=RDW;
			end
		endcase	
	end

	wire [3:0] ALUop;
	wire [31:0] alu_A;
	wire [31:0] alu_B;
	wire [3:0] op;
	wire Zero;
	wire [31:0] alu_result;
	alu alu_inst (
        .A(              alu_A),
        .B(              alu_B),
        .ALUop(          ALUop),
        .Zero(            Zero),
        .Result(    alu_result)
    	);

	wire [31:0] shifter_A;
	wire [4:0] shifter_B;
	wire [1:0] Shiftop;
	wire [31:0] shifter_result;
    	shifter shifter_inst (
        .A(          shifter_A),
        .B(          shifter_B),
        .Shiftop(      Shiftop),
        .Result(shifter_result)
    	);

	wire RF_wen;
	wire [4:0] RF_waddr;
	wire [4:0] RF_raddr1;
	wire [4:0] RF_raddr2;
	wire [31:0] RF_wdata;
	wire [31:0] RF_rdata1;
	wire [31:0] RF_rdata2;
    	reg_file reg_file_inst (
        .clk(              clk),
        .waddr(       RF_waddr),
        .raddr1(     RF_raddr1),
        .raddr2(     RF_raddr2),
        .wen(           RF_wen),
        .wdata(       RF_wdata),
        .rdata1(     RF_rdata1),
        .rdata2(     RF_rdata2)
	);
	
	assign ALUop=	(is_loa||is_sto||is_jal||is_jalr||is_aui||is_auipc)? 4'b0010:
			(is_mul) ? 4'b1000:
			(is_b)? 
				(func3[2:1]==2'b00)? 4'b0110:
				(func3[2:1]==2'b10)? 4'b0111:
				4'b0011:
			(is_calu)?
				(func3==3'b000)?4'b0010:
				(func3==3'b010)?4'b0111:
				(func3==3'b011)?4'b0011:
				(func3==3'b100)?4'b0100:
				(func3==3'b110)?4'b0001:
				4'b0000:
			(is_cal)?
				(func3==3'b000&&func7[5]==0)?4'b0010:
				(func3==3'b000&&func7[5]==1)?4'b0110:
				(func3==3'b010)?4'b0111:
				(func3==3'b011)?4'b0011:
				(func3==3'b100)?4'b0100:
				(func3==3'b110)?4'b0001:
				4'b0000:				
			0;
	assign alu_A=	(is_aui)? 0:
			(is_auipc||is_jal)? PC_pre:
			RF_rdata1;
	assign alu_B=	(is_shi)? shamt:
			(is_jalr||is_loa)? {{20{I_imm[11]}},I_imm}:
			(is_calu)? {{20{I_imm[11]}},I_imm}:
			(is_sto)? {{20{S_imm[11]}}, S_imm}:
			(is_aui||is_auipc)? U_imm:
			(is_jal)? {{11{J_imm[20]}},J_imm}:
			RF_rdata2;
    // instantiate shifter
    	assign shifter_A=	RF_rdata1;
	assign shifter_B=	(opcode==7'b0010011)? shamt: RF_rdata2[4:0];
	assign Shiftop=		(func3==3'b001)? 2'b00:
				(func3==3'b101&&func7[5]==0)? 2'b10: 
				2'b11;
    // instantiate reg_file
	assign RF_wen=		(current_state==WB)&&
				((is_b||is_sto)?0:1);
	assign RF_waddr=	rd;
	assign RF_raddr1=	rs1;
	assign RF_raddr2=	rs2;
	reg [31:0] PC_pre;
	always @(posedge clk) begin
		if (rst) begin
            		PC_pre <= 32'b0;
        	end
        	else
		if (current_state==ID) 
			PC_pre <=PC;
		else PC_pre<=PC_pre;
	end
	assign RF_wdata=	(is_shi)?shifter_result:
				(is_jal||is_jalr)?PC_pre+4:
				(is_loa) ?
					(func3==3'b000) ? 
						(alu_result[1:0]==2'b00)? {{24{MDR[7]}},MDR[7:0]}:
						(alu_result[1:0]==2'b01)? {{24{MDR[15]}},MDR[15:8]}:
						(alu_result[1:0]==2'b10)? {{24{MDR[23]}},MDR[23:16]}:
						{{24{MDR[31]}},MDR[31:24]}:
					(func3==3'b001) ? 
						(alu_result[1]==0)? {{16{MDR[15]}},MDR[15:0]}:
						{{16{MDR[31]}},MDR[31:16]}:
					(func3==3'b100) ? 
						(alu_result[1:0]==2'b00)? {24'b0,MDR[7:0]}:
						(alu_result[1:0]==2'b01)? {24'b0,MDR[15:8]}:
						(alu_result[1:0]==2'b10)? {24'b0,MDR[23:16]}:
						{24'b0,MDR[31:24]}:
					(func3==3'b101) ? 
						(alu_result[1]==0)? {16'b0,MDR[15:0]}:
						{16'b0,MDR[31:16]}:
					MDR:
				alu_result;

	assign Address=		{alu_result[31:2],2'b0};
	assign MemWrite=	current_state==ST;
	assign Write_data=	(func3==3'b000)?{4{RF_rdata2[7:0]}}:
				(func3==3'b001)?{2{RF_rdata2[15:0]}}:
				(func3==3'b010)?RF_rdata2:
				0;

	assign Write_strb=	(func3==3'b000)?4'b0001<<alu_result[1:0]:
				(func3==3'b001)?4'b0011<<{alu_result[1], 1'b0}:
				(func3==3'b010)?4'b1111:
				0;	
	assign MemRead=		current_state==LD;
	assign Read_data_Ready=	current_state==RDW||current_state==INIT;

	wire [31:0] PC_follow;
	wire [31:0] PC4;
	assign PC4=PC+4;
	assign PC_follow=	(is_b&&(func3==3'b000&&Zero||func3==3'b001&&!Zero||func3==3'b100&&alu_result||func3==3'b101&&!alu_result||func3==3'b110&&alu_result||func3==3'b111&&!alu_result))?PC+{{19{B_imm[12]}},B_imm}:
				(is_jal)?alu_result:
				(is_jalr)?alu_result&~1:
				PC4;
	always @(posedge clk) begin
		if (rst) begin
            		PC <= 32'b0;
        	end
        	else
		if (current_state==EX||current_state==ID&&IR==0) 
			PC <=	PC_follow;
		else PC<=PC;
	end

	reg [31:0] mem_cycle;
	always @ (posedge clk) begin
		if (rst==1) mem_cycle<=32'b0;
		else mem_cycle<=mem_cycle+1;
	end
	assign cpu_perf_cnt_0=mem_cycle;
	reg [31:0] inst_cnt;
	always @(posedge clk ) begin
		if(rst) inst_cnt <= 32'b0;
		else if(current_state==IF) inst_cnt <= inst_cnt + 32'b1;
	end
	assign cpu_perf_cnt_1 = inst_cnt;
endmodule
