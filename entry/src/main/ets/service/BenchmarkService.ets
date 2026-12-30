import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileManagerService } from '@kit.FileManagerServiceKit';
import fs from '@ohos.file.fs';
import fileUri from '@ohos.file.fileuri';
import fileShare from '@ohos.fileshare';
import preferences from '@ohos.data.preferences';
import picker from '@ohos.file.picker';
import statfs from '@ohos.file.statvfs';
import volumeManager from '@ohos.file.volumeManager';
import native from 'libdiskinfo.so';
import { benchmarkPathCandidates } from './BenchmarkPath';
import { DiskActivityGuard, DiskActivityResult } from './DiskActivityGuard';

export const BENCHMARK_MEASURE_SECONDS: number = 5;
export const BENCHMARK_INTERVAL_SECONDS: number = 5;

const MIB: number = 1024 * 1024;
const GIB: number = 1024 * MIB;
const SPACE_MARGIN_BYTES: number = 64 * MIB;
const DEFAULT_PROFILE_INDEX: number = 0;
const DEFAULT_SIZE_INDEX: number = 6;
const DEFAULT_COUNT_INDEX: number = 2;

export class BenchmarkSpec {
  random: boolean = false;
  blockBytes: number = 4096;
  queue: number = 1;
  threads: number = 1;
  label: string = '';

  constructor(random: boolean, blockBytes: number, queue: number, threads: number,
    label: string) {
    this.random = random;
    this.blockBytes = blockBytes;
    this.queue = queue;
    this.threads = threads;
    this.label = label;
  }
}

export class BenchmarkTarget {
  id: string = '';
  label: string = '';
  /** Document URI for external volumes, empty for the app sandbox target. */
  uri: string = '';
  /** Primary path passed to fs.open candidates. */
  path: string = '';
  external: boolean = false;
}

export class BenchmarkProfile {
  name: string = '';
  description: string = '';
  specs: BenchmarkSpec[] = [];

  constructor(name: string, description: string, specs: BenchmarkSpec[]) {
    this.name = name;
    this.description = description;
    this.specs = specs;
  }
}

export class BenchmarkTestSize {
  label: string = '';
  bytes: number = 0;

  constructor(label: string, bytes: number) {
    this.label = label;
    this.bytes = bytes;
  }
}

export const BENCHMARK_PROFILES: BenchmarkProfile[] = [
  new BenchmarkProfile('Default (CDM)',
    'SEQ1M Q8T1 · SEQ1M Q1T1 · RND4K Q32T1 · RND4K Q1T1',
    [
      new BenchmarkSpec(false, 1 * MIB, 8, 1, 'SEQ1M Q8T1'),
      new BenchmarkSpec(false, 1 * MIB, 1, 1, 'SEQ1M Q1T1'),
      new BenchmarkSpec(true, 4096, 32, 1, 'RND4K Q32T1'),
      new BenchmarkSpec(true, 4096, 1, 1, 'RND4K Q1T1')
    ]),
  new BenchmarkProfile('NVMe SSD',
    'SEQ1M Q8T1 · SEQ128K Q32T1 · RND4K Q32T16 · RND4K Q1T1',
    [
      new BenchmarkSpec(false, 1 * MIB, 8, 1, 'SEQ1M Q8T1'),
      new BenchmarkSpec(false, 128 * 1024, 32, 1, 'SEQ128K Q32T1'),
      new BenchmarkSpec(true, 4096, 32, 16, 'RND4K Q32T16'),
      new BenchmarkSpec(true, 4096, 1, 1, 'RND4K Q1T1')
    ])
];

export const BENCHMARK_SIZES: BenchmarkTestSize[] = [
  new BenchmarkTestSize('16 MiB', 16 * MIB),
  new BenchmarkTestSize('32 MiB', 32 * MIB),
  new BenchmarkTestSize('64 MiB', 64 * MIB),
  new BenchmarkTestSize('128 MiB', 128 * MIB),
  new BenchmarkTestSize('256 MiB', 256 * MIB),
  new BenchmarkTestSize('512 MiB', 512 * MIB),
  new BenchmarkTestSize('1 GiB', 1 * GIB),
  new BenchmarkTestSize('2 GiB', 2 * GIB),
  new BenchmarkTestSize('4 GiB', 4 * GIB),
  new BenchmarkTestSize('8 GiB', 8 * GIB),
  new BenchmarkTestSize('16 GiB', 16 * GIB),
  new BenchmarkTestSize('32 GiB', 32 * GIB),
  new BenchmarkTestSize('64 GiB', 64 * GIB)
];

export const BENCHMARK_COUNTS: number[] = [1, 2, 3, 4, 5, 6, 7, 8, 9];

interface NativeBenchmarkResult {
  index: number;
  specIndex: number;
  direction: string;
  valid: boolean;
  throughputBytesPerSecond: number;
  iops: number;
  latencyUs: number;
}

interface NativeBenchmarkStartResult {
  ok: boolean;
  message?: string;
}

interface NativeBenchmarkStatus {
  state: string;
  phase: string;
  error: string;
  testIndex: number;
  direction: string;
  run: number;
  testCount: number;
  totalTests: number;
  completedTests: number;
  specCount: number;
  fileSizeBytes: number;
  fillBytes: number;
  fillProgress: number;
  progress: number;
  elapsedMs: number;
  phaseElapsedMs: number;
  phaseDurationMs: number;
  plannedMs: number;
  requestedWorkers: number;
  effectiveWorkers: number;
  degraded: boolean;
  degradedRequestedWorkers: number;
  degradedEffectiveWorkers: number;
  directIo: boolean;
  results: NativeBenchmarkResult[];
}

const EMPTY_NATIVE_STATUS: NativeBenchmarkStatus = {
  state: 'idle',
  phase: 'idle',
  error: '',
  testIndex: -1,
  direction: '',
  run: 0,
  testCount: 0,
  totalTests: 0,
  completedTests: 0,
  specCount: 0,
  fileSizeBytes: 0,
  fillBytes: 0,
  fillProgress: 0,
  progress: 0,
  elapsedMs: 0,
  phaseElapsedMs: 0,
  phaseDurationMs: 0,
  plannedMs: 0,
  requestedWorkers: 0,
  effectiveWorkers: 0,
  degraded: false,
  degradedRequestedWorkers: 0,
  degradedEffectiveWorkers: 0,
  directIo: false,
  results: []
};

export class BenchmarkDirectionView {
  valid: boolean = false;
  megabytesPerSecond: number = 0;
  iops: number = 0;
  latencyUs: number = 0;
}

export class BenchmarkRowView {
  label: string = '';
  random: boolean = false;
  blockBytes: number = 0;
  queue: number = 0;
  threads: number = 0;
  read: BenchmarkDirectionView = new BenchmarkDirectionView();
  write: BenchmarkDirectionView = new BenchmarkDirectionView();
}

export class BenchmarkUiState {
  nativeReady: boolean = true;
  state: string = 'idle';
  phase: string = 'idle';
  running: boolean = false;
  starting: boolean = false;
  stopping: boolean = false;
  progress: number = 0;
  fillProgress: number = 0;
  phaseElapsedMs: number = 0;
  phaseDurationMs: number = 0;
  completedTests: number = 0;
  totalTests: number = 0;
  currentTestIndex: number = -1;
  currentTestLabel: string = '';
  direction: string = '';
  run: number = 0;
  testCount: number = 0;
  degraded: boolean = false;
  degradedRequestedWorkers: number = 0;
  degradedEffectiveWorkers: number = 0;
  cacheFallback: boolean = false;
  directIo: boolean = true;
  folderUri: string = '';
  folderLabel: string = '';
  folderAuthorized: boolean = false;
  targets: BenchmarkTarget[] = [];
  targetIndex: number = 0;
  profileIndex: number = DEFAULT_PROFILE_INDEX;
  sizeIndex: number = DEFAULT_SIZE_INDEX;
  countIndex: number = DEFAULT_COUNT_INDEX;
  jobProfileName: string = '';
  jobProfileDescription: string = '';
  jobSizeLabel: string = '';
  jobTestCount: number = 0;
  rows: BenchmarkRowView[] = [];
  errorKind: string = '';
  errorDetail: string = '';
  cleanupWarning: string = '';
  cleanupPending: boolean = false;
  trashCleanupUsed: boolean = false;
}

class BenchmarkTempFile {
  path: string = '';
  uri: string = '';
  trashAttempted: boolean = false;
  manual: boolean = false;
  targetId: string = '';

  constructor(path: string, uri: string) {
    this.path = path;
    this.uri = uri;
  }
}

class DetectedFolder {
  uri: string = '';
  label: string = '';
}

export class BenchmarkService {
  private static instance: BenchmarkService | null = null;
  private profileIndex: number = DEFAULT_PROFILE_INDEX;
  private sizeIndex: number = DEFAULT_SIZE_INDEX;
  private countIndex: number = DEFAULT_COUNT_INDEX;
  private folderUri: string = '';
  private folderLabel: string = '';
  private jobSpecs: BenchmarkSpec[] = [];
  private jobProfileName: string = '';
  private jobProfileDescription: string = '';
  private jobSizeLabel: string = '';
  private jobTestCount: number = 0;
  private starting: boolean = false;
  private stopping: boolean = false;
  private cancelRequested: boolean = false;
  private cleanupFiles: BenchmarkTempFile[] = [];
  private heldFile: fs.File | null = null;
  private terminalCleanupPending: boolean = false;
  private cleanupWarning: string = '';
  private trashCleanupUsed: boolean = false;
  private folderAuthorized: boolean = false;
  private folderStore: preferences.Preferences | null = null;
  private targets: BenchmarkTarget[] = [];
  private targetIndex: number = 0;
  private cacheFallback: boolean = false;
  private startErrorKind: string = '';
  private startErrorDetail: string = '';

  static get(): BenchmarkService {
    if (BenchmarkService.instance === null) {
      BenchmarkService.instance = new BenchmarkService();
    }
    return BenchmarkService.instance;
  }

  private nativeReady(): boolean {
    try {
      return typeof native.benchmarkStart === 'function' &&
        typeof native.benchmarkStatus === 'function' &&
        typeof native.benchmarkCancel === 'function';
    } catch (error) {
      return false;
    }
  }

  private readNativeStatus(): NativeBenchmarkStatus | null {
    if (!this.nativeReady()) {
      return null;
    }
    try {
      const text = native.benchmarkStatus();
      return JSON.parse(text as string) as NativeBenchmarkStatus;
    } catch (error) {
      return null;
    }
  }

  private isNativeRunning(): boolean {
    const status = this.readNativeStatus();
    return status !== null && status.state === 'running';
  }

  private cleanupInProgress(): boolean {
    if (this.heldFile !== null) {
      return true;
    }
    for (let i = 0; i < this.cleanupFiles.length; i++) {
      if (!this.cleanupFiles[i].manual) {
        return true;
      }
    }
    return false;
  }

  isCleanupPending(): boolean {
    const status = this.readNativeStatus();
    if (status === null) {
      return false;
    }
    if (status.state !== 'completed' && status.state !== 'cancelled' &&
      status.state !== 'error') {
      return false;
    }
    return this.cleanupInProgress();
  }

  isBusy(): boolean {
    if (this.starting) {
      return true;
    }
    const status = this.readNativeStatus();
    const running = status !== null && status.state === 'running';
    if (!running) {
      this.stopping = false;
      if (status !== null && status.state !== 'idle') {
        this.cleanupTerminalIfNeeded();
      }
    }
    return running || this.stopping || this.cleanupInProgress();
  }

  getProfileIndex(): number {
    return this.profileIndex;
  }

  getSizeIndex(): number {
    return this.sizeIndex;
  }

  getCountIndex(): number {
    return this.countIndex;
  }

  setProfileIndex(index: number): void {
    if (this.isBusy() || index < 0 || index >= BENCHMARK_PROFILES.length) {
      return;
    }
    this.profileIndex = index;
    this.clearStartError();
  }

  setSizeIndex(index: number): void {
    if (this.isBusy() || index < 0 || index >= BENCHMARK_SIZES.length) {
      return;
    }
    this.sizeIndex = index;
    this.clearStartError();
  }

  setCountIndex(index: number): void {
    if (this.isBusy() || index < 0 || index >= BENCHMARK_COUNTS.length) {
      return;
    }
    this.countIndex = index;
    this.clearStartError();
  }

  private clearStartError(): void {
    this.startErrorKind = '';
    this.startErrorDetail = '';
  }

  private describeError(error: Error): string {
    try {
      const business = error as BusinessError;
      if (business.message !== undefined && business.message.length > 0) {
        return business.message;
      }
      if (business.code !== undefined) {
        return 'error ' + business.code.toString();
      }
    } catch (ignored) {
    }
    return 'unknown error';
  }

  private directoryLabel(uri: string): string {
    let value = uri;
    while (value.length > 1 && value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    const slash = value.lastIndexOf('/');
    let name = slash >= 0 ? value.substring(slash + 1) : value;
    try {
      name = decodeURIComponent(name);
    } catch (error) {
    }
    return name.length > 0 ? name : uri;
  }

  private toSandboxPath(uriOrPath: string): string {
    if (uriOrPath.length === 0) {
      return '';
    }
    if (!uriOrPath.startsWith('file://')) {
      return uriOrPath;
    }
    try {
      const converted = new fileUri.FileUri(uriOrPath).path;
      return converted.length > 0 ? converted : uriOrPath;
    } catch (error) {
      return uriOrPath;
    }
  }

  /**
   * fs.open with CREATE can take a FileUri path, but a "file://docs/..."
   * document URI by itself does not create children. Try the converted path
   * and the known external-storage mount forms before the raw URI. The same
   * list is used for free-space checks and cleanup through the chosen path.
   */
  private openCandidates(uriOrPath: string): string[] {
    return benchmarkPathCandidates(uriOrPath, this.toSandboxPath(uriOrPath));
  }

  private isPathAbsent(path: string): boolean {
    if (path.startsWith('file://')) {
      return false;
    }
    try {
      return !fs.accessSync(path);
    } catch (error) {
      const business = error as BusinessError;
      if (business.code === 13900002) {
        return true;
      }
      return false;
    }
  }

  private addCleanupFile(path: string, uri: string): BenchmarkTempFile {
    if (path.length === 0 && uri.length === 0) {
      return new BenchmarkTempFile(path, uri);
    }
    for (let i = 0; i < this.cleanupFiles.length; i++) {
      if (this.cleanupFiles[i].path === path && this.cleanupFiles[i].uri === uri) {
        return this.cleanupFiles[i];
      }
    }
    const file = new BenchmarkTempFile(path, uri);
    file.targetId = this.currentTargetId();
    this.cleanupFiles.push(file);
    return file;
  }

  private removeCleanupFile(file: BenchmarkTempFile): void {
    const index = this.cleanupFiles.indexOf(file);
    if (index >= 0) {
      this.cleanupFiles.splice(index, 1);
    }
  }

  private refreshCleanupWarning(): void {
    const remaining: string[] = [];
    const currentTarget = this.currentTargetId();
    for (let i = 0; i < this.cleanupFiles.length; i++) {
      const file = this.cleanupFiles[i];
      if (file.manual &&
        (currentTarget.length === 0 || file.targetId === currentTarget)) {
        remaining.push(file.path.length > 0 ? file.path : file.uri);
      }
    }
    this.cleanupWarning = remaining.join('\n');
  }

  private tryDeletePathSync(file: BenchmarkTempFile): boolean {
    const candidates = this.cleanupCandidates(file);
    for (let i = 0; i < candidates.length; i++) {
      try {
        fs.unlinkSync(candidates[i]);
        return true;
      } catch (error) {
      }
    }
    return file.path.length > 0 && this.isPathAbsent(file.path);
  }

  private async tryDeletePathAsync(file: BenchmarkTempFile): Promise<boolean> {
    const candidates = this.cleanupCandidates(file);
    for (let i = 0; i < candidates.length; i++) {
      try {
        await fs.unlink(candidates[i]);
        return true;
      } catch (error) {
      }
    }
    return file.path.length > 0 && this.isPathAbsent(file.path);
  }

  private cleanupCandidates(file: BenchmarkTempFile): string[] {
    const list: string[] = [];
    const add = (value: string): void => {
      if (value.length > 0 && list.indexOf(value) < 0) {
        list.push(value);
      }
    };
    add(file.path);
    if (file.uri.length > 0) {
      const converted = this.toSandboxPath(file.uri);
      const candidates = benchmarkPathCandidates(file.uri, converted);
      for (let i = 0; i < candidates.length; i++) {
        add(candidates[i]);
      }
      // Some document providers accept fs.unlink with the document URI even
      // when a direct path is denied; try it last.
      add(file.uri);
    }
    return list;
  }

  private async scheduleTrashCleanup(file: BenchmarkTempFile): Promise<void> {
    if (file.trashAttempted || file.uri.length === 0) {
      return;
    }
    file.trashAttempted = true;
    try {
      if (typeof fileManagerService.deleteToTrash !== 'function') {
        file.trashAttempted = false;
        file.manual = true;
        this.refreshCleanupWarning();
        return;
      }
      await fileManagerService.deleteToTrash(file.uri);
      this.trashCleanupUsed = true;
      this.removeCleanupFile(file);
      this.refreshCleanupWarning();
    } catch (error) {
      file.trashAttempted = false;
      const business = error as BusinessError;
      if (business.code === 1014000002 || this.isPathAbsent(file.path)) {
        this.removeCleanupFile(file);
      } else {
        file.manual = true;
      }
      this.refreshCleanupWarning();
    }
  }

  private cleanupTempFiles(): void {
    const remaining: BenchmarkTempFile[] = [];
    for (let i = 0; i < this.cleanupFiles.length; i++) {
      const file = this.cleanupFiles[i];
      if (!this.tryDeletePathSync(file)) {
        remaining.push(file);
        void this.scheduleTrashCleanup(file);
      }
    }
    this.cleanupFiles = remaining;
    this.refreshCleanupWarning();
  }

  private async cleanupTempFile(file: BenchmarkTempFile): Promise<void> {
    if (await this.tryDeletePathAsync(file)) {
      this.removeCleanupFile(file);
    } else {
      await this.scheduleTrashCleanup(file);
    }
    this.refreshCleanupWarning();
  }

  private cleanupTerminalIfNeeded(): void {
    if (!this.terminalCleanupPending) {
      return;
    }
    this.terminalCleanupPending = false;
    // Do not unlink synchronously from a UI snapshot. A slow FUSE/magnetic
    // volume could freeze the UI, leaving the cleanup stage without a visible
    // warning while the system decides the disk can be removed.
    void this.cleanupTerminalFiles();
  }

  private async cleanupTerminalFiles(): Promise<void> {
    const files = this.cleanupFiles.slice();
    for (let i = 0; i < files.length; i++) {
      await this.cleanupTempFile(files[i]);
    }
    await this.closeHeldFile();
  }

  private async closeHeldFile(): Promise<void> {
    const file = this.heldFile;
    this.heldFile = null;
    if (file !== null) {
      try {
        await fs.close(file);
      } catch (error) {
      }
    }
  }

  private openFolderStore(context: common.Context): void {
    try {
      this.folderStore = preferences.getPreferencesSync(context,
        { name: 'diskinfo_benchmark_v1' });
    } catch (error) {
      this.folderStore = null;
    }
  }

  private folderPolicy(uri: string): fileShare.PolicyInfo {
    return {
      uri: uri,
      operationMode: fileShare.OperationMode.READ_MODE |
        fileShare.OperationMode.WRITE_MODE
    };
  }

  private async persistFolderPermission(uri: string): Promise<void> {
    try {
      await fileShare.persistPermission([this.folderPolicy(uri)]);
    } catch (error) {
    }
  }

  private async checkFolderPermission(uri: string): Promise<boolean> {
    try {
      const result: boolean[] = await fileShare.checkPersistentPermission(
        [this.folderPolicy(uri)]);
      return result.length > 0 && result[0];
    } catch (error) {
      return false;
    }
  }

  private async activateFolderPermission(uri: string): Promise<void> {
    try {
      await fileShare.activatePermission([this.folderPolicy(uri)]);
    } catch (error) {
    }
  }

  private saveFolder(): void {
    const store = this.folderStore;
    if (store === null) {
      return;
    }
    try {
      store.putSync('folderUri', this.folderUri);
      store.putSync('folderLabel', this.folderLabel);
      store.flushSync();
    } catch (error) {
    }
  }

  private async detectExternalRoot(): Promise<DetectedFolder> {
    const found = new DetectedFolder();
    try {
      const volumes: volumeManager.ExternalVolumeInfo[] =
        await volumeManager.getExternalVolumeInfos();
      for (let i = 0; i < volumes.length; i++) {
        const volume = volumes[i];
        if (volume.state !== 2 || volume.path.length === 0) {
          continue;
        }
        let uri = '';
        try {
          uri = new fileUri.FileUri(volume.path).toString();
        } catch (error) {
          uri = '';
        }
        if (uri.length === 0 || !uri.startsWith('file://')) {
          uri = 'file://docs/storage/External/' + volume.uuid;
        }
        found.uri = uri;
        found.label = volume.description.length > 0 ? volume.description : volume.uuid;
        return found;
      }
    } catch (error) {
      // GET_STORAGE_VOLUME_INFO is unavailable on older systems or if the
      // permission was not granted. The user can still authorize a folder.
    }
    return found;
  }

  private resourceText(context: common.Context, value: Resource): string {
    try {
      return context.resourceManager.getStringSync(value.id);
    } catch (error) {
      return '';
    }
  }

  /**
   * Builds the device list for the benchmark dropdown: the app's internal
   * storage target plus every currently mounted external volume reported by
   * volumeManager. No system folder picker is needed for these targets.
   */
  async refreshTargets(context: common.Context): Promise<void> {
    this.openFolderStore(context);
    let previousId = '';
    if (this.targetIndex >= 0 && this.targetIndex < this.targets.length) {
      previousId = this.targets[this.targetIndex].id;
    }
    const store = this.folderStore;
    if (previousId.length === 0 && store !== null) {
      try {
        const value = store.getSync('targetId', '');
        previousId = typeof value === 'string' ? value : '';
      } catch (error) {
      }
    }

    const list: BenchmarkTarget[] = [];
    const internal = new BenchmarkTarget();
    internal.id = 'internal';
    internal.path = context.filesDir;
    internal.uri = '';
    internal.external = false;
    const internalText = this.resourceText(context, $r('app.string.benchmark_target_internal'));
    internal.label = internalText.length > 0 ? internalText : 'Internal storage';
    list.push(internal);

    const externalText = this.resourceText(context, $r('app.string.benchmark_target_external'));
    try {
      const volumes: volumeManager.ExternalVolumeInfo[] =
        await volumeManager.getExternalVolumeInfos();
      for (let i = 0; i < volumes.length; i++) {
        const volume = volumes[i];
        if (volume.state !== 2 || volume.path.length === 0) {
          continue;
        }
        const target = new BenchmarkTarget();
        target.id = volume.uuid.length > 0 ? volume.uuid : volume.path;
        target.external = true;
        target.path = volume.path;
        target.uri = volume.uuid.length > 0 ?
          'file://docs/storage/External/' + volume.uuid : '';
        const name = volume.description.length > 0 ? volume.description : volume.uuid;
        target.label = externalText.length > 0 ? externalText + ' · ' + name : name;
        list.push(target);
      }
    } catch (error) {
      // Older systems may not expose getExternalVolumeInfos. The internal
      // target remains available and the list refreshes on the next attempt.
    }

    this.targets = list;
    let index = 0;
    if (previousId.length > 0) {
      for (let i = 0; i < list.length; i++) {
        if (list[i].id === previousId) {
          index = i;
          break;
        }
      }
    } else if (list.length > 1) {
      // Prefer the first external volume when there is no saved choice.
      index = 1;
    }
    this.targetIndex = index;
    this.applySelectedTarget();
  }

  selectTarget(index: number): void {
    if (index < 0 || index >= this.targets.length) {
      return;
    }
    this.targetIndex = index;
    this.applySelectedTarget();
  }

  private applySelectedTarget(): void {
    const store = this.folderStore;
    if (this.targetIndex >= 0 && this.targetIndex < this.targets.length) {
      const target = this.targets[this.targetIndex];
      this.folderUri = target.uri.length > 0 ? target.uri : target.path;
      this.folderLabel = target.label;
      this.folderAuthorized = true;
      if (store !== null) {
        try {
          store.putSync('targetId', target.id);
          store.flushSync();
        } catch (error) {
        }
      }
    }
    this.cacheFallback = false;
    this.clearStartError();
    this.refreshCleanupWarning();
  }

  private usesExternalTarget(): boolean {
    if (this.targetIndex >= 0 && this.targetIndex < this.targets.length &&
      this.targets[this.targetIndex].external) {
      return true;
    }
    return this.folderUri.indexOf('/storage/External') >= 0 ||
      this.folderUri.indexOf('/mnt/data/external') >= 0 ||
      this.folderUri.indexOf('file://docs/storage/External') >= 0;
  }

  private currentTargetId(): string {
    if (this.targetIndex >= 0 && this.targetIndex < this.targets.length) {
      return this.targets[this.targetIndex].id;
    }
    return '';
  }

  /**
   * Restores a previously authorized benchmark folder (and persistent URI
   * permission). If there is none, pre-fills the root of the first mounted
   * external volume. The first start still has to confirm that root once in
   * the system picker; later starts reuse it without any picker.
   */
  async restoreOrDetectFolder(context: common.Context): Promise<void> {
    this.openFolderStore(context);
    let savedUri = '';
    let savedLabel = '';
    const store = this.folderStore;
    if (store !== null) {
      try {
        const value = store.getSync('folderUri', '');
        savedUri = typeof value === 'string' ? value : '';
        const label = store.getSync('folderLabel', '');
        savedLabel = typeof label === 'string' ? label : '';
      } catch (error) {
      }
    }
    if (savedUri.length > 0) {
      this.folderUri = savedUri;
      this.folderLabel = savedLabel.length > 0 ? savedLabel :
        this.directoryLabel(savedUri);
      this.folderAuthorized = await this.checkFolderPermission(savedUri);
      if (this.folderAuthorized) {
        await this.activateFolderPermission(savedUri);
        return;
      }
    }
    if (this.folderUri.length === 0) {
      const root = await this.detectExternalRoot();
      if (root.uri.length > 0) {
        this.folderUri = root.uri;
        this.folderLabel = root.label;
        this.folderAuthorized = false;
      }
    }
  }

  async chooseFolder(context: common.Context): Promise<boolean> {
    if (this.isBusy()) {
      return false;
    }
    this.openFolderStore(context);
    return await this.selectFolder(context, this.folderUri);
  }

  /**
   * Called by the benchmark page before Start when no usable persistent
   * folder permission exists. The system picker opens at the detected drive
   * root when possible, so one confirmation authorizes the root; the URI and
   * its permission are then persisted for subsequent runs.
   */
  async authorizeFolder(context: common.Context): Promise<boolean> {
    if (this.folderAuthorized && this.folderUri.length > 0) {
      return true;
    }
    if (this.folderUri.length === 0) {
      const root = await this.detectExternalRoot();
      if (root.uri.length > 0) {
        this.folderUri = root.uri;
        this.folderLabel = root.label;
      }
    }
    if (this.folderUri.length > 0) {
      const allowed = await this.checkFolderPermission(this.folderUri);
      if (allowed) {
        await this.activateFolderPermission(this.folderUri);
        this.folderAuthorized = true;
        return true;
      }
    }
    this.openFolderStore(context);
    return await this.selectFolder(context, this.folderUri);
  }

  private async selectFolder(context: common.Context, preferred: string): Promise<boolean> {
    let uris: string[] = [];
    if (preferred.length > 0) {
      try {
        const options = new picker.DocumentSelectOptions();
        options.selectMode = picker.DocumentSelectMode.FOLDER;
        options.maxSelectNumber = 1;
        options.defaultFilePathUri = preferred;
        uris = await new picker.DocumentViewPicker(context).select(options);
        if (uris.length === 0) {
          // The user cancelled the picker. Do not immediately open a second
          // picker (which would look like the first one was ignored).
          return false;
        }
      } catch (error) {
        // The preferred folder was not a valid picker URI; retry once
        // without a starting location below.
        uris = [];
      }
    }
    if (uris.length === 0) {
      try {
        const options = new picker.DocumentSelectOptions();
        options.selectMode = picker.DocumentSelectMode.FOLDER;
        options.maxSelectNumber = 1;
        uris = await new picker.DocumentViewPicker(context).select(options);
      } catch (error) {
        // Cancelling the system picker or an unavailable default folder both
        // end here; keep the previous selection and show no error.
        return false;
      }
    }
    if (uris.length === 0 || uris[0].length === 0) {
      return false;
    }
    this.folderUri = uris[0];
    this.folderLabel = this.directoryLabel(this.folderUri);
    this.cacheFallback = false;
    this.clearStartError();
    await this.persistFolderPermission(this.folderUri);
    this.folderAuthorized = true;
    this.saveFolder();
    return true;
  }

  private async openTestFile(path: string, uncached: boolean): Promise<fs.File> {
    let mode = fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC;
    if (uncached) {
      const flag: number = fs.OpenMode.UNCACHE;
      if (flag > 0) {
        mode = mode | flag;
      }
    }
    try {
      return await fs.open(path, mode);
    } catch (error) {
      throw new Error(this.describeError(error as Error));
    }
  }

  private async freeBytes(cleanupPath: string, file: fs.File): Promise<number> {
    if (cleanupPath.length > 0 && !cleanupPath.startsWith('file://')) {
      try {
        return await statfs.getFreeSize(cleanupPath);
      } catch (error) {
      }
    }
    try {
      if (!file.path.startsWith('file://')) {
        return await statfs.getFreeSize(file.path);
      }
    } catch (error) {
    }
    const folderPath = this.toSandboxPath(this.folderUri);
    if (folderPath.length > 0 && !folderPath.startsWith('file://')) {
      try {
        return await statfs.getFreeSize(folderPath);
      } catch (error) {
      }
    }
    return -1;
  }

  private async releaseFile(file: fs.File | null, tempFile: BenchmarkTempFile): Promise<void> {
    if (file !== null) {
      try {
        await fs.close(file);
      } catch (error) {
      }
    }
    await this.cleanupTempFile(tempFile);
  }

  private specsText(specs: BenchmarkSpec[]): string {
    let text = '';
    for (let i = 0; i < specs.length; i++) {
      if (i > 0) {
        text += ';';
      }
      const spec = specs[i];
      text += spec.random ? '1' : '0';
      text += ',' + spec.blockBytes.toString();
      text += ',' + spec.queue.toString();
      text += ',' + spec.threads.toString();
    }
    return text;
  }

  async start(): Promise<void> {
    if (this.starting) {
      return;
    }
    this.starting = true;
    this.stopping = false;
    this.cancelRequested = false;
    this.clearStartError();
    try {
      if (!this.nativeReady()) {
        this.startErrorKind = 'native_missing';
        return;
      }
      if (this.folderUri.length === 0) {
        this.startErrorKind = 'no_folder';
        return;
      }
      if (this.isNativeRunning()) {
        this.startErrorKind = 'busy';
        return;
      }
      if (this.usesExternalTarget()) {
        const activity: DiskActivityResult =
          await DiskActivityGuard.checkExternalVolumes(this.currentTargetId());
        if (activity.checked && activity.busy) {
          this.startErrorKind = 'disk_busy';
          return;
        }
      }
      this.cleanupTempFiles();
      this.terminalCleanupPending = false;

      const profile = BENCHMARK_PROFILES[this.profileIndex];
      const size = BENCHMARK_SIZES[this.sizeIndex];
      const testCount = BENCHMARK_COUNTS[this.countIndex];
      const fileName = 'VeloDiskBench-' + Date.now().toString() + '-' +
        Math.floor(Math.random() * 1000000).toString() + '.tmp';
      const base = this.folderUri.endsWith('/') ? this.folderUri : this.folderUri + '/';
      const testFileUri = base + fileName;
      const candidates = this.openCandidates(testFileUri);
      let chosenPath = candidates.length > 0 ? candidates[0] : testFileUri;
      const cleanupFile = this.addCleanupFile(chosenPath, testFileUri);

      let file: fs.File | null = null;
      let uncached = true;
      let openError: Error | null = null;
      for (let i = 0; i < candidates.length && file === null; i++) {
        const candidate = candidates[i];
        try {
          file = await this.openTestFile(candidate, true);
          chosenPath = candidate;
          uncached = true;
          break;
        } catch (error) {
          openError = error as Error;
        }
        uncached = false;
        try {
          file = await this.openTestFile(candidate, false);
          chosenPath = candidate;
          break;
        } catch (error) {
          openError = error as Error;
        }
      }
      if (file === null) {
        // Nothing was created; do not send a non-existent URI to the trash.
        this.removeCleanupFile(cleanupFile);
        this.refreshCleanupWarning();
        this.startErrorKind = 'open';
        this.startErrorDetail = openError !== null ?
          this.describeError(openError) : '';
        return;
      }
      cleanupFile.path = chosenPath;
      const cleanupPath = chosenPath;
      if (this.cancelRequested) {
        await this.releaseFile(file, cleanupFile);
        return;
      }

      const free = await this.freeBytes(cleanupPath, file);
      if (free >= 0 && free < size.bytes + SPACE_MARGIN_BYTES) {
        await this.releaseFile(file, cleanupFile);
        this.startErrorKind = 'space';
        return;
      }
      if (this.cancelRequested) {
        await this.releaseFile(file, cleanupFile);
        return;
      }

      let startResult: NativeBenchmarkStartResult = { ok: false };
      try {
        const text = native.benchmarkStart(file.fd, size.bytes, testCount,
          BENCHMARK_MEASURE_SECONDS, BENCHMARK_INTERVAL_SECONDS,
          this.specsText(profile.specs), cleanupPath, cleanupPath);
        startResult = JSON.parse(text as string) as NativeBenchmarkStartResult;
      } catch (error) {
        try {
          native.benchmarkCancel();
        } catch (ignored) {
        }
        this.terminalCleanupPending = true;
        await this.releaseFile(file, cleanupFile);
        this.startErrorKind = 'start';
        this.startErrorDetail = this.describeError(error as Error);
        return;
      }
      if (!startResult.ok) {
        await this.releaseFile(file, cleanupFile);
        this.startErrorKind = 'start';
        this.startErrorDetail = startResult.message !== undefined ?
          startResult.message : '';
        return;
      }

      this.jobSpecs = profile.specs.slice(0);
      this.jobProfileName = profile.name;
      this.jobProfileDescription = profile.description;
      this.jobSizeLabel = size.label;
      this.jobTestCount = testCount;
      this.cacheFallback = !uncached;
      this.terminalCleanupPending = true;

      // Keep this descriptor open until the native cleanup and the terminal
      // ArkTS cleanup have both finished. An open handle on the volume is the
      // only application-level signal that can keep the filesystem busy while
      // the test file is deleted. The native job owns its own duplicate for
      // I/O and cleanup; this ArkTS reference is released by closeHeldFile().
      this.heldFile = file;
    } finally {
      this.starting = false;
    }
  }

  cancel(): void {
    this.cancelRequested = true;
    if (!this.nativeReady() || !this.isNativeRunning()) {
      this.stopping = false;
    } else {
      try {
        native.benchmarkCancel();
        this.stopping = true;
      } catch (error) {
      }
    }
    // Do not unlink while the native job may still be filling the file.
    // cleanupTerminalIfNeeded() runs once the job reaches a terminal state.
  }

  private buildRows(status: NativeBenchmarkStatus): BenchmarkRowView[] {
    const rows: BenchmarkRowView[] = [];
    for (let i = 0; i < this.jobSpecs.length; i++) {
      const spec = this.jobSpecs[i];
      const row = new BenchmarkRowView();
      row.label = spec.label;
      row.random = spec.random;
      row.blockBytes = spec.blockBytes;
      row.queue = spec.queue;
      row.threads = spec.threads;
      for (let j = 0; j < status.results.length; j++) {
        const result = status.results[j];
        if (result.specIndex !== i || !result.valid) {
          continue;
        }
        if (result.direction === 'read') {
          row.read.valid = true;
          row.read.megabytesPerSecond = result.throughputBytesPerSecond / 1000000;
          row.read.iops = result.iops;
          row.read.latencyUs = result.latencyUs;
        } else if (result.direction === 'write') {
          row.write.valid = true;
          row.write.megabytesPerSecond = result.throughputBytesPerSecond / 1000000;
          row.write.iops = result.iops;
          row.write.latencyUs = result.latencyUs;
        }
      }
      rows.push(row);
    }
    return rows;
  }

  snapshot(): BenchmarkUiState {
    const state = new BenchmarkUiState();
    state.nativeReady = this.nativeReady();
    state.starting = this.starting;
    state.folderUri = this.folderUri;
    state.folderLabel = this.folderLabel;
    state.folderAuthorized = this.folderAuthorized;
    state.targets = this.targets;
    state.targetIndex = this.targetIndex;
    state.profileIndex = this.profileIndex;
    state.sizeIndex = this.sizeIndex;
    state.countIndex = this.countIndex;
    state.jobProfileName = this.jobProfileName;
    state.jobProfileDescription = this.jobProfileDescription;
    state.jobSizeLabel = this.jobSizeLabel;
    state.jobTestCount = this.jobTestCount;
    state.cacheFallback = this.cacheFallback;
    state.cleanupWarning = this.cleanupWarning;
    state.trashCleanupUsed = this.trashCleanupUsed;
    state.errorKind = this.startErrorKind;
    state.errorDetail = this.startErrorDetail;

    const nativeStatus = this.readNativeStatus();
    const status: NativeBenchmarkStatus = nativeStatus !== null ?
      nativeStatus : EMPTY_NATIVE_STATUS;
    state.state = status.state;
    state.phase = status.phase;
    state.running = status.state === 'running';
    state.progress = status.progress;
    state.fillProgress = status.fillProgress;
    state.phaseElapsedMs = status.phaseElapsedMs;
    state.phaseDurationMs = status.phaseDurationMs;
    state.completedTests = status.completedTests;
    state.totalTests = status.totalTests;
    state.currentTestIndex = status.testIndex;
    state.direction = status.direction;
    state.run = status.run;
    state.testCount = status.testCount;
    state.degraded = status.degraded;
    state.degradedRequestedWorkers = status.degradedRequestedWorkers;
    state.degradedEffectiveWorkers = status.degradedEffectiveWorkers;
    state.directIo = status.directIo;
    if (status.directIo) {
      // A native O_DIRECT open succeeded even if the ArkTS UNCACHE open had to
      // fall back; do not claim the run is buffered in that case.
      state.cacheFallback = false;
    }
    if (status.testIndex >= 0 && status.testIndex < this.jobSpecs.length) {
      state.currentTestLabel = this.jobSpecs[status.testIndex].label;
    }
    state.rows = this.buildRows(status);

    if (status.state !== 'running') {
      this.stopping = false;
    }
    state.stopping = this.stopping;
    if (status.state === 'error' && this.startErrorKind.length === 0 &&
      !this.starting) {
      state.errorKind = 'benchmark';
      state.errorDetail = status.error;
    }
    if (status.state === 'completed' || status.state === 'cancelled' ||
      status.state === 'error') {
      this.cleanupTerminalIfNeeded();
      state.cleanupWarning = this.cleanupWarning;
      state.cleanupPending = this.cleanupInProgress();
    }
    return state;
  }
}
