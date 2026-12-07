#!/usr/bin/env python3
"""Authenticate one user against one PAM service with one password.

Usage: pam-probe.py SERVICE USER PASSWORD

Exit 0 when PAM accepts the password, 1 when it rejects it, 3 when PAM cannot
start the stack. The probe calls pam_start, pam_authenticate, and pam_end
through ctypes, so it needs no PAM development headers and no new package.

The headless scenario uses it to prove the image's real PAM stacks accept the
right password and reject a wrong one. It does not prove a session, a login,
or a keyring unlock; those need a real boot. See docs/headless-testing.md.
"""

from __future__ import annotations

import ctypes
import sys

PAM_SUCCESS = 0
PAM_PROMPT_ECHO_OFF = 1
PAM_PROMPT_ECHO_ON = 2


class PamMessage(ctypes.Structure):
    _fields_ = [("msg_style", ctypes.c_int), ("msg", ctypes.c_char_p)]


class PamResponse(ctypes.Structure):
    _fields_ = [("resp", ctypes.c_void_p), ("resp_retcode", ctypes.c_int)]


CONV = ctypes.CFUNCTYPE(
    ctypes.c_int,
    ctypes.c_int,
    ctypes.POINTER(ctypes.POINTER(PamMessage)),
    ctypes.POINTER(ctypes.POINTER(PamResponse)),
    ctypes.c_void_p,
)


class PamConv(ctypes.Structure):
    _fields_ = [("conv", CONV), ("appdata_ptr", ctypes.c_void_p)]


def main() -> int:
    if len(sys.argv) != 4:
        print("usage: pam-probe.py SERVICE USER PASSWORD", file=sys.stderr)
        return 3
    service, user, password = (a.encode() for a in sys.argv[1:])

    lib = ctypes.CDLL("libpam.so.0")
    libc = ctypes.CDLL("libc.so.6")
    libc.calloc.restype = ctypes.c_void_p
    libc.calloc.argtypes = [ctypes.c_size_t, ctypes.c_size_t]
    libc.strdup.restype = ctypes.c_void_p
    libc.strdup.argtypes = [ctypes.c_char_p]

    lib.pam_start.argtypes = [ctypes.c_char_p, ctypes.c_char_p,
                              ctypes.POINTER(PamConv), ctypes.POINTER(ctypes.c_void_p)]
    lib.pam_start.restype = ctypes.c_int
    lib.pam_authenticate.argtypes = [ctypes.c_void_p, ctypes.c_int]
    lib.pam_authenticate.restype = ctypes.c_int
    lib.pam_end.argtypes = [ctypes.c_void_p, ctypes.c_int]
    lib.pam_end.restype = ctypes.c_int
    lib.pam_strerror.argtypes = [ctypes.c_void_p, ctypes.c_int]
    lib.pam_strerror.restype = ctypes.c_char_p

    def conv(count, msg, resp, _data):
        # PAM frees the response array and each response with free(3), so the
        # array and the strings must come from the C allocator, not Python.
        block = libc.calloc(count, ctypes.sizeof(PamResponse))
        for i in range(count):
            style = msg[i].contents.msg_style
            if style in (PAM_PROMPT_ECHO_OFF, PAM_PROMPT_ECHO_ON):
                slot = ctypes.cast(block + i * ctypes.sizeof(PamResponse),
                                   ctypes.POINTER(ctypes.c_void_p))
                slot[0] = libc.strdup(password)
        ctypes.cast(resp, ctypes.POINTER(ctypes.c_void_p))[0] = block
        return PAM_SUCCESS

    callback = CONV(conv)
    conversation = PamConv(callback, None)
    handle = ctypes.c_void_p()
    rc = lib.pam_start(service, user, ctypes.byref(conversation), ctypes.byref(handle))
    if rc != PAM_SUCCESS:
        print(f"start_error={rc}", file=sys.stderr)
        return 3
    rc = lib.pam_authenticate(handle, 0)
    message = lib.pam_strerror(handle, rc).decode(errors="replace")
    lib.pam_end(handle, rc)
    print(f"rc={rc} {message}")
    return 0 if rc == PAM_SUCCESS else 1


if __name__ == "__main__":
    sys.exit(main())
