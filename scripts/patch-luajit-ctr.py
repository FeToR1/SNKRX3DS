"""Use CTR's system random service to seed LuaJIT's internal hash PRNG.

This is distinct from LÖVE's game RNG. Keep upstream's security options at
their defaults. Interpreter-only operation is selected by the build flags.
"""
from pathlib import Path
root=Path(__file__).resolve().parent.parent
path=root/'.tools/luajit-src/src/lj_prng.c'
data=path.read_text()
marker='/* SNKRX3DS: seed from the CTR random service. */'
if marker not in data:
    # Include declarations only in the target build, not the host generator.
    anchor='#elif LJ_TARGET_XBOX360\n\nextern int XNetRandom'
    assert data.count(anchor)==1
    data=data.replace(anchor, '#elif defined(__3DS__)\n\n#include <3ds.h>\n\n'+anchor)
    anchor='#if LJ_TARGET_XBOX360\n\n  if (XNetRandom'
    assert data.count(anchor)==1
    data=data.replace(anchor, '''#if defined(__3DS__)
  /* SNKRX3DS: seed from the CTR random service. */
  if (R_SUCCEEDED(psInit())) {
    Result result = PS_GenerateRandomBytes(rs->u, sizeof(rs->u));
    psExit();
    if (R_SUCCEEDED(result)) goto ok;
  }
#elif LJ_TARGET_XBOX360

  if (XNetRandom''')
    path.write_text(data)
print('Applied CTR hash-PRNG seeding; game RNG unchanged.')
