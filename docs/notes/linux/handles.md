# Guest handles crashing the Win32 compat layer (obj_of)

Area: linux · Status: fixed · Issues: PR #38 · Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
Untagged guest values reached the Win32 compat layer as handles and were cast to objects, which crashed on Linux.
Objects now live in one reserved arena, and a handle is valid only if it points at a live slot there.

## Symptom
A crash in `win32_compat.c` on SetEvent: the guest passed a KEVENT it never registered, and the host dereferenced it
(host address 0x106B6C).

## Where
- `xboxrecomp/src/platform/win32_compat.c` `obj_of`: arena check, then `refcount > 0`.
- Result on bad handle: `ERROR_INVALID_HANDLE` / `WAIT_FAILED`.

## Cause
Untagged guest values were cast straight to host objects; the Details bullet has the source wording.

## Fix
Commit `28c6b46` (Build and run the game natively on Linux): objects are allocated in one reserved arena, and
`obj_of` checks the handle against it before use.
```c
static pthread_mutex_t s_arena_lock = PTHREAD_MUTEX_INITIALIZER;

static w32_object *obj_of(HANDLE h)
{
    uintptr_t p = (uintptr_t)h, b = (uintptr_t)s_arena;
    w32_object *o;

    if (!s_arena || p < b || p >= b + OBJ_ARENA_SLOTS * sizeof(w32_object)
            || (p - b) % sizeof(w32_object))
        return NULL;
    o = (w32_object *)h;
    return o->refcount > 0 ? o : NULL;
}
```

## Details
- Handles: the bridge passes untagged guest values through as handles (KeSetEvent on a KEVENT it never registered). Win32 rejects them; `win32_compat.c` cast them to objects and crashed (SetEvent on host 0x106B6C). Objects now live in one reserved arena (`obj_of`): a handle is valid only as a live slot there, else ERROR_INVALID_HANDLE / WAIT_FAILED.
