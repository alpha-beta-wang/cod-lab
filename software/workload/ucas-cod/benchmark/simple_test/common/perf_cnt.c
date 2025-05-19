#include "perf_cnt.h"

volatile unsigned long * const Cycle_count = (void *)cpu_perf_cnt_0;
volatile unsigned long * const Instruction_count = (void *)cpu_perf_cnt_1;

unsigned long _uptime() {
  // TODO [COD]
  //   You can use this function to access performance counter related with time or cycle.

  return (*Cycle_count);
}

unsigned long _instr_cnt() {
  return (*Instruction_count);
}

void bench_prepare(Result *res) {
  // TODO [COD]
  //   Add preprocess code, record performance counters' initial states.
  //   You can communicate between bench_prepare() and bench_done() through
  //   static variables or add additional fields in `struct Result`
  res->msec = _uptime();
  res->instr_cnt = _instr_cnt();
}

void bench_done(Result *res) {
  // TODO [COD]
  //  Add postprocess code, record performance counters' current states.
  res->msec = _uptime() - res->msec;
  res->instr_cnt = _instr_cnt() - res->instr_cnt;
}

