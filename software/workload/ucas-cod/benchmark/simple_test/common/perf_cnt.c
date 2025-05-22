#include "perf_cnt.h"


unsigned long _uptime() {
  // TODO [COD]
  //   You can use this function to access performance counter related with time or cycle.
  volatile unsigned long* cycle_cnt=(unsigned long*)cpu_perf_cnt_0;
  return *cycle_cnt;
}
unsigned long _upinst(){
  volatile unsigned long* Inst_cnt=(unsigned long*)cpu_perf_cnt_1;
  return *Inst_cnt;
}

unsigned _upj(){
  volatile unsigned long* j_cnt=(unsigned long*)cpu_perf_cnt_2;
  return *j_cnt;
}

unsigned long _upmem(){
  volatile unsigned long* mem_cnt=(unsigned long*)cpu_perf_cnt_3;
  return *mem_cnt;
}

unsigned long _upbranch(){
  volatile unsigned long* branch_cnt=(unsigned long*)cpu_perf_cnt_4;
  return *branch_cnt;
}

void bench_prepare(Result *res) {
  // TODO [COD]
  //   Add preprocess code, record performance counters' initial states.
  //   You can communicate between bench_prepare() and bench_done() through
  //   static variables or add additional fields in `struct Result`
  res->msec = _uptime();
  res->inst = _upinst();
  res->j= _upj();
  res->mem= _upmem();
  res->branch = _upbranch();
}

void bench_done(Result *res) {
  // TODO [COD]
  //  Add postprocess code, record performance counters' current states.
  res->msec = _uptime() - res->msec;
  res->inst = _upinst() - res->inst;
  res->j = _upj()- res->j;
  res->mem = _upmem()- res->mem;
  res->branch = _upbranch() - res->branch;
}

