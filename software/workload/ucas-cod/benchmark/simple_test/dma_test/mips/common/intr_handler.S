.data
last_tail_ptr:
        .word 0

.globl intr_handler
	.align  2
	.type intr_handler, @function
	.section .exception

intr_handler:
	# TODO: Please add your own interrupt handler for DMA engine 
        # 读取当前控制寄存器值 (0x0014)
        lui     $k0, 0x0000 # 加载高16位地址
        ori     $k0, $k0, 0x0014 # 组合完整地址 (0x0014)
        lw      $k1, 0($k0) # 读控制寄存器值
        
        # 设置中断标志位 (第31位)
        lui     $at, 0x8000  # 掩码 0x80000000 (第31位)
        or      $k1, $k1, $at  # 设置第31位为1 (写1清除中断)
        sw      $k1, 0($k0)  # 写回控制寄存器
        
        # 读tail_ptr寄存器 (0x0008)
        lui     $k0, 0x0000   # 加载基地址
        ori     $k0, $k0, 0x0008 # 组合tail_ptr地址 (0x0008)
        lw      $k1, 0($k0)   # 读tail_ptr值
        
        # 更新last_tail_ptr
        lui     $k0, %hi(last_tail_ptr)  # 加载last_tail_ptr地址高16位
        ori     $k0, $k0, %lo(last_tail_ptr) # 组合完整地址
        sw      $k1, 0($k0)  # 更新last_tail_ptr的值
        
        # 中断返回
        eret