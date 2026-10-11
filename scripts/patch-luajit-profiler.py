"""Opt-in CTR timer for LuaJIT's existing statistical profiler.

Default release builds do not define SNKRX_CTR_PROFILE and retain no timer thread.
Keep upstream's hook locking/dispatch/callback architecture; only port the timer.
"""
from pathlib import Path
root=Path(__file__).resolve().parent.parent
src=root/'.tools/luajit-src/src'
p=src/'lj_arch.h'; data=p.read_text()
marker='#elif defined(SNKRX_CTR_PROFILE)'
# buildvm runs on Windows but generates the target interpreter. Both must see
# identical LJ_HASPROFILE, otherwise profile dispatch points outside the VM.
data=data.replace('#elif defined(__3DS__) && defined(SNKRX_CTR_PROFILE)',marker)
if marker not in data:
    anchor='#elif LJ_TARGET_POSIX\n#define LJ_HASPROFILE'
    assert data.count(anchor)==1
    data=data.replace(anchor,marker+'\n#define LJ_HASPROFILE 1\n#define LJ_PROFILE_CTR 1\n'+anchor)
p.write_text(data)
p=src/'lj_profile.c'; data=p.read_text()
marker='/* SNKRX3DS: diagnostic CTR profiling timer. */'
if marker not in data:
    anchor='#elif LJ_PROFILE_PTHREAD\n\n#include <pthread.h>'
    assert data.count(anchor)==1
    data=data.replace(anchor,'''/* SNKRX3DS: diagnostic CTR profiling timer. */
#elif LJ_PROFILE_CTR
#include <3ds.h>
#define profile_lock(ps) LightLock_Lock(&(ps)->lock)
#define profile_unlock(ps) LightLock_Unlock(&(ps)->lock)

'''+anchor)
    anchor='#elif LJ_PROFILE_PTHREAD\n  pthread_mutex_t lock;'
    assert data.count(anchor)==1
    data=data.replace(anchor,'''#elif LJ_PROFILE_CTR
  LightLock lock;
  Thread thread;
  volatile int abort;
'''+anchor)
    anchor='static void profile_trigger(ProfileState *ps)\n{\n  global_State *g = ps->g;'
    assert data.count(anchor)==1
    data=data.replace(anchor,anchor+'\n  if (!g) return; /* Stop can clear g before the timer thread joins. */')
    anchor='#elif LJ_PROFILE_PTHREAD\n\n/* POSIX timer thread. */'
    assert data.count(anchor)==1
    data=data.replace(anchor,'''#elif LJ_PROFILE_CTR

static void profile_thread(void *argument)
{
  ProfileState *ps = (ProfileState *)argument;
  while (!ps->abort) {
    svcSleepThread((s64)ps->interval * 1000000);
    if (!ps->abort) profile_trigger(ps);
  }
}
static void profile_timer_start(ProfileState *ps)
{
  LightLock_Init(&ps->lock);
  ps->abort = 0;
  /* One priority above the main thread, so busy interpreter loops get sampled. */
  ps->thread = threadCreate(profile_thread, ps, 0x4000, 0x2f, -2, false);
  if (!ps->thread) ps->abort = 1;
}
static void profile_timer_stop(ProfileState *ps)
{
  ps->abort = 1;
  if (ps->thread) {
    threadJoin(ps->thread, U64_MAX);
    threadFree(ps->thread);
    ps->thread = NULL;
  }
}

'''+anchor)
    p.write_text(data)
print('Prepared optional CTR statistical profiler; release remains disabled.')
