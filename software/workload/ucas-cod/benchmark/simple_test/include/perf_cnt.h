
#ifndef __PERF_CNT__
#define __PERF_CNT__

#define cpu_perf_cnt_0 0x60010000
#define cpu_perf_cnt_1 0x60010008
#define cpu_perf_cnt_2 0x60011000
#define cpu_perf_cnt_3 0x60011008
#define cpu_perf_cnt_4 0x60012000
#define cpu_perf_cnt_5 0x60012008

#ifdef __cplusplus
extern "C" {
#endif

typedef struct Result {
	int pass;
	unsigned long msec;
	unsigned long inst;
	unsigned long j;
	unsigned long mem;
	unsigned long branch;
} Result;

void bench_prepare(Result *res);
void bench_done(Result *res);

#endif
