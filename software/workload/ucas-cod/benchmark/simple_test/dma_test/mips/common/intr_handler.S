.data
last_tail_ptr:
        .word 0

.globl intr_handler
	.align  2
	.type intr_handler, @function
	.section .exception

intr_handler:
	# TODO: Please add your own interrupt handler for DMA engine 
        # 1. 清除DMA控制寄存器的INTR标志位（地址0x80000000）
    lui     $k0, 0x8000  # 加载DMA控制寄存器地址高16位
    addiu   $k1, $zero, 1 # 设置清除中断标志的值 (1)
    sw      $k1, 0($k0) # 写1清除中断标志位

    # 2. 读取DMA的tail_ptr寄存器（地址0x80000008）并更新last_tail_ptr
    lw      $k1, 8($k0) # 读取tail_ptr值 (0x80000008 = 0x80000000 + 8)
    lui     $k0, %hi(last_tail_ptr) # 加载last_tail_ptr地址高16位
    ori     $k0, $k0, %lo(last_tail_ptr) # 组合完整地址
    sw      $k1, 0($k0) # 更新last_tail_ptr的值

    # 3. 中断返回
    eret                            # 返回被中断的代码