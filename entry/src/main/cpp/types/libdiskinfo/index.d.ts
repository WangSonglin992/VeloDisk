export interface NativeAttribute {
  id: number;
  current: number;
  worst: number;
  threshold: number;
  flags: number;
  raw: number[];
}

export interface NativeDisk {
  node: string;
  model: string;
  serial: string;
  firmware: string;
  interface: string;
  transferMode: string;
  formFactor: string;
  features: string;
  smartKey: string;
  note: string;
  capacityBytes: number;
  rotationRate: number;
  rotationRateEstimated: boolean;
  powerOnHours: number;
  powerOnMinutes: number;
  powerOnCount: number;
  temperature: number;
  life: number;
  lifeEstimated: boolean;
  powerOnHoursKnown: boolean;
  powerOnActive: boolean;
  health: number;
  bus: string;
  isSsd: boolean;
  isNvme: boolean;
  smartAvailable: boolean;
  attributes: NativeAttribute[];
}

export const interpretAta: (identify: ArrayBuffer, smart: ArrayBuffer,
  threshold: ArrayBuffer | null, threshold05: number, thresholdC5: number,
  thresholdC6: number, thresholdFF: number) => string;

export const interpretNvme: (identify: ArrayBuffer, namespace: ArrayBuffer | null,
  smart: ArrayBuffer | null, threshold05: number, thresholdC5: number,
  thresholdC6: number, thresholdFF: number) => string;

export const rebindUsbInterface: (fd: number, interfaceId: number) => string;

export const setScanCancelled: (cancelled: boolean) => void;

export const isScanCancelled: () => boolean;

export const benchmarkStart: (fd: number, fileSizeBytes: number,
  testCount: number, measureSeconds: number, intervalSeconds: number,
  testSpecs: string, cleanupPath: string, openPath: string) => string;

export const benchmarkStatus: () => string;

export const benchmarkCancel: () => void;

export const version: () => string;
