import { common, bundleManager } from '@kit.AbilityKit';
import {
  uiMaterial,
  SymbolGlyphModifier,
  ShowDialogSuccessResponse
} from '@kit.ArkUI';
import { worker, MessageEvents, ErrorEvent } from '@kit.ArkTS';
import native from 'libdiskinfo.so';
import {
  DiskScanOutcome,
  HEALTH_BAD,
  HEALTH_CAUTION,
  HEALTH_GOOD,
  NativeDisk
} from '../model/DiskModels';
import { DiskListItem, InfoEntry, SmartRow } from '../model/ViewModels';
import { formatBytes, formatNumber, formatRaw, formatTemperature, hexId } from '../service/Format';
import { AppSettings, SettingsService } from '../service/SettingsService';
import { SmartDictionary } from '../service/SmartDictionary';
import { UsbDiskProbe, UsbPermissionResult, UsbScanResult } from '../service/UsbDiskProbe';
import { BenchmarkService } from '../service/BenchmarkService';
import { UsbReadGroup, UsbReadGroupList, UsbReadGroupResult } from '../service/UsbReadGrouping';
import { UsbReadScope } from '../service/UsbReadScope';
import { DiskSidebar } from '../components/DiskSidebar';
import { OverviewCards } from '../components/OverviewCards';
import { DeviceInfoGrid } from '../components/DeviceInfoGrid';
import { SmartTable } from '../components/SmartTable';
import { ThermalChart } from '../components/ThermalChart';
import { ReadScopeDialog } from '../components/ReadScopeDialog';
import {
  Breakpoint,
  breakpointForWidth,
  Layout,
  ShellSpec,
  isPcDevice,
  isTabletDevice
} from '../service/Responsive';
import { SettingsPage } from './SettingsPage';
import { accentBgColor, accentColor } from '../service/Theme';
import { AboutPage } from './AboutPage';
import { DiagnosticsPage } from './DiagnosticsPage';
import { BenchmarkPage } from './BenchmarkPage';
import { ExportSheet } from '../components/ExportSheet';
import { ReadWarningDialog } from '../components/ReadWarningDialog';
import {
  ReportDocument,
  ReportPair,
  ReportSection,
  ReportTableRow,
  displayTimestamp,
  fileTimestamp
} from '../service/ReportDocument';
import { exportReportDocument } from '../service/ReportExporter';
import { maskSerialHalf } from '../service/SerialPrivacy';
import {
  STYLE_CLASSIC,
  STYLE_CRYSTAL,
  STYLE_NOCTURNE,
  styleAccent,
  styleAccentBg,
  styleCardBg,
  styleCardBorder,
  styleCardBorderWidth,
  styleCardRadius,
  styleControlRadius,
  styleInsetBg,
  styleNavRadius,
  styleOnAccent,
  stylePageBg,
  stylePageGradient,
  styleShadow,
  styleSidebarBg,
  styleWarnBg,
  styleWarnBorder,
  styleChipBg,
  styleChipRadius,
  styleBlur
} from '../service/UiStyle';

const ROUTE_MAIN: string = 'main';
const ROUTE_SETTINGS: string = 'settings';
const ROUTE_ABOUT: string = 'about';
const ROUTE_DIAGNOSTICS: string = 'diagnostics';
const ROUTE_BENCHMARK: string = 'benchmark';

const TAB_HOME: number = 0;
const TAB_DISKS: number = 1;
const SCAN_RETRY_DELAY_MS: number = 1500;
const OVERVIEW_FEATURE_CARD_HEIGHT: number = 176;

@Entry
@Component
struct Index {
  @StorageLink('diskinfoSettings') @Watch('onSettingsChanged') settings: AppSettings = new AppSettings();
  @StorageLink('diskinfoBreakpoint') breakpoint: number = Breakpoint.Lg;
  @StorageLink('diskinfoBenchmarkActive') benchmarkActive: boolean = false;
  @State disks: NativeDisk[] = [];
  @State selectedNode: string = '';
  @State serialRevealed: boolean = false;
  @State scanning: boolean = false;
  @State confirming: boolean = false;
  @State cancelling: boolean = false;
  @State scanStage: string = '';
  @State sessionActive: boolean = false;
  @State endingSession: boolean = false;
  @State lastScan: string = '';
  @State messages: string[] = [];
  @State history: number[] = [];
  @State windowHeight: number = 0;
  @State currentTab: number = TAB_HOME;
  @State showHome: boolean = true;
  @State exportOpen: boolean = false;
  @State exportBusy: boolean = false;
  @State exportStatus: string = '';
  @State exportFailed: boolean = false;
  private mobileStack: NavPathStack = new NavPathStack();
  private desktopStack: NavPathStack = new NavPathStack();
  private dictionary: SmartDictionary = new SmartDictionary();
  private settingsService: SettingsService = new SettingsService();
  private scanWorker: worker.ThreadWorker | null = null;
  private scanToken: number = 0;
  private scanWatchdogId: number = -1;
  private scanRetryTimerId: number = -1;
  private scanRetryUsed: boolean = false;
  private workerStarted: boolean = false;
  private readWarningController: CustomDialogController | null = null;
  private readScopeController: CustomDialogController | null = null;
  private scopeGroups: UsbReadGroup[] = [];
  private selectedReadGroupKeys: string[] = [];
  private pcShell: boolean = isPcDevice();
  private tabletShell: boolean = isTabletDevice();
  private context: common.Context | null = null;
  private lastLanguage: string = 'auto';
  private histories: Map<string, number[]> = new Map();
  private initialized: boolean = false;

  aboutToAppear(): void {
    const host = this.getUIContext().getHostContext();
    if (host !== undefined) {
      this.context = host as common.Context;
      this.settingsService.open(this.context);
      const loaded = this.settingsService.load();
      this.dictionary.load(this.context, loaded.language);
      AppStorage.setOrCreate('diskinfoSettings', loaded);
      this.settings = loaded;
      this.lastLanguage = loaded.language;
    }
    AppStorage.setOrCreate('diskinfoMessages', []);
    AppStorage.setOrCreate('diskinfoBenchmarkActive', false);
    this.initialized = true;
    if (this.sidebarLayout()) {
      this.desktopStack.pushPath(new NavPathInfo(ROUTE_MAIN, null));
    }
  }

  aboutToDisappear(): void {
    // Window/ability destruction is handled by EntryAbility. Do not release
    // the USB session here: window minimisation/backgrounding can also reach
    // this callback on some window-manager versions, and must not eject the
    // drive the user is still inspecting.
  }

  onPageHide(): void {
    // Minimising the window must not release a held USB interface. Real
    // window/ability destruction still calls aboutToDisappear/onDestroy.
  }

  onBackPress(): boolean {
    if (this.activeStack().size() > 0) {
      return false;
    }
    if (!this.sidebarLayout() && this.currentTab !== TAB_HOME) {
      this.currentTab = TAB_HOME;
      return true;
    }
    return false;
  }

  // ── 壳层：≥840vp 用侧边栏，否则手机 / 平板外壳（电脑缩放窗口同样生效） ──

  /** 断点直接读窗口实际宽度：媒体查询在 2in1 上不跟随窗口缩放 */
  private updateBreakpoint(width: number): void {
    const next: number = breakpointForWidth(width);
    if (next === this.breakpoint) {
      return;
    }
    this.breakpoint = next;
    this.syncShellStacks();
  }

  private sidebarLayout(): boolean {
    return (this.pcShell || this.tabletShell) && this.breakpoint === Breakpoint.Lg;
  }

  private activeStack(): NavPathStack {
    return this.sidebarLayout() ? this.desktopStack : this.mobileStack;
  }

  private sameRoutes(a: string[], b: string[]): boolean {
    if (a.length !== b.length) {
      return false;
    }
    for (let i = 0; i < a.length; i++) {
      if (a[i] !== b[i]) {
        return false;
      }
    }
    return true;
  }

  /** 两套外壳各有自己的栈：跨 840vp 时把当前可见路由搬到目标栈 */
  private syncShellStacks(): void {
    if (this.sidebarLayout()) {
      this.showHome = this.currentTab === TAB_HOME;
      const names: string[] = this.mobileStack.getAllPathName();
      const target: string[] = [ROUTE_MAIN];
      for (let i = 0; i < names.length; i++) {
        if (names[i] !== ROUTE_MAIN) {
          target.push(names[i]);
        }
      }
      if (!this.sameRoutes(this.desktopStack.getAllPathName(), target)) {
        this.desktopStack.clear();
        for (let i = 0; i < target.length; i++) {
          this.desktopStack.pushPath(new NavPathInfo(target[i], null));
        }
      }
      this.mobileStack.clear();
      return;
    }
    const names: string[] = this.desktopStack.getAllPathName();
    if (names.length === 0) {
      return;
    }
    this.currentTab = this.showHome ? TAB_HOME : TAB_DISKS;
    const target: string[] = [];
    for (let i = 0; i < names.length; i++) {
      if (names[i] !== ROUTE_MAIN) {
        target.push(names[i]);
      }
    }
    if (!this.sameRoutes(this.mobileStack.getAllPathName(), target)) {
      this.mobileStack.clear();
      for (let i = 0; i < target.length; i++) {
        this.mobileStack.pushPath(new NavPathInfo(target[i], null));
      }
    }
    this.desktopStack.clear();
  }

  private pushDesktopPage(name: string): void {
    if (this.desktopStack.size() === 0) {
      this.desktopStack.pushPath(new NavPathInfo(ROUTE_MAIN, null));
    } else if (this.desktopStack.size() > 1) {
      this.desktopStack.popToIndex(0);
    }
    this.desktopStack.pushPath(new NavPathInfo(name, null));
  }

  private tabBarStyle(label: Resource, icon: Resource): BottomTabBarStyle {
    const normal = new SymbolGlyphModifier(icon);
    normal.fontColor([$r('app.color.text_secondary')]);
    const selected = new SymbolGlyphModifier(icon);
    selected.fontColor([styleAccent(this.settings.uiStyle, this.settings.accentColor)]);
    const symbol: TabBarSymbol = {
      normal: normal,
      selected: selected
    };
    return BottomTabBarStyle.of(symbol, this.text(label.id))
      .labelStyle({
        selectedColor: styleAccent(this.settings.uiStyle, this.settings.accentColor),
        unselectedColor: $r('app.color.text_secondary'),
        maxLines: 1
      });
  }

  private tabBarMaterial(): uiMaterial.ImmersiveMaterial {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THIN,
      interactive: true,
      lightEffect: { color: styleAccent(this.settings.uiStyle, this.settings.accentColor) }
    });
  }

  private pageTitle(): Resource {
    const home: boolean = this.sidebarLayout() ? this.showHome : this.currentTab === TAB_HOME;
    return home ? $r('app.string.home') : $r('app.string.disks');
  }

  private titleOptions(): NavigationTitleOptions {
    return {
      barStyle: BarStyle.STANDARD,
      backgroundColor: styleSidebarBg(this.settings.uiStyle)
    };
  }

  private openReadScopeDialog(): void {
    if (this.scanning || this.confirming || this.sessionActive || this.endingSession) {
      return;
    }
    if (BenchmarkService.get().isBusy()) {
      this.showToast(BenchmarkService.get().isCleanupPending() ?
        $r('app.string.benchmark_cleanup_pending_notice') :
        $r('app.string.benchmark_smart_block'));
      return;
    }
    this.confirming = true;
    UsbReadScope.listGroups().then((list: UsbReadGroupList) => {
      if (!this.confirming) {
        return;
      }
      if (!list.checked) {
        this.confirming = false;
        this.showReadScopeFailure();
        return;
      }
      if (list.groups.length === 0) {
        this.confirming = false;
        this.showToast($r('app.string.read_scope_empty'));
        return;
      }
      this.scopeGroups = list.groups;
      const initial: string[] = this.initialReadScopeSelection(list.groups);
      this.readScopeController = new CustomDialogController({
        builder: ReadScopeDialog({
          uiStyle: this.settings.uiStyle,
          accentName: this.settings.accentColor,
          maxBodyHeight: this.warningBodyHeight(),
          groups: this.scopeGroups,
          initialSelected: initial,
          onCancel: (): void => {
            this.closeReadScopeDialog();
          },
          onConfirm: (keys: string[]): void => {
            this.closeReadScopeDialog();
            if (keys.length === 0) {
              return;
            }
            this.selectedReadGroupKeys = keys.slice();
            this.confirmManualScan();
          }
        }),
        autoCancel: true,
        alignment: DialogAlignment.Center,
        backgroundColor: styleCardBg(this.settings.uiStyle),
        cornerRadius: styleCardRadius(this.settings.uiStyle),
        width: this.breakpoint === Breakpoint.Sm ? '92%' : 520,
        cancel: (): void => {
          if (this.readScopeController === null) {
            return;
          }
          this.confirming = false;
          this.readScopeController = null;
        }
      });
      this.readScopeController.open();
    }).catch(() => {
      if (!this.confirming) {
        return;
      }
      this.confirming = false;
      this.showReadScopeFailure();
    });
  }

  private initialReadScopeSelection(groups: UsbReadGroup[]): string[] {
    const remembered: string[] = [];
    for (let i = 0; i < this.selectedReadGroupKeys.length; i++) {
      const key = this.selectedReadGroupKeys[i];
      for (let j = 0; j < groups.length; j++) {
        if (groups[j].key === key) {
          remembered.push(key);
          break;
        }
      }
    }
    if (remembered.length > 0) {
      return remembered;
    }
    const all: string[] = [];
    for (let i = 0; i < groups.length; i++) {
      all.push(groups[i].key);
    }
    return all;
  }

  private closeReadScopeDialog(): void {
    const controller: CustomDialogController | null = this.readScopeController;
    this.readScopeController = null;
    this.confirming = false;
    if (controller !== null) {
      controller.close();
    }
  }

  private showReadScopeFailure(): void {
    this.confirming = false;
    this.showToast($r('app.string.read_scope_check_failed'));
  }

  private confirmManualScan(): void {
    if (this.scanning || this.confirming || this.sessionActive || this.endingSession) {
      return;
    }
    if (BenchmarkService.get().isBusy()) {
      this.showToast(BenchmarkService.get().isCleanupPending() ?
        $r('app.string.benchmark_cleanup_pending_notice') :
        $r('app.string.benchmark_smart_block'));
      return;
    }
    if (this.selectedReadGroupKeys.length === 0) {
      this.confirming = false;
      this.openReadScopeDialog();
      return;
    }
    this.confirming = true;
    UsbReadScope.checkReady(this.selectedReadGroupKeys).then(
      (activity: UsbReadGroupResult) => {
        if (!this.confirming) {
          return;
        }
        if (!activity.checked) {
          this.confirming = false;
          this.showReadScopeFailure();
          return;
        }
        if (activity.busy) {
          this.confirming = false;
          this.showEjectRequiredDialog();
          return;
        }
        this.openReadWarningDialog();
      }).catch(() => {
      if (!this.confirming) {
        return;
      }
      this.confirming = false;
      this.showReadScopeFailure();
    });
  }

  private openReadWarningDialog(): void {
    this.readWarningController = new CustomDialogController({
      builder: ReadWarningDialog({
        uiStyle: this.settings.uiStyle,
        accentName: this.settings.accentColor,
        maxBodyHeight: this.warningBodyHeight(),
        onCancel: (): void => {
          this.closeReadWarningDialog();
        },
        onConfirm: (): void => {
          this.confirmReadWarning();
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      backgroundColor: styleCardBg(this.settings.uiStyle),
      cornerRadius: styleCardRadius(this.settings.uiStyle),
      width: this.breakpoint === Breakpoint.Sm ? '92%' : 520,
      cancel: (): void => {
        this.confirming = false;
        this.readWarningController = null;
      }
    });
    this.readWarningController.open();
  }

  private warningBodyHeight(): number {
    const viewport = this.windowHeight > 0 ? this.windowHeight : 720;
    return Math.max(160, Math.min(420, viewport - 250));
  }

  private closeReadWarningDialog(): void {
    const controller: CustomDialogController | null = this.readWarningController;
    this.readWarningController = null;
    this.confirming = false;
    if (controller !== null) {
      controller.close();
    }
  }

  private confirmReadWarning(): void {
    this.closeReadWarningDialog();
    if (this.scanning || this.sessionActive || this.endingSession) {
      return;
    }
    if (BenchmarkService.get().isBusy()) {
      this.showToast(BenchmarkService.get().isCleanupPending() ?
        $r('app.string.benchmark_cleanup_pending_notice') :
        $r('app.string.benchmark_smart_block'));
      return;
    }
    this.scan();
  }

  private onSettingsChanged(): void {
    if (!this.initialized) {
      return;
    }
    const next = this.settings;
    if (this.context !== null && next.language !== this.lastLanguage) {
      this.lastLanguage = next.language;
      this.dictionary.setLanguage(this.context, next.language);
    }
  }

  private applyUiStyle(style: string): void {
    if (this.settings.uiStyle === style) {
      return;
    }
    const next: AppSettings = this.settings.duplicate();
    next.uiStyle = style;
    this.settingsService.save(next);
    this.settings = next;
  }

  private scan(): void {
    try {
      this.beginScan();
    } catch (error) {
      this.scanToken++;
      this.resetScanState();
      this.messages = ['无法开始读取：' + (error as Error).message];
    }
  }

  private beginScan(): void {
    if (this.scanning || this.sessionActive || this.endingSession) {
      return;
    }
    if (this.selectedReadGroupKeys.length === 0) {
      this.showToast($r('app.string.read_scope_empty'));
      return;
    }
    if (BenchmarkService.get().isBusy()) {
      this.showToast(BenchmarkService.get().isCleanupPending() ?
        $r('app.string.benchmark_cleanup_pending_notice') :
        $r('app.string.benchmark_smart_block'));
      return;
    }
    if (!this.hasNativeScanControl()) {
      this.messages = ['native 模块缺少 USB 读取控制接口。请删除 entry/build、entry/.cxx 和 .hvigor 后重新构建。'];
      return;
    }
    this.clearScanRetryTimer();
    const token = ++this.scanToken;
    this.scanRetryUsed = false;
    this.scanning = true;
    this.cancelling = false;
    this.scanStage = 'permission';
    this.workerStarted = false;
    if (!this.setNativeScanCancelled(false)) {
      this.resetScanState();
      this.messages = ['native 模块缺少 USB 读取控制接口。请删除 entry/build、entry/.cxx 和 .hvigor 后重新构建。'];
      return;
    }
    this.requestPermissionsAndStart(token);
  }

  private requestPermissionsAndStart(token: number): void {
    UsbDiskProbe.preparePermissions(this.selectedReadGroupKeys).then(
      (permissions: UsbPermissionResult) => {
      if (token !== this.scanToken) {
        return;
      }
      if (native.isScanCancelled()) {
        this.resetScanState();
        this.messages = ['读取已取消'];
        return;
      }
      if (permissions.timedOut) {
        this.resetScanState();
        const text = this.stringById($r('app.string.scan_permission_timeout').id);
        this.messages = [text.length > 0 ? text : 'USB 授权超时'];
        return;
      }
      this.scanStage = 'checking';
      UsbReadScope.checkReady(this.selectedReadGroupKeys).then(
        (activity: UsbReadGroupResult) => {
          if (token !== this.scanToken) {
            return;
          }
          if (native.isScanCancelled()) {
            this.resetScanState();
            this.messages = ['读取已取消'];
            return;
          }
          if (!activity.checked) {
            this.resetScanState();
            this.showToast($r('app.string.read_scope_check_failed'));
            return;
          }
          if (activity.busy) {
            this.resetScanState();
            this.showEjectRequiredDialog();
            return;
          }
          this.startScanWorker(token);
        }).catch(() => {
        if (token !== this.scanToken) {
          return;
        }
        this.resetScanState();
        this.showToast($r('app.string.read_scope_check_failed'));
      });
    }).catch((error: Error) => {
      if (token !== this.scanToken) {
        return;
      }
      this.resetScanState();
      this.messages = ['USB 授权失败：' + error.message];
    });
  }

  private showEjectRequiredDialog(): void {
    try {
      this.getUIContext().getPromptAction().showDialog({
        title: $r('app.string.read_eject_required_title'),
        message: $r('app.string.read_eject_required_message'),
        buttons: [
          {
            text: $r('app.string.read_warning_cancel'),
            color: '#666666'
          },
          {
            text: $r('app.string.read_eject_required_confirm'),
            color: '#0A59F7'
          }
        ]
      }).then((result: ShowDialogSuccessResponse) => {
        if (result.index === 1) {
          this.confirmManualScan();
        }
      }).catch(() => {
      });
    } catch (error) {
      this.showToast($r('app.string.read_eject_required_title'));
    }
  }

  private startScanWorker(token: number): void {
    this.scanStage = 'starting';
    try {
      const scanWorker = new worker.ThreadWorker('entry/ets/workers/UsbScanWorker.ets');
      this.scanWorker = scanWorker;
      scanWorker.onmessage = (event: MessageEvents): void => {
        this.handleWorkerMessage(scanWorker, token, event);
      };
      scanWorker.onerror = (error: ErrorEvent): void => {
        this.handleWorkerError(scanWorker, token, error.message);
      };
      scanWorker.onAllErrors = (error: ErrorEvent): void => {
        this.handleWorkerError(scanWorker, token, error.message);
      };
      scanWorker.onmessageerror = (): void => {
        this.handleWorkerError(scanWorker, token, '返回消息无法解析');
      };
      this.startScanWatchdog(scanWorker, token);
      scanWorker.postMessage({
        threshold05: this.settings.threshold05,
        thresholdC5: this.settings.thresholdC5,
        thresholdC6: this.settings.thresholdC6,
        thresholdFF: this.settings.thresholdFF,
        groupKeys: this.selectedReadGroupKeys.slice()
      });
    } catch (error) {
      this.scanWorker = null;
      this.resetScanState();
      this.messages = ['无法启动读取线程：' + (error as Error).message];
    }
  }

  private handleWorkerMessage(scanWorker: worker.ThreadWorker, token: number,
    event: MessageEvents): void {
    if (this.scanWorker !== scanWorker || this.scanToken !== token) {
      return;
    }
    let message: UsbScanResult;
    try {
      message = JSON.parse(event.data as string) as UsbScanResult;
    } catch (error) {
      this.stopWorker(scanWorker);
      this.resetScanState();
      this.sessionActive = false;
      this.endingSession = false;
      this.messages = ['读取结果解析失败：' + (error as Error).message];
      return;
    }
    if (message.kind === 'started') {
      this.workerStarted = true;
      this.scanStage = 'reading';
      return;
    }
    if (message.kind === 'ended') {
      this.handleWorkerEnded(scanWorker, token, message);
      return;
    }
    if (message.kind !== 'result' || !Array.isArray(message.disks) ||
      !Array.isArray(message.messages)) {
      this.stopWorker(scanWorker);
      this.resetScanState();
      this.sessionActive = false;
      this.endingSession = false;
      this.messages = ['读取线程返回了无效结果'];
      return;
    }
    if (!message.held && message.disks.length === 0 && !this.scanRetryUsed &&
      !this.cancelling && !native.isScanCancelled() &&
      this.shouldRetryRead(message.messages)) {
      this.scheduleScanRetry(scanWorker, token);
      return;
    }
    this.resetScanState();
    const outcome = new DiskScanOutcome();
    outcome.disks = message.disks;
    outcome.messages = message.messages;
    if (message.held) {
      this.sessionActive = true;
      this.endingSession = false;
      this.applyScanOutcome(outcome);
      return;
    }
    this.stopWorker(scanWorker);
    this.sessionActive = false;
    this.endingSession = false;
    this.applyScanOutcome(outcome);
  }

  private handleWorkerError(scanWorker: worker.ThreadWorker, token: number,
    message: string): void {
    if (this.scanWorker !== scanWorker || this.scanToken !== token) {
      return;
    }
    this.stopWorker(scanWorker);
    this.resetScanState();
    this.sessionActive = false;
    this.endingSession = false;
    this.messages = ['读取线程失败：' + message];
  }

  private handleWorkerEnded(scanWorker: worker.ThreadWorker, token: number,
    message: UsbScanResult): void {
    if (this.scanWorker !== scanWorker || this.scanToken !== token) {
      return;
    }
    this.stopWorker(scanWorker);
    this.resetScanState();
    this.sessionActive = false;
    this.endingSession = false;
    if (message.remountFailed === true) {
      const text = this.stringById($r('app.string.session_remount_failed').id);
      if (text.length > 0 && this.messages.indexOf(text) < 0) {
        this.messages = this.messages.concat([text]);
        AppStorage.setOrCreate('diskinfoMessages', this.messages);
      }
      this.showToast($r('app.string.session_remount_failed'), 4000);
    } else {
      this.showToast($r('app.string.session_ended'));
    }
  }

  private shouldRetryRead(messages: string[]): boolean {
    for (const message of messages) {
      if (message.indexOf('NVMe ') >= 0 && message.indexOf('失败') >= 0) {
        return true;
      }
    }
    // ATA spin-up is handled once per device in UsbDiskProbe.tryAta with a
    // fixed time budget. Rescanning the whole USB device afterwards would
    // double the delay and make multi-disk reads feel stuck.
    return false;
  }

  private scheduleScanRetry(scanWorker: worker.ThreadWorker, token: number): void {
    this.scanRetryUsed = true;
    this.stopWorker(scanWorker);
    this.clearScanWatchdog();
    this.workerStarted = false;
    this.scanStage = 'retry';
    this.clearScanRetryTimer();
    this.scanRetryTimerId = setTimeout(() => {
      this.scanRetryTimerId = -1;
      if (this.scanToken !== token || !this.scanning) {
        return;
      }
      if (this.cancelling || native.isScanCancelled()) {
        this.scanToken++;
        this.resetScanState();
        this.messages = ['读取已取消'];
        return;
      }
      this.requestPermissionsAndStart(token);
    }, SCAN_RETRY_DELAY_MS);
  }

  private stopWorker(scanWorker: worker.ThreadWorker): void {
    this.scanWorker = null;
    try {
      scanWorker.terminate();
    } catch (error) {
    }
  }

  private startScanWatchdog(scanWorker: worker.ThreadWorker, token: number): void {
    this.clearScanWatchdog();
    this.scanWatchdogId = setTimeout(() => {
      this.scanWatchdogId = -1;
      if (this.scanWorker !== scanWorker || this.scanToken !== token || !this.scanning) {
        return;
      }
      if (!this.workerStarted) {
        // The Worker posts its startup receipt before touching USB. If even
        // that never arrived, it has not reached the scan and cannot own the
        // USB interface, so it is safe to terminate and recover the UI.
        this.stopWorker(scanWorker);
        this.resetScanState();
        const text = this.stringById($r('app.string.scan_stage_noresponse').id);
        this.messages = [text.length > 0 ? text : '读取线程没有响应'];
        return;
      }
      if (!this.cancelling) {
        this.scanStage = 'slow';
      }
    }, 20000);
  }

  private clearScanWatchdog(): void {
    if (this.scanWatchdogId >= 0) {
      clearTimeout(this.scanWatchdogId);
      this.scanWatchdogId = -1;
    }
  }

  private clearScanRetryTimer(): void {
    if (this.scanRetryTimerId >= 0) {
      clearTimeout(this.scanRetryTimerId);
      this.scanRetryTimerId = -1;
    }
  }

  private resetScanState(): void {
    this.clearScanWatchdog();
    this.clearScanRetryTimer();
    this.scanning = false;
    this.cancelling = false;
    this.scanStage = '';
    this.workerStarted = false;
  }

  private applyScanOutcome(outcome: DiskScanOutcome): void {
    this.disks = outcome.disks;
    this.messages = outcome.messages;
    AppStorage.setOrCreate('diskinfoMessages', outcome.messages);
    if (!this.containsNode(this.selectedNode)) {
      const nextNode = this.disks.length > 0 ? this.disks[0].node : '';
      if (this.selectedNode !== nextNode) {
        this.serialRevealed = false;
      }
      this.selectedNode = nextNode;
    }
    this.lastScan = this.clock();
    this.sampleHistory();
    this.syncMechanicalHint();
  }

  private cancelScan(): void {
    if (!this.scanning || this.cancelling) {
      return;
    }
    this.cancelling = true;
    this.setNativeScanCancelled(true);
    if (this.scanWorker === null) {
      // Waiting for permission or the automatic retry. No Worker owns the
      // USB interface yet, so the UI can stop immediately.
      this.scanToken++;
      this.resetScanState();
      this.messages = ['读取已取消'];
    }
  }

  private endReadingSession(): void {
    if (!this.sessionActive || this.endingSession) {
      return;
    }
    this.endingSession = true;
    this.setNativeScanCancelled(true);
    if (this.scanWorker === null) {
      this.sessionActive = false;
      this.endingSession = false;
      return;
    }
    try {
      this.scanWorker.postMessage('end');
    } catch (error) {
      this.stopWorker(this.scanWorker);
      this.sessionActive = false;
      this.endingSession = false;
      this.messages = ['结束读取失败：' + (error as Error).message];
    }
  }

  private cancelForLifecycle(): void {
    this.setNativeScanCancelled(true);
    try {
      BenchmarkService.get().cancel();
    } catch (error) {
    }
    try {
      if (typeof native.benchmarkCancel === 'function') {
        native.benchmarkCancel();
      }
    } catch (error) {
    }
    if (this.scanning && this.scanWorker === null) {
      this.scanToken++;
      this.resetScanState();
      this.messages = ['读取已取消'];
    }
  }

  private showToast(message: Resource, duration: number = 2000): void {
    try {
      this.getUIContext().getPromptAction().showToast({
        message: message,
        duration: duration
      });
    } catch (error) {
    }
  }

  private stringById(id: number): string {
    if (this.context === null) {
      return '';
    }
    try {
      return this.context.resourceManager.getStringSync(id);
    } catch (error) {
      return '';
    }
  }

  private blockIfBenchmarkBusy(): boolean {
    if (BenchmarkService.get().isBusy()) {
      this.showToast(BenchmarkService.get().isCleanupPending() ?
        $r('app.string.benchmark_cleanup_pending_notice') :
        $r('app.string.benchmark_leave_block'));
      return true;
    }
    return false;
  }

  private hasNativeScanControl(): boolean {
    try {
      return typeof native.setScanCancelled === 'function' &&
        typeof native.isScanCancelled === 'function';
    } catch (error) {
      return false;
    }
  }

  private setNativeScanCancelled(cancelled: boolean): boolean {
    try {
      if (typeof native.setScanCancelled !== 'function') {
        return false;
      }
      native.setScanCancelled(cancelled);
      return true;
    } catch (error) {
      return false;
    }
  }

  private containsNode(node: string): boolean {
    if (node.length === 0) {
      return false;
    }
    for (const disk of this.disks) {
      if (disk.node === node) {
        return true;
      }
    }
    return false;
  }

  private clock(): string {
    const now = new Date();
    const hours = now.getHours().toString().padStart(2, '0');
    const minutes = now.getMinutes().toString().padStart(2, '0');
    const seconds = now.getSeconds().toString().padStart(2, '0');
    return hours + ':' + minutes + ':' + seconds;
  }

  private selectDisk(node: string): void {
    if (this.blockIfBenchmarkBusy()) {
      return;
    }
    if (this.selectedNode !== node) {
      this.serialRevealed = false;
    }
    this.selectedNode = node;
    this.showHome = false;
    this.benchmarkActive = false;
    this.syncMechanicalHint();
    const stored = this.histories.get(node);
    this.history = stored !== undefined ? stored.slice(0) : [];
    if (this.desktopStack.size() > 1) {
      this.desktopStack.popToIndex(0);
    }
  }

  /** Lets the benchmark page suggest the Default profile for a rotating disk. */
  private syncMechanicalHint(): void {
    let mechanical = false;
    for (let i = 0; i < this.disks.length; i++) {
      if (this.disks[i].node === this.selectedNode) {
        mechanical = !this.disks[i].isSsd;
        break;
      }
    }
    AppStorage.setOrCreate('diskinfoMechanical', mechanical);
  }

  private openHome(): void {
    if (this.blockIfBenchmarkBusy()) {
      return;
    }
    this.showHome = true;
    this.benchmarkActive = false;
    if (this.desktopStack.size() > 1) {
      this.desktopStack.popToIndex(0);
    }
  }

  private sampleHistory(): void {
    if (this.disks.length === 0 || this.selectedNode.length === 0) {
      return;
    }
    const disk = this.currentDisk();
    if (disk.temperature < 0) {
      return;
    }
    const stored = this.histories.get(this.selectedNode);
    const list = stored !== undefined ? stored.slice(0) : [];
    list.push(disk.temperature);
    while (list.length > 60) {
      list.shift();
    }
    this.histories.set(this.selectedNode, list);
    this.history = list.slice(0);
  }

  private currentDisk(): NativeDisk {
    for (const disk of this.disks) {
      if (disk.node === this.selectedNode) {
        return disk;
      }
    }
    return this.disks[0];
  }

  private text(id: number): string {
    if (this.context === null) {
      return '';
    }
    try {
      return this.context.resourceManager.getStringSync(id);
    } catch (error) {
      return '';
    }
  }

  private healthText(health: number): string {
    if (health === HEALTH_GOOD) {
      return this.text($r('app.string.status_good').id);
    }
    if (health === HEALTH_CAUTION) {
      return this.text($r('app.string.status_caution').id);
    }
    if (health === HEALTH_BAD) {
      return this.text($r('app.string.status_bad').id);
    }
    return this.text($r('app.string.status_unknown').id);
  }

  private healthColor(health: number): Resource {
    if (health === HEALTH_GOOD) {
      return $r('app.color.good');
    }
    if (health === HEALTH_CAUTION) {
      return $r('app.color.caution');
    }
    if (health === HEALTH_BAD) {
      return $r('app.color.bad');
    }
    return $r('app.color.unknown');
  }

  private busText(disk: NativeDisk): string {
    if (disk.bus === 'nvme') {
      return this.text($r('app.string.bus_nvme').id);
    }
    if (disk.bus === 'usb') {
      return this.text($r('app.string.bus_usb').id);
    }
    if (disk.bus === 'ata') {
      return this.text($r('app.string.bus_ata').id);
    }
    return this.text($r('app.string.bus_unknown').id);
  }

  private modelText(disk: NativeDisk): string {
    return disk.model.length > 0 ? disk.model : '---';
  }

  private capacityText(disk: NativeDisk): string {
    return disk.capacityBytes > 0 ? formatBytes(disk.capacityBytes) :
      this.text($r('app.string.value_na').id);
  }

  private temperatureText(disk: NativeDisk): string {
    return formatTemperature(disk.temperature, this.settings.useCelsius);
  }

  private lifeText(disk: NativeDisk): string {
    return disk.life >= 0 ? disk.life.toString() + ' %' : this.text($r('app.string.value_na').id);
  }

  private hoursText(disk: NativeDisk): string {
    if (!disk.powerOnHoursKnown) {
      return this.text($r('app.string.value_na').id);
    }
    if (disk.powerOnHours > 0) {
      return formatNumber(disk.powerOnHours) + ' ' + this.text($r('app.string.unit_hours').id);
    }
    if (disk.powerOnMinutes > 0) {
      return formatNumber(disk.powerOnMinutes) + ' ' + this.text($r('app.string.unit_minutes').id);
    }
    if (disk.powerOnActive) {
      return this.text($r('app.string.power_on_under_minute').id);
    }
    return '0 ' + this.text($r('app.string.unit_hours').id);
  }

  private countText(disk: NativeDisk): string {
    if (disk.powerOnCount <= 0) {
      return this.text($r('app.string.value_na').id);
    }
    return formatNumber(disk.powerOnCount) + ' ' + this.text($r('app.string.unit_times').id);
  }

  private alarmActive(disk: NativeDisk): boolean {
    return disk.temperature >= 0 && disk.temperature >= this.settings.alarmTemperature;
  }

  private diskItems(): DiskListItem[] {
    const items: DiskListItem[] = [];
    for (const disk of this.disks) {
      const item = new DiskListItem();
      item.node = disk.node;
      item.title = this.modelText(disk);
      const bus = this.busText(disk);
      const capacity = disk.capacityBytes > 0 ? formatBytes(disk.capacityBytes) : '';
      item.subtitle = capacity.length > 0 ? bus + ' · ' + capacity : bus;
      item.health = disk.health;
      items.push(item);
    }
    return items;
  }

  private infoEntries(revealSerial: boolean = false): InfoEntry[] {
    const disk = this.currentDisk();
    const entries: InfoEntry[] = [];
    this.addEntry(entries, $r('app.string.info_model').id, this.modelText(disk));
    this.addEntry(entries, $r('app.string.capacity').id, this.capacityText(disk));
    this.addEntry(entries, $r('app.string.info_bus').id, this.busText(disk));
    this.addEntry(entries, $r('app.string.info_interface').id,
      disk.interface.length > 0 ? disk.interface : this.busText(disk));
    this.addEntry(entries, $r('app.string.info_transfer').id, disk.transferMode);
    this.addEntry(entries, $r('app.string.info_form_factor').id, disk.formFactor);
    this.addEntry(entries, $r('app.string.info_rotation').id, this.rotationText(disk));
    this.addEntry(entries, $r('app.string.info_firmware').id, disk.firmware);
    this.addEntry(entries, $r('app.string.info_serial').id,
      this.serialText(disk, revealSerial), true);
    this.addEntry(entries, $r('app.string.info_features').id, disk.features);
    return entries;
  }

  private addEntry(entries: InfoEntry[], labelId: number, value: string,
    revealable: boolean = false): void {
    if (value.length === 0) {
      return;
    }
    const entry = new InfoEntry();
    entry.label = this.text(labelId);
    entry.value = value;
    entry.revealable = revealable;
    entries.push(entry);
  }

  private rotationText(disk: NativeDisk): string {
    if (disk.isSsd) {
      return this.text($r('app.string.rotation_ssd').id);
    }
    if (disk.rotationRate > 0) {
      const suffix = disk.rotationRateEstimated ?
        ' · ' + this.text($r('app.string.rotation_estimated').id) : '';
      return formatNumber(disk.rotationRate) + ' ' +
        this.text($r('app.string.unit_rpm').id) + suffix;
    }
    return this.text($r('app.string.rotation_hdd').id) + ' · ' +
      this.text($r('app.string.rotation_unreported').id);
  }

  private serialText(disk: NativeDisk, reveal: boolean): string {
    if (disk.serial.length === 0) {
      return '';
    }
    return reveal ? disk.serial : maskSerialHalf(disk.serial);
  }

  private lastScanLine(): string {
    if (this.lastScan.length === 0) {
      return '';
    }
    return this.text($r('app.string.last_scan').id) + ' ' + this.lastScan;
  }

  private appVersion(): string {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      return info.versionName;
    } catch (error) {
      return '';
    }
  }

  private onHome(): boolean {
    return this.sidebarLayout() ? this.showHome : this.currentTab === TAB_HOME;
  }

  /**
   * Builds the shared report model from exactly the values shown on screen:
   * hidden serials, raw format and temperature units follow the current
   * settings, and estimated HDD life is labelled as an estimate.
   */
  private buildHealthReport(maskSerial: boolean): ReportDocument {
    const disk = this.currentDisk();
    const now = new Date();
    const doc = new ReportDocument();
    const version = this.appVersion();
    doc.appVersion = 'VeloDisk' + (version.length > 0 ? ' ' + version : '');
    doc.title = this.text($r('app.string.report_health_title').id);
    doc.subtitle = this.modelText(disk);
    doc.meta = this.busText(disk) + ' · ' + this.capacityText(disk) + ' · ' +
      this.healthText(disk.health);
    doc.generatedAt = this.text($r('app.string.report_generated').id) + ': ' +
      displayTimestamp(now);
    doc.fileNamePrefix = 'VeloDisk-Health-' + fileTimestamp(now);
    doc.accentColor = this.settings.uiStyle === 'crystal' ? '#0A84FF' :
      (this.settings.uiStyle === 'nocturne' ? '#087F5B' :
        accentColor(this.settings.accentColor));
    doc.footer = this.text($r('app.string.report_footer').id);

    let lifeLabel = this.text($r('app.string.life').id);
    if (!disk.isSsd) {
      lifeLabel = this.text($r('app.string.life_condition').id);
    }
    let lifeValue = this.lifeText(disk);
    if (disk.lifeEstimated) {
      lifeValue += ' (' + this.text($r('app.string.life_estimated').id) + ')';
    }
    const hours = this.hoursText(disk);
    const count = this.countText(disk);
    const hoursValue = disk.powerOnCount > 0 && hours !== this.text($r('app.string.value_na').id) ?
      hours + ' · ' + count : hours;
    doc.kpis.push(new ReportPair(this.text($r('app.string.health').id),
      this.healthText(disk.health)));
    doc.kpis.push(new ReportPair(this.text($r('app.string.temperature').id),
      this.temperatureText(disk), false,
      this.alarmActive(disk)));
    doc.kpis.push(new ReportPair(lifeLabel, lifeValue));
    doc.kpis.push(new ReportPair(this.text($r('app.string.power_on_hours').id),
      hoursValue));

    const info = new ReportSection();
    info.title = this.text($r('app.string.info_title').id);
    const entries = this.infoEntries(!maskSerial);
    for (let i = 0; i < entries.length; i++) {
      info.pairs.push(new ReportPair(entries[i].label, entries[i].value,
        entries[i].label === this.text($r('app.string.info_serial').id), false));
    }
    info.pairsInTwoColumns = true;
    doc.sections.push(info);

    const smart = new ReportSection();
    smart.title = this.text($r('app.string.smart_title').id);
    if (disk.smartAvailable) {
      const nvme = disk.smartKey === 'SmartNVMe';
      const rows = this.smartRows();
      if (nvme) {
        smart.headers = [this.text($r('app.string.col_id').id),
          this.text($r('app.string.col_name').id),
          this.text($r('app.string.col_raw').id)];
        smart.colWidths = [0.7, 3.2, 2.4];
        smart.monoColumns = [0, 2];
      } else {
        smart.headers = [this.text($r('app.string.col_id').id),
          this.text($r('app.string.col_name').id),
          this.text($r('app.string.col_current').id),
          this.text($r('app.string.col_worst').id),
          this.text($r('app.string.col_threshold').id),
          this.text($r('app.string.col_raw').id)];
        smart.colWidths = [0.65, 3.2, 1.1, 1.1, 1.3, 2.2];
        smart.monoColumns = [0, 2, 3, 4, 5];
      }
      for (let i = 0; i < rows.length; i++) {
        const row = rows[i];
        let cells: string[] = [];
        if (nvme) {
          cells = [row.id, row.name, row.raw];
        } else {
          cells = [row.id, row.name, row.current, row.worst, row.threshold, row.raw];
        }
        smart.rows.push(new ReportTableRow(cells, row.warn ? 1 : 0));
      }
      if (nvme) {
        smart.notes.push(this.text($r('app.string.smart_nvme_hint').id));
      }
      smart.notes.push(this.text($r('app.string.smart_usb_warning').id));
    } else {
      smart.notes.push(this.text($r('app.string.smart_unavailable').id));
    }
    if (disk.thresholdsMissing === true) {
      smart.notes.push(this.text($r('app.string.report_thresholds_missing').id));
    }
    if (!disk.isSsd && disk.life >= 0) {
      smart.notes.push(this.text($r('app.string.report_hdd_life_note').id));
    }
    doc.sections.push(smart);
    return doc;
  }

  private openHealthExport(): void {
    if (this.disks.length === 0 || this.scanning) {
      return;
    }
    this.exportStatus = '';
    this.exportFailed = false;
    this.exportOpen = true;
  }

  private async runHealthExport(format: string, maskSerial: boolean): Promise<void> {
    if (this.exportBusy) {
      return;
    }
    this.exportBusy = true;
    this.exportFailed = false;
    this.exportStatus = this.text($r('app.string.export_generating').id);
    try {
      if (this.context === null) {
        throw new Error('missing context');
      }
      const result = await exportReportDocument(this.context,
        this.buildHealthReport(maskSerial), format);
      if (result.cancelled) {
        this.exportOpen = false;
        this.exportStatus = '';
      } else if (result.ok) {
        this.exportStatus = this.text($r('app.string.export_saved').id) + ' ' +
          result.fileName;
      } else {
        this.exportFailed = true;
        this.exportStatus = this.text($r('app.string.export_failed').id) + ': ' +
          result.message;
      }
    } catch (error) {
      this.exportFailed = true;
      this.exportStatus = this.text($r('app.string.export_failed').id) + ': ' +
        (error as Error).message;
    } finally {
      this.exportBusy = false;
    }
  }

  private smartRows(): SmartRow[] {
    const disk = this.currentDisk();
    const rows: SmartRow[] = [];
    for (const attr of disk.attributes) {
      const row = new SmartRow();
      row.id = hexId(attr.id);
      row.name = this.dictionary.attributeName(disk.smartKey, attr.id);
      if (disk.smartKey === 'SmartNVMe') {
        row.current = '---';
        row.worst = '---';
        row.threshold = '---';
      } else {
        row.current = attr.current.toString();
        row.worst = attr.worst.toString();
        row.threshold = attr.threshold.toString();
        row.warn = attr.threshold > 0 && attr.current < attr.threshold;
      }
      row.raw = formatRaw(attr, disk.smartKey, this.settings.rawHexadecimal, this.settings.useCelsius);
      rows.push(row);
    }
    return rows;
  }

  private openSettings(): void {
    if (this.blockIfBenchmarkBusy()) {
      return;
    }
    this.benchmarkActive = false;
    if (this.sidebarLayout()) {
      this.pushDesktopPage(ROUTE_SETTINGS);
    } else {
      this.mobileStack.pushPath(new NavPathInfo(ROUTE_SETTINGS, null));
    }
  }

  private openAbout(): void {
    if (this.blockIfBenchmarkBusy()) {
      return;
    }
    this.benchmarkActive = false;
    if (this.sidebarLayout()) {
      if (this.desktopStack.size() === 0) {
        this.desktopStack.pushPath(new NavPathInfo(ROUTE_MAIN, null));
      }
      this.desktopStack.pushPath(new NavPathInfo(ROUTE_ABOUT, null));
    } else {
      this.mobileStack.pushPath(new NavPathInfo(ROUTE_ABOUT, null));
    }
  }

  private openDiagnostics(): void {
    if (this.blockIfBenchmarkBusy()) {
      return;
    }
    this.benchmarkActive = false;
    AppStorage.setOrCreate('diskinfoMessages', this.messages);
    if (this.sidebarLayout()) {
      this.pushDesktopPage(ROUTE_DIAGNOSTICS);
    } else {
      this.mobileStack.pushPath(new NavPathInfo(ROUTE_DIAGNOSTICS, null));
    }
  }

  private openBenchmark(): void {
    if (this.scanning || this.sessionActive || this.endingSession || this.confirming) {
      this.showToast($r('app.string.benchmark_session_block'));
      return;
    }
    if (this.blockIfBenchmarkBusy()) {
      return;
    }
    if (this.benchmarkActive) {
      return;
    }
    this.benchmarkActive = true;
    if (this.sidebarLayout()) {
      this.pushDesktopPage(ROUTE_BENCHMARK);
    } else {
      this.mobileStack.pushPath(new NavPathInfo(ROUTE_BENCHMARK, null));
    }
  }

  // ── 页面与外壳 ─────────────────────────────────────────

  private readingActionLabel(): Resource {
    if (this.sessionActive) {
      return this.endingSession ? $r('app.string.ending_reading') :
        $r('app.string.end_reading');
    }
    if (this.scanning) {
      return this.cancelling ? $r('app.string.stopping_reading') :
        $r('app.string.stop_reading');
    }
    return $r('app.string.read_drive');
  }

  private readingActionEnabled(): boolean {
    if (this.endingSession) {
      return false;
    }
    if (this.scanning) {
      return !this.cancelling;
    }
    if (this.confirming) {
      return false;
    }
    return true;
  }

  private readingActionBackground(): ResourceColor {
    if (this.scanning) {
      return $r('app.color.bad');
    }
    if (this.sessionActive) {
      return styleAccentBg(this.settings.uiStyle, this.settings.accentColor);
    }
    return styleAccent(this.settings.uiStyle, this.settings.accentColor);
  }

  private readingActionForeground(): ResourceColor {
    if (this.scanning) {
      return Color.White;
    }
    if (this.sessionActive) {
      return styleAccent(this.settings.uiStyle, this.settings.accentColor);
    }
    return styleOnAccent(this.settings.uiStyle);
  }

  private readingActionIcon(): Resource {
    if (this.scanning || this.sessionActive) {
      return $r('sys.symbol.xmark');
    }
    return $r('sys.symbol.arrow_clockwise');
  }

  private onReadingAction(): void {
    if (this.scanning) {
      this.cancelScan();
      return;
    }
    if (this.sessionActive) {
      this.endReadingSession();
      return;
    }
    this.openReadScopeDialog();
  }

  @Builder
  topIconButton(icon: Resource, label: Resource, action: () => void) {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph(icon)
        .fontSize(18)
        .fontColor([$r('app.color.text_primary')])
    }
    .width(34)
    .height(34)
    .backgroundColor(Color.Transparent)
    .hoverEffect(HoverEffect.Highlight)
    .accessibilityText(label)
    .onClick(action)
  }

  /**
   * Reads live in the navigation title bar next to Diagnostics / Settings so
   * the content area stays free. Read and end-reading share one slot.
   */
  @Builder
  topBarActions() {
    Row({ space: 4 }) {
      if (this.sidebarLayout() && this.scanning && !this.cancelling) {
        Text(this.scanStageLabel())
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .constraintSize({ maxWidth: 220 })
          .margin({ right: 4 })
      }
      Button({ type: ButtonType.Normal }) {
        Row({ space: 5 }) {
          SymbolGlyph(this.readingActionIcon())
            .fontSize(this.sidebarLayout() ? 15 : 14)
            .fontColor([this.readingActionForeground()])
          Text(this.readingActionLabel())
            .fontSize(this.sidebarLayout() ? 13 : 12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.readingActionForeground())
            .maxLines(1)
        }
      }
      .height(32)
      .padding({ left: this.sidebarLayout() ? 11 : 8, right: this.sidebarLayout() ? 11 : 8 })
      .backgroundColor(this.readingActionBackground())
      .borderRadius(styleControlRadius(this.settings.uiStyle))
      .enabled(this.readingActionEnabled())
      .onClick((): void => {
        this.onReadingAction();
      })

      if (!this.onHome() && this.disks.length > 0) {
        Button($r('app.string.export'))
          .type(ButtonType.Normal)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .height(32)
          .padding({ left: 10, right: 10 })
          .backgroundColor(styleChipBg(this.settings.uiStyle))
          .borderRadius(styleControlRadius(this.settings.uiStyle))
          .enabled(!this.scanning && !this.confirming)
          .onClick((): void => {
            this.openHealthExport();
          })
      }

      // Desktop/tablet expose Benchmark in the sidebar; the compact shell
      // keeps an icon in the title bar instead.
      if (!this.sidebarLayout()) {
        this.topIconButton($r('sys.symbol.stopwatch'), $r('app.string.benchmark_entry'),
          (): void => {
            this.openBenchmark();
          })
      }
      this.topIconButton($r('sys.symbol.stethoscope'), $r('app.string.diagnostics'),
        (): void => {
          this.openDiagnostics();
        })
      this.topIconButton($r('sys.symbol.gearshape'), $r('app.string.settings'),
        (): void => {
          this.openSettings();
        })
    }
    .height('100%')
    .padding({ left: 4, right: 8 })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.End)
  }

  @Builder
  pageMap(name: string) {
    if (name === ROUTE_MAIN) {
      this.desktopMain()
    } else if (name === ROUTE_SETTINGS) {
      SettingsPage({
        onOpenAbout: () => {
          this.openAbout();
        }
      })
    } else if (name === ROUTE_DIAGNOSTICS) {
      DiagnosticsPage()
    } else if (name === ROUTE_BENCHMARK) {
      BenchmarkPage()
    } else {
      AboutPage()
    }
  }

  @Builder
  desktopMain() {
    NavDestination() {
      Column() {
          Column() {
          if (this.showHome) {
            this.homeView()
          } else {
            this.dashboard()
          }
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .linearGradient(stylePageGradient(this.settings.uiStyle))
    }
    .title(this.pageTitle(), this.titleOptions())
    .hideBackButton(true)
    .menus(this.topBarActions())
    .linearGradient(stylePageGradient(this.settings.uiStyle))
  }

  @Builder
  desktopShell() {
    Navigation(this.desktopStack) {
      DiskSidebar({
        items: this.diskItems(),
        selectedNode: this.selectedNode,
        homeSelected: this.showHome && !this.benchmarkActive,
        disksSelected: !this.showHome && !this.benchmarkActive,
        benchmarkSelected: this.benchmarkActive,
        scanning: this.scanning,
        lastScan: this.lastScan,
        warningCount: this.messages.length,
        accentName: this.settings.accentColor,
        uiStyle: this.settings.uiStyle,
        onSelect: (node: string) => {
          this.selectDisk(node);
        },
        onOpenHome: () => {
          this.openHome();
        },
        onOpenDisks: () => {
          this.openDisks();
        },
        onOpenAbout: () => {
          this.openAbout();
        },
        onOpenBenchmark: () => {
          this.openBenchmark();
        }
      })
    }
    .mode(NavigationMode.Split)
    .navBarWidth(ShellSpec.SIDEBAR_WIDTH)
    .navBarWidthRange([80, 104])
    .hideTitleBar(true)
    .hideBackButton(true)
    .navDestination(this.pageMap)
    .divider({ color: $r('app.color.divider'), startMargin: 0, endMargin: 0 })
    .width('100%')
    .height('100%')
    .linearGradient(stylePageGradient(this.settings.uiStyle))
  }

  @Builder
  mobileShell() {
    Navigation(this.mobileStack) {
      this.compactTabs()
    }
    .mode(NavigationMode.Stack)
    .title(this.pageTitle(), this.titleOptions())
    .titleMode(NavigationTitleMode.Mini)
    .hideBackButton(true)
    .menus(this.topBarActions())
    .navDestination(this.pageMap)
    .width('100%')
    .height('100%')
    .linearGradient(stylePageGradient(this.settings.uiStyle))
  }

  // ── 底部悬浮页签（手机 / 平板 / 窄窗口） ─────────────────

  @Builder
  compactTabs() {
    Column() {
      Tabs({ barPosition: BarPosition.End, index: this.currentTab }) {
        TabContent() {
          this.homeView()
        }
        .tabBar(this.tabBarStyle($r('app.string.home'), $r('sys.symbol.house')))

        TabContent() {
          this.dashboard()
        }
        .tabBar(this.tabBarStyle($r('app.string.disks'), $r('sys.symbol.externaldrive')))
      }
      .width('100%')
      .layoutWeight(1)
      .barMode(BarMode.Fixed)
      .barOverlap(true)
      .barFloatingStyle({
        barWidth: {
          smallBarWidth: ShellSpec.TAB_BAR_WIDTH_SMALL,
          mediumBarWidth: ShellSpec.TAB_BAR_WIDTH_MEDIUM,
          largeBarWidth: ShellSpec.TAB_BAR_WIDTH_LARGE
        },
        barSideMargin: ShellSpec.TAB_BAR_SIDE_MARGIN,
        barBottomMargin: ShellSpec.TAB_BAR_BOTTOM_GAP,
        systemMaterial: this.tabBarMaterial()
      })
      .onChange((index: number) => {
        this.currentTab = index;
      })
    }
    .width('100%')
    .height('100%')
    .linearGradient(stylePageGradient(this.settings.uiStyle))
  }

  // ── 首页：介绍与使用步骤 ───────────────────────────────

  @Builder
  homeHero() {
    Column({ space: 10 }) {
      Image($r('app.media.startIcon'))
        .width(72)
        .height(72)
        .borderRadius(20)
        .clip(true)

      Text($r('app.string.brand_name'))
        .fontSize(30)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))

      Row({ space: 8 }) {
        Row()
          .width(26)
          .height(3)
          .borderRadius(2)
          .backgroundColor(styleAccent(this.settings.uiStyle, this.settings.accentColor))
        Text($r('app.string.app_tagline'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
      }
      .alignItems(VerticalAlign.Center)

      Text($r('app.string.home_intro'))
        .fontSize(14)
        .lineHeight(22)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
        .constraintSize({ maxWidth: 520 })
    }
    .width('100%')
    .padding({ top: 24, bottom: 8 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  homeDeviceCard(item: DiskListItem) {
    Row({ space: 12 }) {
      Stack() {
        Circle()
          .width(38)
          .height(38)
          .fill(styleAccentBg(this.settings.uiStyle, this.settings.accentColor))
        SymbolGlyph($r('sys.symbol.externaldrive'))
          .fontSize(19)
          .fontColor([styleAccent(this.settings.uiStyle, this.settings.accentColor)])
      }
      .width(38)
      .height(38)

      Column({ space: 3 }) {
        Text(item.title)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(item.subtitle)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Row({ space: 6 }) {
        Circle()
          .width(8)
          .height(8)
          .fill(this.healthColor(item.health))
        Text(this.healthText(item.health))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.healthColor(item.health))
          .maxLines(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(14)
          .fontColor([$r('app.color.text_tertiary')])
      }
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 12, bottom: 12 })
    .backgroundColor(styleCardBg(this.settings.uiStyle))
    .backdropBlur(styleBlur(this.settings.uiStyle))
    .borderRadius(styleCardRadius(this.settings.uiStyle))
    .borderWidth(styleCardBorderWidth(this.settings.uiStyle))
    .borderColor(styleCardBorder(this.settings.uiStyle))
    .shadow(styleShadow(this.settings.uiStyle))
    .onClick((): void => {
      this.openDevice(item.node);
    })
  }

  @Builder
  homeFeatureCard(icon: Resource, title: Resource, desc: Resource) {
    Column({ space: 8 }) {
      Stack() {
        Circle()
          .width(36)
          .height(36)
          .fill(styleAccentBg(this.settings.uiStyle, this.settings.accentColor))
        SymbolGlyph(icon)
          .fontSize(18)
          .fontColor([styleAccent(this.settings.uiStyle, this.settings.accentColor)])
      }
      .width(36)
      .height(36)

      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
        .textAlign(TextAlign.Center)
      Text(desc)
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
        .textAlign(TextAlign.Center)
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(OVERVIEW_FEATURE_CARD_HEIGHT)
    .padding(16)
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(styleCardBg(this.settings.uiStyle))
    .backdropBlur(styleBlur(this.settings.uiStyle))
    .borderRadius(styleCardRadius(this.settings.uiStyle))
    .borderWidth(styleCardBorderWidth(this.settings.uiStyle))
    .borderColor(styleCardBorder(this.settings.uiStyle))
    .shadow(styleShadow(this.settings.uiStyle))
  }

  @Builder
  homeStyleOption(styleName: string, label: Resource) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: 6 }) {
        Circle()
          .width(8)
          .height(8)
          .fill(styleAccent(styleName, this.settings.accentColor))
        Text(label)
          .fontSize(12)
          .fontWeight(this.settings.uiStyle === styleName ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.settings.uiStyle === styleName ?
            styleAccent(styleName, this.settings.accentColor) : $r('app.color.text_secondary'))
          .maxLines(1)
      }
      .justifyContent(FlexAlign.Center)
    }
    .layoutWeight(1)
    .height(36)
    .padding({ left: 8, right: 8 })
    .backgroundColor(this.settings.uiStyle === styleName ?
      styleAccentBg(styleName, this.settings.accentColor) : styleChipBg(this.settings.uiStyle))
    .borderRadius(styleChipRadius(this.settings.uiStyle))
    .borderWidth(this.settings.uiStyle === styleName ? 1 : 0)
    .borderColor(styleAccent(styleName, this.settings.accentColor))
    .hoverEffect(HoverEffect.Highlight)
    .accessibilityText(label)
    .onClick((): void => {
      this.applyUiStyle(styleName);
    })
  }

  @Builder
  overviewEmpty() {
    Column({ space: 8 }) {
      Stack() {
        Circle()
          .width(52)
          .height(52)
          .fill(styleAccentBg(this.settings.uiStyle, this.settings.accentColor))
        SymbolGlyph($r('sys.symbol.externaldrive'))
          .fontSize(25)
          .fontColor([styleAccent(this.settings.uiStyle, this.settings.accentColor)])
      }
      .width(52)
      .height(52)

      Text($r('app.string.overview_empty_title'))
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
      Text($r('app.string.overview_empty_body'))
        .fontSize(13)
        .lineHeight(20)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
        .constraintSize({ maxWidth: 480 })
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 26, bottom: 26 })
    .backgroundColor(styleCardBg(this.settings.uiStyle))
    .backdropBlur(styleBlur(this.settings.uiStyle))
    .borderRadius(styleCardRadius(this.settings.uiStyle))
    .borderWidth(styleCardBorderWidth(this.settings.uiStyle))
    .borderColor(styleCardBorder(this.settings.uiStyle))
    .shadow(styleShadow(this.settings.uiStyle))
  }

  private openDevice(node: string): void {
    if (this.blockIfBenchmarkBusy()) {
      return;
    }
    this.selectDisk(node);
    if (!this.sidebarLayout()) {
      this.currentTab = TAB_DISKS;
    }
  }

  private openDisks(): void {
    if (this.blockIfBenchmarkBusy()) {
      return;
    }
    if (this.sidebarLayout()) {
      this.showHome = false;
      this.benchmarkActive = false;
      if (this.desktopStack.size() > 1) {
        this.desktopStack.popToIndex(0);
      }
    } else {
      this.currentTab = TAB_DISKS;
    }
  }

  private scanStageLabel(): Resource {
    if (this.scanStage === 'permission') {
      return $r('app.string.scan_stage_permission');
    }
    if (this.scanStage === 'starting') {
      return $r('app.string.scan_stage_starting');
    }
    if (this.scanStage === 'checking') {
      return $r('app.string.scan_stage_checking');
    }
    if (this.scanStage === 'slow') {
      return $r('app.string.scan_stage_slow');
    }
    if (this.scanStage === 'retry') {
      return $r('app.string.scan_stage_retry');
    }
    return $r('app.string.scan_stage_starting');
  }

  @Builder
  homeView() {
    Scroll() {
      Column() {
        Column({ space: 20 }) {
          this.homeHero()

          Column({ space: 10 }) {
            Row() {
              Text($r('app.string.overview_devices_title'))
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              if (this.lastScanLine().length > 0) {
                Text(this.lastScanLine())
                  .fontSize(11)
                  .fontColor($r('app.color.text_tertiary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
            }
            .width('100%')

            if (this.disks.length === 0) {
              this.overviewEmpty()
            } else {
              Column({ space: 8 }) {
                ForEach(this.diskItems(), (item: DiskListItem) => {
                  this.homeDeviceCard(item)
                }, (item: DiskListItem) =>
                  item.node + item.title + item.subtitle + item.health.toString())
              }
              .width('100%')
            }
          }
          .width('100%')

          GridRow({ columns: 12, gutter: { x: 12, y: 12 } }) {
            GridCol({ span: { xs: 12, sm: 12, md: 4, lg: 4 } }) {
              this.homeFeatureCard($r('sys.symbol.checkmark_shield'),
                $r('app.string.feature_health_title'),
                $r('app.string.feature_health_desc'))
            }
            GridCol({ span: { xs: 12, sm: 12, md: 4, lg: 4 } }) {
              this.homeFeatureCard($r('sys.symbol.stopwatch'),
                $r('app.string.feature_performance_title'),
                $r('app.string.feature_performance_desc'))
            }
            GridCol({ span: { xs: 12, sm: 12, md: 4, lg: 4 } }) {
              this.homeFeatureCard($r('sys.symbol.folder'),
                $r('app.string.feature_reports_title'),
                $r('app.string.feature_reports_desc'))
            }
          }
          .width('100%')

          Column({ space: 10 }) {
            Text($r('app.string.style_title'))
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .width('100%')
            Row({ space: 8 }) {
              this.homeStyleOption(STYLE_CLASSIC, $r('app.string.style_classic'))
              this.homeStyleOption(STYLE_CRYSTAL, $r('app.string.style_crystal'))
              this.homeStyleOption(STYLE_NOCTURNE, $r('app.string.style_nocturne'))
            }
            .width('100%')
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 13, bottom: 14 })
          .backgroundColor(styleCardBg(this.settings.uiStyle))
          .backdropBlur(styleBlur(this.settings.uiStyle))
          .borderRadius(styleCardRadius(this.settings.uiStyle))
          .borderWidth(styleCardBorderWidth(this.settings.uiStyle))
          .borderColor(styleCardBorder(this.settings.uiStyle))
          .shadow(styleShadow(this.settings.uiStyle))

          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.checkmark_shield'))
              .fontSize(14)
              .fontColor([$r('app.color.text_secondary')])
            Text($r('app.string.home_local_note'))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .constraintSize({ maxWidth: this.sidebarLayout() ? 1040 : 720 })
      }
      .width('100%')
      .padding({
        left: Layout.pagePadding(this.breakpoint),
        right: Layout.pagePadding(this.breakpoint),
        top: Layout.pagePadding(this.breakpoint),
        bottom: this.sidebarLayout() ? 24 : 96
      })
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Auto)
    .linearGradient(stylePageGradient(this.settings.uiStyle))
  }

  // ── 仪表盘内容 ─────────────────────────────────────────

  @Builder
  hddTip() {
    Row({ space: 10 }) {
      Circle()
        .width(8)
        .height(8)
        .fill(styleAccent(this.settings.uiStyle, this.settings.accentColor))
      Text($r('app.string.hdd_tip'))
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.text_secondary'))
        .layoutWeight(1)
      Button($r('app.string.hdd_tip_action'))
        .type(ButtonType.Normal)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .height(32)
        .padding({ left: 12, right: 12 })
        .borderRadius(styleControlRadius(this.settings.uiStyle))
        .backgroundColor(styleChipBg(this.settings.uiStyle))
        .fontColor(styleAccent(this.settings.uiStyle, this.settings.accentColor))
        .onClick((): void => {
          this.openBenchmark();
        })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(styleAccentBg(this.settings.uiStyle, this.settings.accentColor))
    .borderRadius(styleChipRadius(this.settings.uiStyle))
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  thresholdsMissingBanner() {
    Text($r('app.string.report_thresholds_missing'))
      .fontSize(12)
      .lineHeight(18)
      .fontColor($r('app.color.text_secondary'))
      .width('100%')
      .padding(14)
      .backgroundColor(styleWarnBg(this.settings.uiStyle))
      .borderRadius(12)
      .borderWidth(this.settings.uiStyle === 'nocturne' ? 1 : 0)
      .borderColor(styleWarnBorder(this.settings.uiStyle))
  }

  @Builder
  warningBanner() {
    Row({ space: 10 }) {
      Circle()
        .width(8)
        .height(8)
        .fill($r('app.color.caution'))
      Column({ space: 2 }) {
        Text($r('app.string.warnings'))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Text(this.messages[0])
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Button($r('app.string.diagnostics'))
        .type(ButtonType.Normal)
        .fontSize(12)
        .height(32)
        .padding({ left: 12, right: 12 })
        .borderRadius(styleControlRadius(this.settings.uiStyle))
        .backgroundColor(styleChipBg(this.settings.uiStyle))
        .fontColor($r('app.color.text_primary'))
        .onClick(() => {
          this.openDiagnostics();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(styleWarnBg(this.settings.uiStyle))
    .borderRadius(12)
  }

  @Builder
  smartUnavailable() {
    Column({ space: 8 }) {
      Text($r('app.string.smart_title'))
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
      Text($r('app.string.smart_unavailable'))
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
        .lineHeight(18)
      Button($r('app.string.diagnostics'))
        .type(ButtonType.Normal)
        .fontSize(12)
        .height(32)
        .padding({ left: 12, right: 12 })
        .borderRadius(styleControlRadius(this.settings.uiStyle))
        .backgroundColor(styleChipBg(this.settings.uiStyle))
        .fontColor($r('app.color.text_primary'))
        .margin({ top: 4 })
        .onClick(() => {
          this.openDiagnostics();
        })
    }
    .width('100%')
    .padding(18)
    .backgroundColor(styleCardBg(this.settings.uiStyle))
    .backdropBlur(styleBlur(this.settings.uiStyle))
    .borderRadius(styleCardRadius(this.settings.uiStyle))
    .borderWidth(styleCardBorderWidth(this.settings.uiStyle))
    .borderColor(styleCardBorder(this.settings.uiStyle))
    .shadow(styleShadow(this.settings.uiStyle))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  diskChip(item: DiskListItem) {
    Row({ space: 6 }) {
      Circle()
        .width(7)
        .height(7)
        .fill(this.healthColor(item.health))
      Text(item.title)
        .fontSize(12)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .borderRadius(styleChipRadius(this.settings.uiStyle))
    .backgroundColor(this.selectedNode === item.node ? styleCardBg(this.settings.uiStyle) : styleChipBg(this.settings.uiStyle))
    .onClick(() => {
      this.selectDisk(item.node);
    })
  }

  @Builder
  mobileDiskHead() {
    Column({ space: 10 }) {
      if (this.diskItems().length > 1) {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.diskItems(), (item: DiskListItem) => {
              this.diskChip(item)
            }, (item: DiskListItem) => item.node + item.title + item.subtitle)
          }
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
      }

      Row({ space: 10 }) {
        Column({ space: 3 }) {
          Text(this.modelText(this.currentDisk()))
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.busText(this.currentDisk()) + ' · ' + this.capacityText(this.currentDisk()))
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Row({ space: 6 }) {
          Circle()
            .width(9)
            .height(9)
            .fill(this.healthColor(this.currentDisk().health))
          Text(this.healthText(this.currentDisk().health))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
        }
      }
      .width('100%')

      if (this.lastScanLine().length > 0) {
        Text(this.lastScanLine())
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  dashboard() {
    Column() {
      if (this.disks.length === 0) {
        Column({ space: 10 }) {
          Text($r('app.string.manual_scan_title'))
            .fontSize(16)
            .fontColor($r('app.color.text_secondary'))
          Text($r('app.string.manual_scan_hint'))
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: Layout.pageGap(this.breakpoint) }) {
            this.mobileDiskHead()
            if (!this.currentDisk().isSsd) {
              this.hddTip()
            }
            if (this.currentDisk().thresholdsMissing === true) {
              this.thresholdsMissingBanner()
            }
            if (this.messages.length > 0) {
              this.warningBanner()
            }
            OverviewCards({
              health: this.currentDisk().health,
              healthText: this.healthText(this.currentDisk().health),
              temperatureText: this.temperatureText(this.currentDisk()),
              temperatureAlarm: this.alarmActive(this.currentDisk()),
              lifeText: this.lifeText(this.currentDisk()),
              lifeEstimated: this.currentDisk().lifeEstimated,
              powerOnHoursText: this.hoursText(this.currentDisk()),
              powerOnCountText: this.countText(this.currentDisk()),
              uiStyle: this.settings.uiStyle,
              isMechanical: !this.currentDisk().isSsd
            })
            DeviceInfoGrid({
              entries: this.infoEntries(this.serialRevealed),
              uiStyle: this.settings.uiStyle,
              serialRevealed: this.serialRevealed,
              onToggleSerial: (): void => {
                this.serialRevealed = !this.serialRevealed;
              }
            })
            if (this.currentDisk().smartAvailable && this.history.length > 1) {
              ThermalChart({
                points: this.history,
                useCelsius: this.settings.useCelsius,
                uiStyle: this.settings.uiStyle
              })
            }
            if (this.currentDisk().smartAvailable) {
              SmartTable({
                rows: this.smartRows(),
                showAta: this.currentDisk().smartKey !== 'SmartNVMe',
                uiStyle: this.settings.uiStyle
              })
            } else {
              this.smartUnavailable()
            }
          }
          .width('100%')
          .padding({
            left: Layout.pagePadding(this.breakpoint),
            right: Layout.pagePadding(this.breakpoint),
            top: Layout.pagePadding(this.breakpoint),
            bottom: this.sidebarLayout() ? 24 : 96
          })
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
    .linearGradient(stylePageGradient(this.settings.uiStyle))
  }

  build() {
    Stack() {
      Column() {
        if (this.sidebarLayout()) {
          this.desktopShell()
        } else {
          this.mobileShell()
        }
      }
      .width('100%')
      .height('100%')
      .linearGradient(stylePageGradient(this.settings.uiStyle))

      if (this.exportOpen) {
        ExportSheet({
          title: $r('app.string.export_health_report'),
          subtitle: this.disks.length > 0 ? this.currentDisk().model : '',
          styleName: this.settings.uiStyle,
          accentName: this.settings.accentColor,
          busy: this.exportBusy,
          status: this.exportStatus,
          failed: this.exportFailed,
          hasSerial: this.disks.length > 0 && this.currentDisk().serial.length > 0,
          onClose: (): void => {
            if (!this.exportBusy) {
              this.exportOpen = false;
              this.exportStatus = '';
            }
          },
          onExport: (format: string, maskSerial: boolean): void => {
            this.runHealthExport(format, maskSerial);
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .linearGradient(stylePageGradient(this.settings.uiStyle))
    .onAreaChange((oldArea: Area, newArea: Area) => {
      const raw = newArea.width;
      let width: number = 0;
      if (typeof raw === 'number') {
        width = raw;
      } else if (typeof raw === 'string') {
        width = parseFloat(raw);
      }
      if (width > 0) {
        this.updateBreakpoint(width);
      }
      const rawHeight = newArea.height;
      let height: number = 0;
      if (typeof rawHeight === 'number') {
        height = rawHeight;
      } else if (typeof rawHeight === 'string') {
        height = parseFloat(rawHeight);
      }
      if (height > 0) {
        this.windowHeight = height;
      }
    })
  }
}
