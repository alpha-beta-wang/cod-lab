`timescale 10ns / 1ns

module custom_cpu(
	input         clk,
	input         rst,

	//Instruction request channel
	output reg [31:0] PC,
	output            Inst_Req_Valid,
	input             Inst_Req_Ready,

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
//simple_cpu端口设置
wire			RF_wen;//寄存器写使能
reg [4:0]		RF_waddr;//寄存器写地址
reg [31:0]		RF_wdata;//写入值
wire [31:0]     result;//ALU和移位模块的结果
//分解指令的各段
	wire [5:0]    opcode     = Valid_Instruction[31:26];
    wire [4:0]    rs         = Valid_Instruction[25:21];
	wire [4:0]    rt         = Valid_Instruction[20:16];
	wire [4:0]    rd         = Valid_Instruction[15:11];
	wire [4:0]    shamt      = Valid_Instruction[10:6];
	wire [5:0]    func       = Valid_Instruction[5:0];
    wire [15:0]   imm        = Valid_Instruction[15:0];
	wire [25:0]   target     = Valid_Instruction[25:0];
//判断指令类型及相关操作符
    wire Rtype;//Rtype指令,和Ityp一起决定ALU使用的是否是立即数
	wire Regimn;//regimn指令
	wire Jtype;//jtype指令
	wire branch;//Ityoe指令中的分支指令
	wire Itype;//Itype指令中的计算指令
	wire jump;//跳转指令
	wire mov;//mov指令
	wire shift;//移位指令
	wire lui;//特殊跳转指令lui
	wire MemRead_origin;
	wire MemWrite_origin;
	assign lui    = opcode == 6'b001111;
		assign {Rtype,Regimn,Jtype,branch,Itype,MemRead_origin,MemWrite_origin} = {opcode == 6'b000000,
	                                      opcode == 6'b000001,
										  opcode[5:1] == 5'b00001,
										  opcode[5:2] == 4'b0001,
										  opcode[5:3] == 3'b001 & lui != 1,
										  opcode[5] & (~opcode[3]),
										  opcode[5] & opcode[3]};
	assign jump   = Rtype & ({func[5:3],func[1]} == 4'b0010);
	assign mov    = Rtype & ({func[5:3],func[1]} == 4'b0011);
	assign shift  = Rtype & (func[5:3]           == 3'b000 );

/* The following signal is leveraged for behavioral simulation, 
* which is delivered to testbench.
*
* STUDENTS MUST CONTROL LOGICAL BEHAVIORS of THIS SIGNAL.
*
* inst_retired (70-bit): detailed information of the retired instruction,
* mainly including (in order) 
* { 
*   reg_file write-back enable  (69:69,  1-bit),
*   reg_file write-back address (68:64,  5-bit), 
*   reg_file write-back data    (63:32, 32-bit),  
*   retired PC                  (31: 0, 32-bit)
* }
*
*/
//wire [69:0] inst_retire;
  assign inst_retire = {RF_wen , RF_waddr , RF_wdata, PC};
  reg  [9:0]  current_state;
  reg  [9:0]  next_state;
  reg  [31:0] Valid_Instruction; //译码阶段接受的指令
  reg  [31:0] changed_pc;        //译码阶段就计算出来的PC更新值，在EX状态时赋值给PC
  wire  [4:0]  changed_RF_waddr;
  wire  [31:0] changed_RF_wdata;  //译码阶段就计算出来，在WB状态时赋值
// TODO: Please add your custom CPU code here
  localparam INIT = 10'b0000000001,
             IF   = 10'b0000000010,
			 IW   = 10'b0000000100,
			 ID   = 10'b0000001000,
			 EX   = 10'b0000010000,
			 LD   = 10'b0000100000,
			 ST   = 10'b0001000000,
			 WB   = 10'b0010000000,
			 RDW  = 10'b0100000000,
			 INTR = 10'b1000000000;

reg intr_mask;                     // 中断屏蔽寄存器
reg [31:0] EPC;                    // 异常程序计数器
wire inst_ERET;
//第一阶段
  always @(posedge clk) begin
	if(rst==1'b1)
	   current_state <= INIT;
	else
	   current_state <= next_state;
  end
//第二阶段 
  always @(*) begin
	case(current_state) 
      INIT:begin
             if(!rst) begin
		       next_state=IF;
             end
              else
               next_state=INIT;
	  end
	  IF:begin 
		if(~intr_mask & intr)
		  next_state=INTR;
		else if(Inst_Req_Ready & Inst_Req_Valid)
		  next_state=IW;
		else
		  next_state=IF;
	  end
	  INTR:begin 
		next_state=IF;
	  end
	  IW:begin
		if(Inst_Valid & Inst_Ready)
		  next_state=ID;
		else
		  next_state=IW;
	  end
	  ID:begin
		if(Valid_Instruction==32'b0)
		  next_state=IF;
		else
		  next_state=EX;
	  end
	  EX:begin
        if(inst_ERET || Regimn || branch || (Jtype && (opcode[0]==0)))
		  next_state=IF;
		else if(Rtype || Itype || lui || (Jtype && (opcode[0]==1)))
		  next_state=WB;
		else if(MemRead_origin)
		  next_state=LD;
		else if(MemWrite_origin)
		  next_state=ST;
		else
		  next_state=IF;
	  end
	  LD:begin
		if(Mem_Req_Ready & MemRead)
		  next_state=RDW;
		else
		  next_state=LD;
	  end
	  ST:begin
		if(Mem_Req_Ready & MemWrite)
		  next_state=IF;
		else
		  next_state=ST;
	  end
	  RDW:begin
		if(Read_data_Valid & Read_data_Ready)
		  next_state=WB;
		else
		  next_state=RDW;
	  end
	  WB:
	    next_state=IF;
	  default: 
	    next_state=INIT;
    endcase
  end
//第三阶段
  assign Inst_Req_Valid=(current_state==IF & ~(~intr_mask & intr));
  assign Inst_Ready=(current_state==IW || current_state==INIT);
  assign Read_data_Ready=(current_state==INIT || current_state==RDW);
  assign MemRead=(current_state==LD);
  assign MemWrite=(current_state==ST);
  assign inst_ERET=opcode[5:0]==6'b010000 & func[5:0]==6'b011000;
  always @(posedge clk) begin
	if(current_state==EX && (Rtype || Itype || lui || (Jtype && (opcode[0]==1)))) begin 
	  RF_waddr <= changed_RF_waddr;
	  RF_wdata <= changed_RF_wdata;
	end
	else if(current_state==ST) begin 
	  RF_waddr <= changed_RF_waddr;
	  RF_wdata <= changed_RF_wdata;
	end
	else if(current_state==RDW) begin 
	  RF_waddr <= changed_RF_waddr;
	  RF_wdata <= changed_RF_wdata;
	end
	else begin
	  RF_waddr <= RF_waddr;
	  RF_wdata <= RF_wdata;
	end
  end
 //从内存中读取指令
  always @(posedge clk) begin 
	Valid_Instruction=(current_state==IW && Inst_Valid==1) ? Instruction:Valid_Instruction;
  end
  //保留现场
  always @(posedge clk)begin
	if(current_state==INTR)begin
		EPC <= PC;
	end
  end
  always @(posedge clk)begin
	if(rst)
	  intr_mask <= 1'b0;
	else if(current_state==INTR)
	  intr_mask <= 1'b1;
	else if(current_state==EX & inst_ERET)
	  intr_mask <= 1'b0;
	else
	  intr_mask <= intr_mask;
  end
  //PC值
   wire is_jump;
   reg [31:0] pc_next;
   reg [31:0] pc_add4;
   assign is_jump = (jump | Jtype)    ? 1 :
                    (branch | Regimn) ? (
                               opcode[2:1]== 2'b10 ? opcode[0] ^zero :
                               opcode[2:1]==2'b11 ? opcode[0] ^ ( result_alu[31] || zero):
                                                      rt[0] ^ (result_alu[0] == 1'b1)):0;
 //PC值的更新
  always @(posedge clk) begin
	if(rst)begin
		pc_add4<=32'b0;
	end
	else if(current_state==IW)begin
		pc_add4<=PC+4;
	end
  end
  always @(posedge clk) begin
	if(rst)begin
		pc_next<=32'b0;
	end
	else if(current_state==ID)begin
		pc_next<=(branch | Regimn) ? (PC + 4 +imm_32) :
                   opcode[1] ? {pc_add4[31:28],target,2'b00}:
                                                       A_reg;
	end
	else 
	    pc_next<=pc_next;
  end
  always @(posedge clk) begin 
	if(rst)begin
		PC<=32'b0;
	end
	else if(current_state==INTR)
	  PC <= 32'h100;
	else if(current_state==EX)begin
		if(is_jump)begin
			PC<=pc_next;
		end
		else if(inst_ERET)
		    PC <= EPC;
		else begin
			PC<=pc_add4;
		end
	end
	else if(current_state==ID && Valid_Instruction==32'b0)
	  PC<=pc_add4;
	else
	  PC<=PC;
  end
//程序计数器
 //周期计数器
 reg [31:0] cycle_cnt;
 always @(posedge clk) begin 
   if(rst)
     cycle_cnt <= 32'b0;
   else
     cycle_cnt <= cycle_cnt+32'b1;
 end 
 assign cpu_perf_cnt_0=cycle_cnt;
 //完成指令数
 reg [31:0] Inst_cnt;
 always @(posedge clk) begin
    if(rst)
	  Inst_cnt <= 32'b0;
	else if(current_state==IF)
	  Inst_cnt <= Inst_cnt+32'b1;
	else
	  Inst_cnt <= Inst_cnt; 
 end 
 assign cpu_perf_cnt_1=Inst_cnt;
  //访存指令数
  reg [31:0] visit_cnt;
  always @(posedge clk) begin
	if(rst)
	  visit_cnt <= 32'b0;
	else if((current_state == LD || current_state == ST) && Mem_Req_Ready)
	  visit_cnt <= visit_cnt+32'b1;
	else
	  visit_cnt <= visit_cnt;
  end
  assign cpu_perf_cnt_2=visit_cnt;	 
  //访存延时
  reg [31:0] delay_cnt;
  always @(posedge clk) begin 
	if(rst)
	  delay_cnt <= 32'b0;
	else if(((current_state == LD || current_state == ST) && !Mem_Req_Ready)
	        || (current_state == RDW && !Read_data_Valid))
	  delay_cnt <= delay_cnt+32'b1;
	else
	  delay_cnt <= delay_cnt;
  end
 assign cpu_perf_cnt_3=delay_cnt;
 //跳转发生
  reg [31:0] jump_cnt;
  always @(posedge clk) begin
	if(rst)
	  jump_cnt <= 32'b0;
	else if(current_state == EX && (next_state == WB || next_state == IF))
      jump_cnt <= jump_cnt+32'b1;
	else
	  jump_cnt <= jump_cnt;
  end
 assign cpu_perf_cnt_4=jump_cnt;	  
 //不发生指令s
  reg [31:0] nop_cnt;
  always @(posedge clk) begin 
	if(rst)
	  nop_cnt <= 32'b0;
	else if(!(|Valid_Instruction))
	  nop_cnt <= nop_cnt+32'b0;
	else
	  nop_cnt <= nop_cnt;
  end
 assign cpu_perf_cnt_5=nop_cnt;
//simple_cpu代码
//立即数的扩展
   wire [31:0]  imm_32;
   wire [31:0]  imm_32_0E;
   wire [31:0]  imm_32_SE;
   wire [31:0]  imm_32_SE00;//用于跳转指令的imm(SE) || 00
   wire [31:0]  imm_32_lui;//用于Lui指令
   assign imm_32_SE00 = {{14{imm[15]}},imm,2'b00};
   assign imm_32_0E   = {{16{1'b0}},imm};
   assign imm_32_SE   = {{16{imm[15]}},imm};
   assign imm_32_lui  = {imm,{16{1'b0}}};
   assign imm_32    = (opcode == 6'b001100 || opcode == 6'b001101 || opcode == 6'b001110) ? imm_32_0E :
                       opcode[5:3] == 3'b000                                              ? imm_32_SE00 :
					   opcode[5:0] == 6'b001111                                           ? imm_32_lui :
					                                                                        imm_32_SE;

//寄存器输出信号
	wire [4:0]  raddr1_reg;//寄存器读地址
	wire [4:0]  raddr2_reg;
	wire [31:0] B_reg;//reg中取出的B
	wire [31:0] A_reg;//reg中取出的A
    wire [31:0]  mem_data;//需要写进寄存器的数据

	assign raddr1_reg = rs;
	assign raddr2_reg = rt;
	assign changed_RF_waddr   = ({5{Rtype == 1 }}   & rd)
	                  | ({5{Itype == 1 | MemRead_origin == 1 | lui == 1}}  & rt)
					  | ({5{Jtype == 1}}  & 5'b11111);//Jtype指令中，特殊寄存器地址$ra

	assign RF_wen     =(current_state==WB) && 
					                     (((Rtype  == 1) && ( (func[5] == 1'b1 || func[5:3] == 3'b000)
	                                     || (jump == 1 && func[0] == 1) 
					                     || (mov  == 1 && func[0] ^ (B_reg == 32'b0)) ))//mov指令控制写信号
					                     || ((Jtype  == 1) && (opcode[0] == 1))//Jtype指令中jal控制写信号
					                     || (Itype  == 1)//Itype指令中的控制信号
					                     || (MemRead_origin == 1)
					                     || (lui == 1));

	assign changed_RF_wdata = {32{(Rtype == 1 & func[5] == 1) //计算指令
	                      | shift == 1 //移位指令
						  | Itype == 1 }}  & result
					| {32{mov   == 1}} & A_reg
					| {32{MemRead_origin == 1}} & mem_data
					| {32{lui == 1}} & imm_32
					| {32{jump == 1 | Jtype == 1 }} & (PC + 8);

  reg_file instince_reg_file(//reg中数据的取出
		.clk(clk),
		.raddr1(raddr1_reg),
		.raddr2(raddr2_reg),
		.waddr(RF_waddr),
		.wen(RF_wen),
		.wdata(RF_wdata),
		.rdata1(A_reg),
		.rdata2(B_reg)
	);
//ALU的使用
    wire [2:0]   ALUop;
    wire zero;
	wire [31:0]  A_alu;//alu中使用的A输入
	wire [31:0]  B_alu;//alu中使用的B输入
    wire [31:0]  result_alu;
	assign ALUop = ({3{Rtype == 1 & func[5] == 1}}  & (({3{func[3:2] == 2'b00}} & {func[1],2'b10})
	                                             |  ({3{func[3:2] == 2'b01}} & {func[1],1'b0,func[0]})
								                 |  ({3{func[3:2] == 2'b10}} & {~func[0],2'b11})
								                   ))
	             | ({3{Itype == 1}}  & (({3{opcode[2:1] == 2'b00}} & {opcode[1],2'b10})
				                |  ({3{opcode[2]   == 1'b1}}  & {opcode[1],1'b0,opcode[0]})
								|  ({3{opcode[2:1] == 2'b01}} & {~opcode[0],2'b11})))
				 | ({3{Regimn == 1}} & 3'b111)
				 | ({3{branch == 1}} & ({3{opcode[1] == 0}} & 3'b110
				                |  {3{opcode[1] == 1}} & 3'b110))
				 | ({3{MemRead_origin == 1 | MemWrite_origin == 1}} & 3'b010);
	assign A_alu = {32{(Rtype == 1 & jump != 1) | Regimn == 1 | branch == 1 | Itype == 1 | MemRead_origin == 1 | MemWrite == 1}} & A_reg;
	assign B_alu = {32{Rtype == 1 | Regimn ==1 | branch == 1}} & B_reg//使用寄存器中读取的B
	             | {32{Itype == 1 | MemRead_origin == 1 | MemWrite_origin == 1}} & imm_32;//使用立即数
	alu instance_alu (
		.A(A_alu),
		.B(B_alu),
		.ALUop(ALUop),
		.Zero(zero),
		.CarryOut(),
		.Overflow(),
		.Result(result_alu)
	);

//Shift使用
    wire [1:0]  shiftop;
	wire [31:0] result_shift;
	wire [4:0]  shiftlength;//移位长度
	assign shiftop     = {2{(Rtype == 1)}} & func[1:0];
	assign shiftlength = {5{func[2] == 0}} & shamt
	                   | {5{func[2] == 1}} & A_reg[4:0]; 
   shifter instance_shifter(
	    .A(B_reg),
		.B(shiftlength),
		.Shiftop(shiftop),
		.Result(result_shift)
   );
//最后的result
   assign result = (shift == 1) ? result_shift : result_alu;
//访存指令
   wire [31:0]  lb_data;
   wire [31:0]  lh_data;
   wire [31:0]  lbu_data;
   wire [31:0]  lhu_data;
   wire [31:0]  lwl_data;
   wire [31:0]  lwr_data;
   
   assign Address = {result[31:2],2'b00};
   assign lwl_data = ({32{result[1:0] == 2'b00}} & {Read_data[7:0],B_reg[23:0]})
                   | ({32{result[1:0] == 2'b01}} & {Read_data[15:0],B_reg[15:0]})
				   | ({32{result[1:0] == 2'b10}} & {Read_data[23:0],B_reg[7:0]})
				   | ({32{result[1:0] == 2'b11}} & Read_data);
   assign lwr_data = ({32{result[1:0] == 2'b00}} & Read_data)
                   | ({32{result[1:0] == 2'b01}} & {B_reg[31:24],Read_data[31:8]})
				   | ({32{result[1:0] == 2'b10}} & {B_reg[31:16],Read_data[31:16]})
				   | ({32{result[1:0] == 2'b11}} & {B_reg[31:8],Read_data[31:24]});
   assign lb_data  = ({32{result[1:0] == 2'b00}} & {{24{Read_data[7]}},Read_data[7:0]})
                   | ({32{result[1:0] == 2'b01}} & {{24{Read_data[15]}},Read_data[15:8]})
				   | ({32{result[1:0] == 2'b10}} & {{24{Read_data[23]}},Read_data[23:16]})
				   | ({32{result[1:0] == 2'b11}} & {{24{Read_data[31]}},Read_data[31:24]});
   assign lbu_data = ({32{result[1:0] == 2'b00}} & {{24{1'b0}},Read_data[7:0]})
                   | ({32{result[1:0] == 2'b01}} & {{24{1'b0}},Read_data[15:8]})
				   | ({32{result[1:0] == 2'b10}} & {{24{1'b0}},Read_data[23:16]})
				   | ({32{result[1:0] == 2'b11}} & {{24{1'b0}},Read_data[31:24]});
   assign lh_data = (result[1:0] == 2'b00) ? {{16{Read_data[15]}},Read_data[15:0]}:
				                              {{16{Read_data[31]}},Read_data[31:16]};
   assign lhu_data  = (result[1:0] == 2'b00) ? {{24{1'b0}},Read_data[15:0]}:
				                              {{24{1'b0}},Read_data[31:16]};
   assign mem_data = ({32{opcode[2:0] == 3'b000}} & lb_data)
                   | ({32{opcode[2:0] == 3'b100}} & lbu_data)
				   | ({32{opcode[2:0] == 3'b001}} & lh_data)
				   | ({32{opcode[2:0] == 3'b101}} & lhu_data)
				   | ({32{opcode[2:0] == 3'b011}} & Read_data)
				   | ({32{opcode[2:0] == 3'b010}} & lwl_data)
				   | ({32{opcode[2:0] == 3'b110}} & lwr_data);
				   
   wire [31:0] swr_data;
   wire [31:0] swl_data;
   assign swl_data = ({32{result[1:0] == 2'b00}} & {{24{1'b0}},B_reg[31:24]})
                   | ({32{result[1:0] == 2'b01}} & {{16{1'b0}},B_reg[31:16]})
				   | ({32{result[1:0] == 2'b10}} & {{8{1'b0}},B_reg[31:8]})
				   | ({32{result[1:0] == 2'b11}} & B_reg);
   assign swr_data = ({32{result[1:0] == 2'b11}} & {B_reg[7:0],{24{1'b0}}})
                   | ({32{result[1:0] == 2'b10}} & {B_reg[15:0],{16{1'b0}}})
				   | ({32{result[1:0] == 2'b01}} & {B_reg[23:0],{8{1'b0}}})
				   | ({32{result[1:0] == 2'b00}} & B_reg);
   assign Write_data = ({32{opcode == 6'b101000}} & B_reg<<(8*result[1:0]))
                     | ({32{opcode == 6'b101001}} & B_reg<<(16*result[1]))
					 | ({32{opcode == 6'b101011}} & B_reg)
					 | ({32{opcode == 6'b101010}} & swl_data)
					 | ({32{opcode == 6'b101110}} & swr_data);
   wire [3:0] strb_1;
   wire [3:0] strb_2;
   wire [3:0] strb_3 = 4'b1111;
   wire [3:0] strb_4;
   wire [3:0] strb_5;
   assign strb_1[0] = (result[1:0] == 2'b00);
   assign strb_1[1] = (result[1:0] == 2'b01);
   assign strb_1[2] = (result[1:0] == 2'b10);
   assign strb_1[3] = (result[1:0] == 2'b11);
   assign strb_2[1:0] = {2{result[1] == 1'b0}};
   assign strb_2[3:2] = {2{result[1] == 1'b1}};
   assign strb_4 = 4'b1111 >> (3 - result[1:0]);
   assign strb_5 = 4'b1111 << result[1:0];
   assign Write_strb = ({4{opcode[2:0] == 3'b000}} & strb_1)
                     | ({4{opcode[2:0] == 3'b001}} & strb_2)
					 | ({4{opcode[2:0] == 3'b011}} & strb_3)
					 | ({4{opcode[2:0] == 3'b010}} & strb_4)
					 | ({4{opcode[2:0] == 3'b110}} & strb_5);

endmodule
