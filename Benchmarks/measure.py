#!/usr/bin/env python3
"""Observe one macOS app's main process. Never launches or configures the app."""
import argparse
import ctypes as C
import json
import os
from pathlib import Path
import plistlib
import stat
import subprocess
import sys
import time


# Darwin sys/resource.h, rusage_info_v0; time fields are Mach ticks, not ns.
class Usage(C.Structure):
    _fields_ = [('uuid', C.c_uint8 * 16)] + [
        (key, C.c_uint64) for key in
        'user system wakeups interrupts pageins wired resident footprint start exit'.split()]


lib = C.CDLL('/usr/lib/libproc.dylib', use_errno=True)
lib.mach_absolute_time.restype = C.c_uint64
ratio = (C.c_uint32 * 2)()
if lib.mach_timebase_info(C.byref(ratio)) or not ratio[1]:
    sys.exit('cannot read Mach timebase')


def seconds(ticks):
    return ticks * ratio[0] / ratio[1] / 1e9


def sample(pid):
    usage = Usage()
    if lib.proc_pid_rusage(pid, 0, C.byref(usage)):
        raise OSError(C.get_errno(), f'cannot read usage for PID {pid}')
    return usage


def pid_for(executable):
    # comm is the executable path (not argv); don't accidentally measure a
    # separately installed copy with the same name or bundle identifier.
    rows = subprocess.check_output(['/bin/ps', '-axww', '-o', 'pid=,comm='])
    matches = []
    for row in rows.splitlines():
        fields = row.split(None, 1)
        if len(fields) == 2 and fields[1] == os.fsencode(executable):
            matches.append(int(fields[0]))
    if len(matches) > 1:
        raise ValueError(f'multiple instances of {executable}')
    return matches[0] if matches else None


def bundle_bytes(path):
    total = 0
    for entry in os.scandir(path):
        s = entry.stat(follow_symlinks=False)
        if stat.S_ISREG(s.st_mode):
            total += s.st_size
        elif stat.S_ISDIR(s.st_mode):
            total += bundle_bytes(entry.path)
    return total


def measure(phase, app, duration):
    with (app / 'Contents/Info.plist').open('rb') as f:
        info = plistlib.load(f)
    identity = dict(phase=phase, app=str(app), version=info.get('CFBundleShortVersionString'),
                    build=info.get('CFBundleVersion'))
    if phase == 'size':
        return dict(identity, bundle_bytes=bundle_bytes(app))
    exe = (app / 'Contents/MacOS' / info['CFBundleExecutable']).resolve(strict=True)
    pid = pid_for(exe)
    startup = phase == 'startup'
    if startup:
        if pid:
            raise ValueError('startup needs a new process, but this copy is running')
        print('Waiting up to 60s for a manual launch.', file=sys.stderr, flush=True)
        timeout = time.monotonic() + 60
        while not pid and time.monotonic() < timeout:
            time.sleep(0.2)
            pid = pid_for(exe)
    if not pid:
        raise ValueError(f'not running: {exe}')
    first = sample(pid)
    t0 = first.start if startup else lib.mach_absolute_time()
    remaining = duration - seconds(lib.mach_absolute_time() - t0)
    if remaining <= 0:
        raise ValueError('process already older than the startup window')
    time.sleep(remaining)
    last = sample(pid)
    elapsed = seconds(lib.mach_absolute_time() - t0)
    if first.start != last.start or pid_for(exe) != pid:
        raise ValueError('process changed during measurement')
    cpu = last.user + last.system
    wakeups = last.wakeups
    if not startup:
        cpu -= first.user + first.system
        wakeups -= first.wakeups
    return dict(identity, pid=pid, requested_s=duration,
                elapsed_s=elapsed, cpu_s=seconds(cpu), footprint_end_bytes=last.footprint,
                pkg_idle_wakeups=wakeups, bundle_bytes=bundle_bytes(app))


def self_check():
    first = sample(os.getpid())
    t0 = time.process_time()
    while time.process_time() - t0 < 0.05:
        pass
    last = sample(os.getpid())
    measured = seconds(last.user + last.system - first.user - first.system)
    assert abs(measured - (time.process_time() - t0)) < 0.01, 'CPU time unit mismatch'
    assert first.start == last.start and last.footprint > 0 and last.wakeups >= first.wakeups
    print('self-check passed')


if __name__ == '__main__':
    if sys.argv[1:] == ['--self-check']:
        self_check()
    else:
        parser = argparse.ArgumentParser(description=__doc__)
        parser.add_argument('phase', choices=['idle', 'popup', 'startup', 'size'])
        parser.add_argument('app', type=Path)
        parser.add_argument('--seconds', type=int, help='default: 10 startup, 60 otherwise')
        args = parser.parse_args()
        duration = args.seconds if args.seconds is not None else (10 if args.phase == 'startup' else 60)
        if duration <= 0:
            parser.error('--seconds must be positive')
        try:
            print(json.dumps(measure(args.phase, args.app.resolve(), duration)))
        except (KeyError, OSError, ValueError, subprocess.SubprocessError) as error:
            sys.exit(str(error))
