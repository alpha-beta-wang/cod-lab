#include "perf_cnt.h"
#define cpu_perf_cnt_0 0x60010000
#define cpu_perf_cnt_1 0x60010008
#define cpu_perf_cnt_2 0x60011000
#define cpu_perf_cnt_3 0x60011008
#define cpu_perf_cnt_4 0x60012000
#define cpu_perf_cnt_5 0x60012008

unsigned long _uptime() {
  // TODO [COD]
  //   You can use this function to access performance counter related with time or cycle.
  volatile unsigned long* cycle_cnt=(unsigned long*)cpu_perf_cnt_0;
  return *cycle_cnt;
}
// unsigned long _upinst(){
//   volatile unsigned long* Inst_cnt=(unsigned long*)cpu_perf_cnt_1;
//   return *Inst_cnt;
// }

// unsigned long _upvisit(){
//   volatile unsigned long* visit_cnt=(unsigned long*)cpu_perf_cnt_2;
//   return *visit_cnt;
// }

// unsigned long _updelay(){
//   volatile unsigned long* delay_cnt=(unsigned long*)cpu_perf_cnt_3;
//   return *delay_cnt;
// }

// unsigned long _upjump(){
//   volatile unsigned long* jump_cnt=(unsigned long*)cpu_perf_cnt_4;
//   return *jump_cnt;
// }

// unsigned long _upnop(){
//   volatile unsigned long* nop_cnt=(unsigned long*)cpu_perf_cnt_5;
//   return *nop_cnt;
// }
void bench_prepare(Result *res) {
  // TODO [COD]
  //   Add preprocess code, record performance counters' initial states.
  //   You can communicate between bench_prepare() and bench_done() through
  //   static variables or add additional fields in `struct Result`
  res->msec = _uptime();
  // res->inst = _upinst();
  // res->visit= _upvisit();
  // res->delay= _updelay();
  // res->jump = _upjump();
  // res->nop  = _upnop();
}

void bench_done(Result *res) {
  // TODO [COD]
  //  Add postprocess code, record performance counters' current states.
  res->msec = _uptime() - res->msec;
  // res->inst = _upinst() - res->inst;
  // res->visit= _upvisit()- res->visit;
  // res->delay= _updelay()- res->delay;
  // res->jump = _upjump() - res->jump;
  // res->nop  = _upnop()  - res->nop;
}

