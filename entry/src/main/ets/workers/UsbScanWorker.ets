import { worker, MessageEvents, ThreadWorkerGlobalScope } from '@kit.ArkTS';
import native from 'libdiskinfo.so';
import { AppSettings } from '../service/AppSettings';
import { UsbDiskProbe, UsbScanResult } from '../service/UsbDiskProbe';

interface ScanWorkerRequest {
  threshold05: number;
  thresholdC5: number;
  thresholdC6: number;
  thresholdFF: number;
  groupKeys: string[];
}

const workerPort: ThreadWorkerGlobalScope = worker.workerPort;
let holdTimerId: number = -1;
let ending: boolean = false;

async function endHeldSessions(): Promise<void> {
  if (ending) {
    return;
  }
  ending = true;
  if (holdTimerId >= 0) {
    clearInterval(holdTimerId);
    holdTimerId = -1;
  }
  let remounted = false;
  try {
    remounted = await UsbDiskProbe.closeHeldSessions();
  } catch (error) {
  }
  const ended = new UsbScanResult();
  ended.kind = 'ended';
  ended.remountFailed = !remounted;
  workerPort.postMessage(JSON.stringify(ended));
}

// While the UI shows the result, keep the claimed interface open until the
// user ends the session. The native cancellation flag lets the UI stop the
// hold without posting an explicit 'end' message when needed.
function startHoldWatch(): void {
  if (holdTimerId >= 0) {
    return;
  }
  holdTimerId = setInterval(() => {
    if (!ending && native.isScanCancelled()) {
      void endHeldSessions();
    }
  }, 250);
}

async function runScan(request: ScanWorkerRequest): Promise<void> {
  try {
    const settings = new AppSettings();
    settings.threshold05 = request.threshold05;
    settings.thresholdC5 = request.thresholdC5;
    settings.thresholdC6 = request.thresholdC6;
    settings.thresholdFF = request.thresholdFF;
    const started = new UsbScanResult();
    started.kind = 'started';
    workerPort.postMessage(JSON.stringify(started));
    const result = await UsbDiskProbe.scan(settings, request.groupKeys);
    workerPort.postMessage(JSON.stringify(result));
    if (result.held) {
      startHoldWatch();
    }
  } catch (error) {
    const result = new UsbScanResult();
    result.messages.push('读取失败：' + (error as Error).message);
    workerPort.postMessage(JSON.stringify(result));
  }
}

workerPort.onmessage = (event: MessageEvents): void => {
  if (event.data === 'end') {
    void endHeldSessions();
    return;
  }
  const request = event.data as ScanWorkerRequest;
  runScan(request);
};
