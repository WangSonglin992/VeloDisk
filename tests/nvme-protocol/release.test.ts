import assert from 'node:assert/strict';

// Regression test for the external-drive release path. A USB-SATA HDD can
// remain readable through USB pass-through while being absent from Files if
// usb-storage is rebound before the usbfs claim is released. Verify that the
// claim is released first, then usbfs reconnect is requested while the pipe
// is still open, and finally the pipe is closed.

const events: string[] = [];
let rebindResult = '{"success":true}';
let resetResult = true;
let resetCalls = 0;

const manager = {
  releaseInterface: (_pipe: unknown, _iface: unknown): number => {
    events.push('release');
    return 0;
  },
  resetUsbDevice: (_pipe: unknown): boolean => {
    events.push('reset');
    resetCalls++;
    return resetResult;
  },
  closePipe: (_pipe: unknown): number => {
    events.push('close');
    return 0;
  }
};
const native = {
  rebindUsbInterface: (fd: number, iface: number): string => {
    events.push('rebind:' + fd.toString() + ':' + iface.toString());
    return rebindResult;
  }
};

(globalThis as { __usbManager?: unknown }).__usbManager = manager;
(globalThis as { __native?: unknown }).__native = native;

const { UsbBotSession } = await import('./UsbAtaTransport.underTest.ts');

interface SessionInternals {
  pipe: unknown;
  iface: unknown;
  fd: number;
  claimed: boolean;
}

function makeClaimedSession(): UsbBotSession {
  const session = new UsbBotSession();
  const internals = session as unknown as SessionInternals;
  internals.pipe = {};
  internals.iface = { id: 3 };
  internals.fd = 42;
  internals.claimed = true;
  return session;
}

// Normal release: claim is gone before USBDEVFS_CONNECT is requested, and
// the pipe remains open until after the reconnect attempt.
events.length = 0;
resetCalls = 0;
const normal = await makeClaimedSession().close();
assert.equal(normal, true);
assert.deepEqual(events, ['release', 'rebind:42:3', 'close']);
assert.equal(resetCalls, 0);

// If usbfs reconnect is refused, reset the device before closing the pipe so
// the kernel can re-enumerate and bind usb-storage again.
rebindResult = '{"success":false}';
events.length = 0;
resetCalls = 0;
const recoveredByReset = await makeClaimedSession().close();
assert.equal(recoveredByReset, true);
assert.deepEqual(events, ['release', 'rebind:42:3', 'reset', 'close']);
assert.equal(resetCalls, 1);

// Report failure only when both reconnect strategies are rejected.
resetResult = false;
events.length = 0;
const failed = await makeClaimedSession().close();
assert.equal(failed, false);
assert.deepEqual(events, ['release', 'rebind:42:3', 'reset', 'close']);

console.log('USB release/remount ordering tests passed');
