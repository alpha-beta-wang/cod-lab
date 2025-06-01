#include "printf.h"
#include "trap.h"
#include "mul.h"
#include "div.h"
#include <stdlib.h>

#define FRAC_BIT 10

#define RD_ADDR 135106448
#define RD_SIZE_D0 1
#define RD_SIZE_D1 1
#define RD_SIZE_D2 28
#define RD_SIZE_D3 28

#define WEIGHT_ADDR 134217728
#define WEIGHT_SIZE_D0 20
#define WEIGHT_SIZE_D1 1
#define WEIGHT_SIZE_D2 5
#define WEIGHT_SIZE_D3 5

#define WR_ADDR 135108240
#define WR_SIZE_D0 1
#define WR_SIZE_D1 20
#define WR_SIZE_D2 12
#define WR_SIZE_D3 12

#define KERN_ATTR_CONV_PAD 0
#define KERN_ATTR_CONV_STRIDE 1
#define KERN_ATTR_POOL_PAD 0
#define KERN_ATTR_POOL_KERN_SIZE 2
#define KERN_ATTR_POOL_STRIDE 2

//MMIO register address of DNN accelerator
#define GPIO_START_ADDR    0x60030000
#define GPIO_DONE_ADDR     0x60030008

struct size_vec4
{
	unsigned d0;
	unsigned d1;
	unsigned d2;
	unsigned d3;
};

struct mem_addr
{
	unsigned rd_addr;
	unsigned weight_addr;
	unsigned wr_addr;
};

int mul(short a, short b)
{
#ifndef USE_MUL
	int ans = mul_ll(a, b);
#else
	int ans = a * b;
#endif
	return ans;
}

struct mem_addr addr = {RD_ADDR, WEIGHT_ADDR, WR_ADDR};
struct size_vec4 rd_size = {RD_SIZE_D0, RD_SIZE_D1, RD_SIZE_D2, RD_SIZE_D3};
struct size_vec4 wr_size = {WR_SIZE_D0, WR_SIZE_D1, WR_SIZE_D2, WR_SIZE_D3};
struct size_vec4 weight_size = {WEIGHT_SIZE_D0, WEIGHT_SIZE_D1, WEIGHT_SIZE_D2, WEIGHT_SIZE_D3};

struct size_vec4 conv_size;

extern char _binary_data_result_bin_start[];
extern char _binary_data_result_bin_size[];

void convolution()
{
	short *in = (short *)addr.rd_addr;
	short *weight = (short *)addr.weight_addr;
	short *out = (short *)addr.wr_addr;

	unsigned output_offset = 0;
	// unsigned input_offset = 0;

	unsigned input_fm_w = rd_size.d3;
	unsigned input_fm_h = rd_size.d2;

	unsigned pad = KERN_ATTR_CONV_PAD;
	unsigned pad_len = pad << 1;

	unsigned conv_out_w = rd_size.d3 - weight_size.d3 + pad_len;
	unsigned conv_out_h = rd_size.d2 - weight_size.d2 + pad_len;

	unsigned stride = KERN_ATTR_CONV_STRIDE;

	conv_out_w = div(conv_out_w, stride);
	conv_out_h = div(conv_out_h, stride);

	conv_out_w++;
	conv_out_h++;

	conv_size.d0 = wr_size.d0;
	conv_size.d1 = wr_size.d1;
	conv_size.d2 = conv_out_h;
	conv_size.d3 = conv_out_w;

	//TODO: Please add your implementation here
	// 内存分配
    unsigned padded_input_w = input_fm_w + pad_len;
    unsigned padded_input_h = input_fm_h + pad_len;
    short *padded_input = (short *)malloc(padded_input_w * padded_input_h * sizeof(short));

    // 读入
    for (unsigned i = 0; i < padded_input_h; i++) {
        for (unsigned j = 0; j < padded_input_w; j++) {
            if (i >= pad && i < input_fm_h + pad && j >= pad && j < input_fm_w + pad) {
                padded_input[i * padded_input_w + j] = in[(i - pad) * input_fm_w + (j - pad)];
            } else {
                padded_input[i * padded_input_w + j] = 0; // 填充为0
            }
        }
    }

    // convolution
    for (unsigned c = 0; c < conv_size.d0; c++) { // 遍历输出通道
        for (unsigned h = 0; h < conv_out_h; h++) { // 遍历行
            for (unsigned w = 0; w < conv_out_w; w++) { // 遍历列
                short sum = 0;
                for (unsigned ky = 0; ky < weight_size.d2; ky++) { // 遍历卷积核每一行
                    for (unsigned kx = 0; kx < weight_size.d3; kx++) { // 遍历卷积核每一列
                        unsigned input_y = h * stride + ky;
                        unsigned input_x = w * stride + kx;
                        sum += padded_input[input_y * padded_input_w + input_x] * weight[(c * weight_size.d1 + ky) * weight_size.d3 + kx];
                    }
                }
                out[output_offset + h * conv_out_w + w] = sum;
            }
        }
        output_offset += conv_out_h * conv_out_w;
    }

    free(padded_input);

}

void pooling()
{
	short *out = (short *)addr.wr_addr;

	unsigned output_offset = 0;
	// unsigned input_offset = 0;

	unsigned input_fm_w = conv_size.d3;
	unsigned input_fm_h = conv_size.d2;

	unsigned pad = KERN_ATTR_POOL_PAD;
	unsigned pad_len = pad << 1;

	unsigned pad_w_test = conv_size.d3 - KERN_ATTR_POOL_KERN_SIZE;
	unsigned pad_h_test = conv_size.d2 - KERN_ATTR_POOL_KERN_SIZE;

	unsigned pool_out_w = pad_w_test + pad_len;
	unsigned pool_out_h = pad_h_test + pad_len;

	unsigned stride = KERN_ATTR_POOL_STRIDE;

	unsigned pad_w_test_remain = pad_w_test - mul(div(pad_w_test, stride), stride);
	unsigned pad_h_test_remain = pad_h_test - mul(div(pad_h_test, stride), stride);

	pool_out_w = div(pool_out_w, stride);
	pool_out_h = div(pool_out_h, stride);
	pool_out_w++;
	pool_out_h++;

	if ((!pad) && (pad_w_test_remain || pad_h_test_remain))
	{
		pool_out_w++;
		pool_out_h++;
	}

	//TODO: Please add your implementation here
	unsigned padded_pool_w = conv_size.d3 + pad_len;
    unsigned padded_pool_h = conv_size.d2 + pad_len;
    short *padded_pool_input = (short *)malloc(padded_pool_w * padded_pool_h * sizeof(short));

    // 读入
    for (unsigned i = 0; i < padded_pool_h; i++) {
        for (unsigned j = 0; j < padded_pool_w; j++) {
            if (i >= pad && i < conv_size.d2 + pad && j >= pad && j < conv_size.d3 + pad) {
                padded_pool_input[i * padded_pool_w + j] = out[(i - pad) * conv_size.d3 + (j - pad)];
            } else {
                padded_pool_input[i * padded_pool_w + j] = 0; // 填充为0
            }
        }
    }

    // pooling
    output_offset = 0;
    for (unsigned f = 0; f < conv_size.d0; f++) { // 遍历输出通道
        for (unsigned y = 0; y < pool_out_h; y++) { // 遍历行
            for (unsigned x = 0; x < pool_out_w; x++) { // 遍历列
                short max_val = padded_pool_input[y * stride * padded_pool_w + x * stride];
                for (unsigned ky = 0; ky < KERN_ATTR_POOL_KERN_SIZE; ky++) { // 遍历池化核每一行
                    for (unsigned kx = 0; kx < KERN_ATTR_POOL_KERN_SIZE; kx++) { // 遍历池化核每一列
                        unsigned input_y = y * stride + ky;
                        unsigned input_x = x * stride + kx;
                        short val = padded_pool_input[input_y * padded_pool_w + input_x];
                        if (val > max_val) {
                            max_val = val;
                        }
                    }
                }
                out[output_offset + y * pool_out_w + x] = max_val;
            }
        }
        output_offset += pool_out_h * pool_out_w;
    }

    free(padded_pool_input);

}

#ifdef USE_HW_ACCEL
void launch_hw_accel()
{
	volatile int* gpio_start = (void*)(GPIO_START_ADDR);
	volatile int* gpio_done = (void*)(GPIO_DONE_ADDR);

	//TODO: Please add your implementation here
	gpio_start[0] = 1; // 启动加速器
	if (gpio_done[0] == 1)
		gpio_start[0] = 0; // 停止加速器
	
}
#endif

int comparing()
{
	char *out = (char *)addr.wr_addr;
	char *result = (char *)_binary_data_result_bin_start;

#ifdef USE_HW_ACCEL
	int count = (int)_binary_data_result_bin_size + 
		    (16 - WR_SIZE_D3) * 2 * WR_SIZE_D2 * WR_SIZE_D1;
#else
	int count = (int)_binary_data_result_bin_size;
#endif

	for (int i = 0, j = 0; i < count; i++)
	{
#ifdef USE_HW_ACCEL
		int alignment = i & 0x0000001f;
		if (alignment >= (WR_SIZE_D3 << 1))
			continue;
#endif
		if (*(out + i) != *(result + j))
		{
			printf("Failed! at address %x and %x with data %x and %x\n", out + i, result + j, *(out + i), *(result + j));
			return 1;
		}
		j++;
	}

	printf("Passed!\n");
	return 0;
}

int main()
{

#ifdef USE_HW_ACCEL
	printf("Launching task...\n");
	launch_hw_accel();
#else
	printf("starting convolution\n");
	convolution();
	printf("starting pooling\n");
	pooling();
#endif

	int result = comparing();
	printf("benchmark finished\n");

	if (result == 0) {
		hit_good_trap();
	} else {
		nemu_assert(0);
	}

	return 0;
}
