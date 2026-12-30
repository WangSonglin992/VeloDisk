import { common, bundleManager } from '@kit.AbilityKit';
import { ShowDialogSuccessResponse } from '@kit.ArkUI';
import { AppSettings } from '../service/SettingsService';
import { Breakpoint, Layout } from '../service/Responsive';
import {
  BENCHMARK_COUNTS,
  BENCHMARK_PROFILES,
  BENCHMARK_SIZES,
  BenchmarkDirectionView,
  BenchmarkRowView,
  BenchmarkService,
  BenchmarkTarget,
  BenchmarkUiState
} from '../service/BenchmarkService';
import { accentBgColor, accentColor } from '../service/Theme';
import { ExportSheet } from '../components/ExportSheet';
import {
  ReportDocument,
  ReportPair,
  ReportSection,
  ReportTableRow,
  displayTimestamp,
  fileTimestamp
} from '../service/ReportDocument';
import { exportReportDocument } from '../service/ReportExporter';
import {
  styleAccent,
  styleAccentBg,
  styleBenchmarkWrite,
  styleBlur,
  styleCardBg,
  styleCardBorder,
  styleCardBorderWidth,
  styleCardRadius,
  styleChipBg,
  styleChipRadius,
  styleControlRadius,
  styleInsetBg,
  styleOnAccent,
  stylePageBg,
  styleShadow,
  styleSidebarBg,
  styleWarnBg
} from '../service/UiStyle';

const POLL_INTERVAL_MS: number = 250;

@Component
export struct BenchmarkView {
  @StorageLink('diskinfoBreakpoint') breakpoint: number = Breakpoint.Lg;
  @StorageLink('diskinfoSettings') settings: AppSettings = new AppSettings();
  @StorageLink('diskinfoMechanical') mechanical: boolean = false;
  @State snapshot: BenchmarkUiState = BenchmarkService.get().snapshot();
  @State exportOpen: boolean = false;
  @State exportBusy: boolean = false;
  @State exportStatus: string = '';
  @State exportFailed: boolean = false;
  private timerId: number = -1;

  aboutToAppear(): void {
    AppStorage.setOrCreate('diskinfoBenchmarkActive', true);
    this.refresh();
    this.prepareTargets();
    this.timerId = setInterval(() => {
      this.refresh();
    }, POLL_INTERVAL_MS);
  }

  aboutToDisappear(): void {
    AppStorage.setOrCreate('diskinfoBenchmarkActive', false);
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private refresh(): void {
    this.snapshot = BenchmarkService.get().snapshot();
  }

  private locked(): boolean {
    return this.snapshot.running || this.snapshot.starting || this.snapshot.stopping ||
      this.snapshot.cleanupPending;
  }

  private canStart(): boolean {
    return this.snapshot.nativeReady && !this.locked() &&
      this.snapshot.targets.length > 0;
  }

  private async prepareTargets(): Promise<void> {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      return;
    }
    await BenchmarkService.get().refreshTargets(host as common.Context);
    this.refresh();
  }

  private targetOptions(): SelectOption[] {
    const options: SelectOption[] = [];
    for (let i = 0; i < this.snapshot.targets.length; i++) {
      options.push({ value: this.snapshot.targets[i].label });
    }
    return options;
  }

  private currentTargetLabel(): string {
    const index = this.snapshot.targetIndex;
    if (index >= 0 && index < this.snapshot.targets.length) {
      return this.snapshot.targets[index].label;
    }
    return '';
  }

  private currentTargetExternal(): boolean {
    const index = this.snapshot.targetIndex;
    if (index >= 0 && index < this.snapshot.targets.length) {
      return this.snapshot.targets[index].external;
    }
    return false;
  }

  private async refreshDevices(): Promise<void> {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      return;
    }
    await BenchmarkService.get().refreshTargets(host as common.Context);
    this.refresh();
  }

  private selectWidth(): number {
    return this.breakpoint === Breakpoint.Sm ? 168 : 224;
  }

  private profileOptions(): SelectOption[] {
    const options: SelectOption[] = [];
    for (let i = 0; i < BENCHMARK_PROFILES.length; i++) {
      options.push({ value: BENCHMARK_PROFILES[i].name });
    }
    return options;
  }

  private sizeOptions(): SelectOption[] {
    const options: SelectOption[] = [];
    for (let i = 0; i < BENCHMARK_SIZES.length; i++) {
      options.push({ value: BENCHMARK_SIZES[i].label });
    }
    return options;
  }

  private countOptions(): SelectOption[] {
    const options: SelectOption[] = [];
    for (let i = 0; i < BENCHMARK_COUNTS.length; i++) {
      options.push({ value: BENCHMARK_COUNTS[i].toString() });
    }
    return options;
  }

  private profileDescription(): string {
    return BENCHMARK_PROFILES[this.snapshot.profileIndex].description;
  }

  private phaseLabel(): Resource {
    if (!this.snapshot.running && this.snapshot.starting) {
      return $r('app.string.benchmark_starting');
    }
    if (this.snapshot.phase === 'fill') {
      return $r('app.string.benchmark_phase_fill');
    }
    if (this.snapshot.phase === 'flush') {
      return $r('app.string.benchmark_phase_flush');
    }
    if (this.snapshot.phase === 'warmup') {
      return $r('app.string.benchmark_phase_warmup');
    }
    if (this.snapshot.phase === 'run') {
      return $r('app.string.benchmark_phase_run');
    }
    if (this.snapshot.phase === 'interval') {
      return $r('app.string.benchmark_phase_interval');
    }
    if (this.snapshot.phase === 'cleanup') {
      return $r('app.string.benchmark_phase_cleanup');
    }
    if (this.snapshot.phase === 'done') {
      return $r('app.string.benchmark_phase_done');
    }
    if (this.snapshot.phase === 'cancelled') {
      return $r('app.string.benchmark_phase_cancelled');
    }
    if (this.snapshot.phase === 'error') {
      return $r('app.string.benchmark_phase_error');
    }
    return $r('app.string.benchmark_phase_idle');
  }

  private errorLabel(): Resource {
    if (this.snapshot.errorKind === 'busy') {
      return $r('app.string.benchmark_error_busy');
    }
    if (this.snapshot.errorKind === 'no_folder') {
      return $r('app.string.benchmark_error_no_folder');
    }
    if (this.snapshot.errorKind === 'disk_busy') {
      return $r('app.string.benchmark_error_disk_busy');
    }
    if (this.snapshot.errorKind === 'space') {
      return $r('app.string.benchmark_error_space');
    }
    if (this.snapshot.errorKind === 'open') {
      return $r('app.string.benchmark_error_open');
    }
    if (this.snapshot.errorKind === 'start') {
      return $r('app.string.benchmark_error_start');
    }
    if (this.snapshot.errorKind === 'benchmark') {
      return $r('app.string.benchmark_phase_error');
    }
    if (this.snapshot.errorKind === 'native_missing') {
      return $r('app.string.benchmark_error_native');
    }
    return $r('app.string.benchmark_phase_error');
  }

  private progressValue(): number {
    if (this.snapshot.phase === 'fill' || this.snapshot.phase === 'flush') {
      return Math.max(0, Math.min(100, this.snapshot.fillProgress * 100));
    }
    return Math.max(0, Math.min(100, this.snapshot.progress * 100));
  }

  private phaseTimeText(): string {
    if (this.snapshot.phaseDurationMs <= 0) {
      return '';
    }
    return (this.snapshot.phaseElapsedMs / 1000).toFixed(1) + ' / ' +
      (this.snapshot.phaseDurationMs / 1000).toFixed(1) + ' s';
  }

  private directionLabel(): Resource {
    return this.snapshot.direction === 'write' ?
      $r('app.string.benchmark_direction_write') :
      $r('app.string.benchmark_direction_read');
  }

  private groupDigits(text: string): string {
    let out = '';
    let digits = 0;
    for (let i = text.length - 1; i >= 0; i--) {
      out = text.charAt(i) + out;
      digits++;
      if (digits % 3 === 0 && i > 0) {
        out = ',' + out;
      }
    }
    return out;
  }

  private formatSpeed(value: number): string {
    const text = value.toFixed(2);
    const dot = text.indexOf('.');
    if (dot < 0) {
      return this.groupDigits(text);
    }
    return this.groupDigits(text.substring(0, dot)) + text.substring(dot);
  }

  private formatIops(value: number): string {
    return this.groupDigits(Math.round(value).toString());
  }

  private formatLatency(value: number): string {
    const text = value.toFixed(1);
    const dot = text.indexOf('.');
    if (dot < 0) {
      return this.groupDigits(text);
    }
    return this.groupDigits(text.substring(0, dot)) + text.substring(dot);
  }

  private jobSummary(): string {
    return this.snapshot.jobProfileName + ' · ' + this.snapshot.jobSizeLabel +
      ' · ' + this.snapshot.jobTestCount.toString() + '×';
  }

  /** Peak throughput across reads and writes, used to scale CDM-style bars. */
  private barMaximum(): number {
    let max = 0;
    for (let i = 0; i < this.snapshot.rows.length; i++) {
      const row = this.snapshot.rows[i];
      if (row.read.valid && row.read.megabytesPerSecond > max) {
        max = row.read.megabytesPerSecond;
      }
      if (row.write.valid && row.write.megabytesPerSecond > max) {
        max = row.write.megabytesPerSecond;
      }
    }
    return max;
  }

  private barPercent(value: number, valid: boolean): string {
    const max = this.barMaximum();
    if (!valid || max <= 0 || value <= 0) {
      return '0%';
    }
    let percent = value / max * 100;
    if (percent < 2) {
      percent = 2;
    }
    if (percent > 100) {
      percent = 100;
    }
    return percent.toFixed(1) + '%';
  }

  private async chooseFolder(): Promise<void> {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      return;
    }
    await BenchmarkService.get().chooseFolder(host as common.Context);
    this.refresh();
  }

  private async startBenchmark(): Promise<void> {
    if (this.currentTargetExternal()) {
      this.confirmExternalBenchmark();
      return;
    }
    await this.runBenchmark();
  }

  private confirmExternalBenchmark(): void {
    try {
      this.getUIContext().getPromptAction().showDialog({
        title: $r('app.string.benchmark_risk_title'),
        message: $r('app.string.benchmark_risk_message'),
        buttons: [
          { text: $r('app.string.read_warning_cancel'), color: '#666666' },
          { text: $r('app.string.benchmark_risk_confirm'), color: '#D93025' }
        ]
      }).then((result: ShowDialogSuccessResponse) => {
        if (result.index === 1) {
          void this.runBenchmark();
        }
      }).catch(() => {
      });
    } catch (error) {
    }
  }

  private async runBenchmark(): Promise<void> {
    const service = BenchmarkService.get();
    try {
      await service.start();
      this.refresh();
    } catch (error) {
      this.refresh();
    }
    this.refresh();
  }

  private stopBenchmark(): void {
    BenchmarkService.get().cancel();
    this.refresh();
  }

  private canExport(): boolean {
    return !this.locked() && this.snapshot.rows.length > 0;
  }

  private text(id: number): string {
    try {
      const host = this.getUIContext().getHostContext();
      if (host === undefined) {
        return '';
      }
      return host.resourceManager.getStringSync(id);
    } catch (error) {
      return '';
    }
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

  /** Builds a completed/cancelled benchmark report; values mirror the table. */
  private buildBenchmarkReport(): ReportDocument {
    const snap = this.snapshot;
    const now = new Date();
    const doc = new ReportDocument();
    const version = this.appVersion();
    doc.appVersion = 'VeloDisk' + (version.length > 0 ? ' ' + version : '');
    doc.title = this.text($r('app.string.report_benchmark_title').id);
    doc.subtitle = snap.jobProfileName + ' · ' + snap.jobSizeLabel + ' · ' +
      snap.jobTestCount.toString() + '×';
    doc.meta = this.text($r('app.string.benchmark_target').id) + ': ' +
      snap.folderLabel;
    doc.generatedAt = this.text($r('app.string.report_generated').id) + ': ' +
      displayTimestamp(now);
    doc.fileNamePrefix = 'VeloDisk-Benchmark-' + fileTimestamp(now);
    doc.accentColor = this.settings.uiStyle === 'crystal' ? '#0A84FF' :
      (this.settings.uiStyle === 'nocturne' ? '#087F5B' :
        accentColor(this.settings.accentColor));
    doc.footer = this.text($r('app.string.report_footer').id);

    doc.kpis.push(new ReportPair(this.text($r('app.string.benchmark_profile').id),
      snap.jobProfileName, true));
    doc.kpis.push(new ReportPair(this.text($r('app.string.benchmark_size').id),
      snap.jobSizeLabel, true));
    doc.kpis.push(new ReportPair(this.text($r('app.string.benchmark_count').id),
      snap.jobTestCount.toString() + '×', true));
    doc.kpis.push(new ReportPair(this.text($r('app.string.benchmark_completed_tests').id),
      snap.completedTests.toString() + ' / ' + snap.totalTests.toString(), true));

    const config = new ReportSection();
    config.title = this.text($r('app.string.benchmark_settings').id);
    config.pairs.push(new ReportPair(this.text($r('app.string.benchmark_profile').id),
      snap.jobProfileName));
    if (snap.jobProfileDescription.length > 0) {
      config.pairs.push(new ReportPair(this.text($r('app.string.report_description').id),
        snap.jobProfileDescription));
    }
    config.pairs.push(new ReportPair(this.text($r('app.string.benchmark_size').id),
      snap.jobSizeLabel, true));
    config.pairs.push(new ReportPair(this.text($r('app.string.benchmark_target').id),
      snap.folderLabel, true));
    config.pairsInTwoColumns = true;
    doc.sections.push(config);

    const results = new ReportSection();
    results.title = this.text($r('app.string.benchmark_results').id);
    const read = this.text($r('app.string.benchmark_direction_read').id);
    const write = this.text($r('app.string.benchmark_direction_write').id);
    const latency = this.text($r('app.string.benchmark_latency').id);
    results.headers = [this.text($r('app.string.report_test').id),
      read + ' MB/s', write + ' MB/s', read + ' IOPS', write + ' IOPS',
      read + ' ' + latency + ' (µs)', write + ' ' + latency + ' (µs)'];
    results.colWidths = [2.4, 1.1, 1.1, 1.2, 1.2, 1.5, 1.5];
    results.monoColumns = [1, 2, 3, 4, 5, 6];
    for (let i = 0; i < snap.rows.length; i++) {
      const row = snap.rows[i];
      const cells: string[] = [row.label];
      cells.push(row.read.valid ? this.formatSpeed(row.read.megabytesPerSecond) : '---');
      cells.push(row.write.valid ? this.formatSpeed(row.write.megabytesPerSecond) : '---');
      cells.push(row.read.valid ? this.formatIops(row.read.iops) : '---');
      cells.push(row.write.valid ? this.formatIops(row.write.iops) : '---');
      cells.push(row.read.valid ? this.formatLatency(row.read.latencyUs) : '---');
      cells.push(row.write.valid ? this.formatLatency(row.write.latencyUs) : '---');
      results.rows.push(new ReportTableRow(cells, 0));
    }
    results.notes.push(this.text($r('app.string.benchmark_results_hint').id));
    results.notes.push(this.text($r('app.string.benchmark_note_body').id));
    if (snap.degraded) {
      results.notes.push(this.text($r('app.string.benchmark_worker_warning').id) + ' ' +
        snap.degradedEffectiveWorkers.toString() + ' / ' +
        snap.degradedRequestedWorkers.toString());
    }
    if (snap.cacheFallback || !snap.directIo) {
      results.notes.push(this.text($r('app.string.benchmark_cache_warning').id));
    }
    if (snap.cleanupWarning.length > 0) {
      results.notes.push(this.text($r('app.string.benchmark_cleanup_warning').id) + ' ' +
        snap.cleanupWarning);
    }
    if (snap.trashCleanupUsed) {
      results.notes.push(this.text($r('app.string.benchmark_trash_notice').id));
    }
    if (this.currentTargetExternal()) {
      results.notes.push(this.text($r('app.string.benchmark_external_warning').id));
    }
    doc.sections.push(results);
    return doc;
  }

  private openExport(): void {
    if (!this.canExport()) {
      return;
    }
    this.exportStatus = '';
    this.exportFailed = false;
    this.exportOpen = true;
  }

  private async runExport(format: string): Promise<void> {
    if (this.exportBusy) {
      return;
    }
    this.exportBusy = true;
    this.exportFailed = false;
    this.exportStatus = this.text($r('app.string.export_generating').id);
    try {
      const host = this.getUIContext().getHostContext();
      if (host === undefined) {
        throw new Error('missing context');
      }
      const result = await exportReportDocument(host as common.Context,
        this.buildBenchmarkReport(), format);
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

  @Builder
  cardTitle(title: Resource) {
    Text(title)
      .fontSize(15)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_primary'))
      .width('100%')
  }

  @Builder
  hddNotice() {
    if (this.mechanical) {
      Text($r('app.string.hdd_tip'))
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .backgroundColor(styleAccentBg(this.settings.uiStyle, this.settings.accentColor))
        .borderRadius(styleChipRadius(this.settings.uiStyle))
    }
  }

  @Builder
  safetyNotice() {
    if (this.currentTargetExternal()) {
      Column({ space: 6 }) {
        Text($r('app.string.benchmark_safety_notice_title'))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.caution'))
          .width('100%')
        Text($r('app.string.benchmark_safety_notice_body'))
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 14 })
      .backgroundColor(styleWarnBg(this.settings.uiStyle))
      .borderRadius(styleChipRadius(this.settings.uiStyle))
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  externalNotice() {
    if (this.currentTargetExternal()) {
      Text($r('app.string.benchmark_external_warning'))
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.caution'))
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .backgroundColor(styleWarnBg(this.settings.uiStyle))
        .borderRadius(styleChipRadius(this.settings.uiStyle))
    }
  }

  @Builder
  targetCard() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.folder'))
          .fontSize(20)
          .fontColor([styleAccent(this.settings.uiStyle, this.settings.accentColor)])
        this.cardTitle($r('app.string.benchmark_device'))
      }
      .width('100%')

      if (this.snapshot.targets.length > 0) {
        Select(this.targetOptions())
          .selected(this.snapshot.targetIndex)
          .value(this.currentTargetLabel())
          .font({ size: 14, weight: FontWeight.Medium })
          .width('100%')
          .height(40)
          .backgroundColor(styleInsetBg(this.settings.uiStyle))
          .borderRadius(styleControlRadius(this.settings.uiStyle))
          .enabled(!this.locked())
          .onSelect((index: number) => {
            BenchmarkService.get().selectTarget(index);
            this.refresh();
          })
      } else {
        Text($r('app.string.benchmark_no_folder'))
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }

      if (this.snapshot.folderUri.length > 0) {
        Text(this.snapshot.folderUri)
          .fontSize(11)
          .lineHeight(16)
          .fontColor($r('app.color.text_tertiary'))
          .wordBreak(WordBreak.BREAK_ALL)
          .width('100%')
      }

      Text($r('app.string.benchmark_device_hint'))
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')

      this.externalNotice()

      Button({ type: ButtonType.Normal }) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(16)
            .fontColor([styleAccent(this.settings.uiStyle, this.settings.accentColor)])
          Text($r('app.string.refresh'))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(styleAccent(this.settings.uiStyle, this.settings.accentColor))
        }
      }
      .height(40)
      .padding({ left: 14, right: 14 })
      .backgroundColor(styleAccentBg(this.settings.uiStyle, this.settings.accentColor))
      .borderRadius(styleControlRadius(this.settings.uiStyle))
      .enabled(!this.locked())
      .onClick(() => {
        this.refreshDevices();
      })
    }
    .width('100%')
    .padding(Layout.cardPadding(this.breakpoint))
    .backgroundColor(styleCardBg(this.settings.uiStyle))
    .backdropBlur(styleBlur(this.settings.uiStyle))
    .borderRadius(styleCardRadius(this.settings.uiStyle))
    .borderWidth(styleCardBorderWidth(this.settings.uiStyle))
    .borderColor(styleCardBorder(this.settings.uiStyle))
    .shadow(styleShadow(this.settings.uiStyle))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  settingRow(label: Resource, options: SelectOption[], selected: number,
    value: string, onSelect: (index: number) => void) {
    Row({ space: 10 }) {
      Text(label)
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
      Select(options)
        .selected(selected)
        .value(value)
        .font({ size: 13 })
        .width(this.selectWidth())
        .enabled(!this.locked())
        .onSelect((index: number) => {
          onSelect(index);
        })
    }
    .width('100%')
    .height(46)
  }

  @Builder
  settingsCard() {
    Column({ space: 4 }) {
      this.cardTitle($r('app.string.benchmark_settings'))

      Row({ space: 10 }) {
        Text($r('app.string.benchmark_profile'))
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
        Select(this.profileOptions())
          .selected(this.snapshot.profileIndex)
          .value(BENCHMARK_PROFILES[this.snapshot.profileIndex].name)
          .font({ size: 13 })
          .width(this.selectWidth())
          .enabled(!this.locked())
          .onSelect((index: number) => {
            BenchmarkService.get().setProfileIndex(index);
            this.refresh();
          })
      }
      .width('100%')
      .height(46)

      Text(this.profileDescription())
        .fontSize(11)
        .lineHeight(16)
        .fontColor($r('app.color.text_tertiary'))
        .width('100%')

      Divider()
        .color($r('app.color.divider'))
        .margin({ top: 4, bottom: 2 })

      Row({ space: 10 }) {
        Text($r('app.string.benchmark_size'))
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
        Select(this.sizeOptions())
          .selected(this.snapshot.sizeIndex)
          .value(BENCHMARK_SIZES[this.snapshot.sizeIndex].label)
          .font({ size: 13 })
          .width(this.selectWidth())
          .enabled(!this.locked())
          .onSelect((index: number) => {
            BenchmarkService.get().setSizeIndex(index);
            this.refresh();
          })
      }
      .width('100%')
      .height(46)

      Divider()
        .color($r('app.color.divider'))

      Row({ space: 10 }) {
        Text($r('app.string.benchmark_count'))
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
        Select(this.countOptions())
          .selected(this.snapshot.countIndex)
          .value(BENCHMARK_COUNTS[this.snapshot.countIndex].toString())
          .font({ size: 13 })
          .width(this.selectWidth())
          .enabled(!this.locked())
          .onSelect((index: number) => {
            BenchmarkService.get().setCountIndex(index);
            this.refresh();
          })
      }
      .width('100%')
      .height(46)
    }
    .width('100%')
    .padding(Layout.cardPadding(this.breakpoint))
    .backgroundColor(styleCardBg(this.settings.uiStyle))
    .backdropBlur(styleBlur(this.settings.uiStyle))
    .borderRadius(styleCardRadius(this.settings.uiStyle))
    .borderWidth(styleCardBorderWidth(this.settings.uiStyle))
    .borderColor(styleCardBorder(this.settings.uiStyle))
    .shadow(styleShadow(this.settings.uiStyle))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  noteCard() {
    Column({ space: 7 }) {
      Text($r('app.string.benchmark_note_title'))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.caution'))
        .width('100%')
      Text($r('app.string.benchmark_note_body'))
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .backgroundColor(styleWarnBg(this.settings.uiStyle))
    .borderRadius(styleChipRadius(this.settings.uiStyle))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  actionButtons() {
    Row({ space: 10 }) {
      if (this.snapshot.running) {
        Button({ type: ButtonType.Normal }) {
          Text(this.snapshot.stopping ?
            $r('app.string.benchmark_stopping') :
            $r('app.string.benchmark_stop'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(styleOnAccent(this.settings.uiStyle))
        }
        .height(44)
        .layoutWeight(1)
        .backgroundColor($r('app.color.bad'))
        .borderRadius(styleControlRadius(this.settings.uiStyle))
        .enabled(!this.snapshot.stopping)
        .onClick(() => {
          this.stopBenchmark();
        })
      } else {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 7 }) {
            SymbolGlyph($r('sys.symbol.stopwatch'))
              .fontSize(18)
              .fontColor([styleOnAccent(this.settings.uiStyle)])
            Text(this.snapshot.starting ?
              $r('app.string.benchmark_starting') :
              $r('app.string.benchmark_start'))
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(styleOnAccent(this.settings.uiStyle))
          }
        }
        .height(44)
        .layoutWeight(1)
        .backgroundColor(styleAccent(this.settings.uiStyle, this.settings.accentColor))
        .borderRadius(styleControlRadius(this.settings.uiStyle))
        .enabled(this.canStart())
        .onClick(() => {
          this.startBenchmark();
        })
      }
    }
    .width('100%')
  }

  @Builder
  errorCard() {
    if (this.snapshot.errorKind.length > 0 || !this.snapshot.nativeReady) {
      Column({ space: 4 }) {
        Text(this.snapshot.errorKind.length > 0 ?
          this.errorLabel() : $r('app.string.benchmark_error_native'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.bad'))
          .width('100%')
        if (this.snapshot.errorDetail.length > 0) {
          Text(this.snapshot.errorDetail)
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
            .wordBreak(WordBreak.BREAK_ALL)
            .width('100%')
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor(styleCardBg(this.settings.uiStyle))
      .backdropBlur(styleBlur(this.settings.uiStyle))
      .borderRadius(styleChipRadius(this.settings.uiStyle))
      .borderWidth(styleCardBorderWidth(this.settings.uiStyle))
      .borderColor(styleCardBorder(this.settings.uiStyle))
      .shadow(styleShadow(this.settings.uiStyle))
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  cleanupWarning() {
    if (this.snapshot.cleanupWarning.length > 0) {
      Column({ space: 4 }) {
        Text($r('app.string.benchmark_cleanup_warning'))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.caution'))
          .width('100%')
        Text(this.snapshot.cleanupWarning)
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .wordBreak(WordBreak.BREAK_ALL)
          .width('100%')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor(styleWarnBg(this.settings.uiStyle))
      .borderRadius(styleChipRadius(this.settings.uiStyle))
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  cleanupPendingNotice() {
    if (this.snapshot.cleanupPending) {
      Text($r('app.string.benchmark_cleanup_pending_notice'))
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.caution'))
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .backgroundColor(styleWarnBg(this.settings.uiStyle))
        .borderRadius(styleChipRadius(this.settings.uiStyle))
    }
  }

  @Builder
  cacheWarning() {
    if ((this.snapshot.cacheFallback || !this.snapshot.directIo) &&
      this.snapshot.rows.length > 0) {
      Text($r('app.string.benchmark_cache_warning'))
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.caution'))
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .backgroundColor(styleWarnBg(this.settings.uiStyle))
        .borderRadius(styleChipRadius(this.settings.uiStyle))
    }
  }

  @Builder
  workerWarning() {
    if (this.snapshot.degraded) {
      Column({ space: 4 }) {
        Text($r('app.string.benchmark_worker_warning'))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.caution'))
          .width('100%')
        Text(this.snapshot.degradedEffectiveWorkers.toString() + ' / ' +
          this.snapshot.degradedRequestedWorkers.toString())
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor(styleWarnBg(this.settings.uiStyle))
      .borderRadius(styleChipRadius(this.settings.uiStyle))
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  trashNotice() {
    if (this.snapshot.trashCleanupUsed) {
      Text($r('app.string.benchmark_trash_notice'))
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.caution'))
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .backgroundColor(styleWarnBg(this.settings.uiStyle))
        .borderRadius(styleChipRadius(this.settings.uiStyle))
    }
  }

  @Builder
  progressCard() {
    if (this.snapshot.running || this.snapshot.starting) {
      Column({ space: 10 }) {
        Row() {
          Text(this.phaseLabel())
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          Blank()
          Text(this.progressValue().toFixed(0) + '%')
            .fontSize(13)
            .fontColor(styleAccent(this.settings.uiStyle, this.settings.accentColor))
        }
        .width('100%')

        if (this.snapshot.currentTestLabel.length > 0 &&
          (this.snapshot.phase === 'warmup' || this.snapshot.phase === 'run' ||
            this.snapshot.phase === 'interval')) {
          Row({ space: 8 }) {
            Text(this.snapshot.currentTestLabel)
              .fontSize(19)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1)
            Text(this.directionLabel())
              .fontSize(12)
              .fontColor(styleAccent(this.settings.uiStyle, this.settings.accentColor))
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .backgroundColor(styleAccentBg(this.settings.uiStyle, this.settings.accentColor))
              .borderRadius(8)
          }
          .width('100%')
        }

        if (this.snapshot.phase === 'run') {
          Row({ space: 4 }) {
            Text($r('app.string.benchmark_round'))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
            Text(this.snapshot.run.toString() + ' / ' +
              this.snapshot.testCount.toString())
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            if (this.phaseTimeText().length > 0) {
              Text('· ' + this.phaseTimeText())
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
          }
          .width('100%')
        } else if (this.snapshot.phase === 'warmup') {
          Row({ space: 4 }) {
            Text($r('app.string.benchmark_warmup_note'))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
            if (this.phaseTimeText().length > 0) {
              Text('· ' + this.phaseTimeText())
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
          }
          .width('100%')
        }

        Progress({
          value: this.progressValue(),
          total: 100,
          type: ProgressType.Linear
        })
          .width('100%')
          .height(6)
          .color(styleAccent(this.settings.uiStyle, this.settings.accentColor))
          .backgroundColor(styleChipBg(this.settings.uiStyle))

        Row() {
          Row({ space: 4 }) {
            Text($r('app.string.benchmark_completed_tests'))
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
            Text(this.snapshot.completedTests.toString() + ' / ' +
              this.snapshot.totalTests.toString())
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
          }
          Blank()
          if (this.snapshot.stopping) {
            Text($r('app.string.benchmark_stopping'))
              .fontSize(11)
              .fontColor($r('app.color.caution'))
          }
        }
        .width('100%')
      }
      .width('100%')
      .padding(Layout.cardPadding(this.breakpoint))
      .backgroundColor(styleCardBg(this.settings.uiStyle))
      .backdropBlur(styleBlur(this.settings.uiStyle))
      .borderRadius(styleCardRadius(this.settings.uiStyle))
      .borderWidth(styleCardBorderWidth(this.settings.uiStyle))
      .borderColor(styleCardBorder(this.settings.uiStyle))
      .shadow(styleShadow(this.settings.uiStyle))
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  finishedNotice() {
    if ((this.snapshot.state === 'completed' || this.snapshot.state === 'cancelled') &&
      this.snapshot.errorKind.length === 0 && !this.snapshot.starting &&
      !this.snapshot.cleanupPending && this.snapshot.cleanupWarning.length === 0) {
      Text(this.phaseLabel())
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.snapshot.state === 'completed' ?
          $r('app.color.good') : $r('app.color.text_secondary'))
        .width('100%')
        .padding({ left: 16, right: 16, top: 11, bottom: 11 })
        .backgroundColor(styleCardBg(this.settings.uiStyle))
        .backdropBlur(styleBlur(this.settings.uiStyle))
        .borderRadius(styleChipRadius(this.settings.uiStyle))
        .borderWidth(styleCardBorderWidth(this.settings.uiStyle))
        .borderColor(styleCardBorder(this.settings.uiStyle))
        .shadow(styleShadow(this.settings.uiStyle))
    }
  }

  @Builder
  directionBar(label: Resource, result: BenchmarkDirectionView,
    barColor: ResourceColor) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Circle()
          .width(7)
          .height(7)
          .fill(barColor)
        Text(label)
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
        Text('MB/s')
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
        Blank()
        Text(result.valid ? this.formatSpeed(result.megabytesPerSecond) : '---')
          .fontSize(21)
          .fontWeight(FontWeight.Bold)
          .fontFamily('monospace')
          .fontColor(result.valid ? barColor : $r('app.color.text_tertiary'))
          .maxLines(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // CDM-style horizontal magnitude bar. Length is relative to the peak
      // throughput of the current run, so read and write are comparable.
      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(12)
          .borderRadius(6)
          .backgroundColor(styleInsetBg(this.settings.uiStyle))
        if (result.valid) {
          Row()
            .width(this.barPercent(result.megabytesPerSecond, true))
            .height(12)
            .borderRadius(6)
            .backgroundColor(barColor)
        }
      }
      .width('100%')
      .height(12)
      .borderRadius(6)
      .clip(true)

      if (result.valid) {
        Row({ space: 10 }) {
          Text('IOPS ' + this.formatIops(result.iops))
            .fontSize(11)
            .fontFamily('monospace')
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
          Row({ space: 4 }) {
            Text($r('app.string.benchmark_latency'))
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
            Text(this.formatLatency(result.latencyUs) + ' µs')
              .fontSize(11)
              .fontFamily('monospace')
              .fontColor($r('app.color.text_secondary'))
          }
        }
        .width('100%')
      } else {
        Text($r('app.string.benchmark_no_value'))
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
      }
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  resultsCard() {
    Column({ space: 12 }) {
      Column({ space: 3 }) {
        this.cardTitle($r('app.string.benchmark_results'))
        if (this.snapshot.jobProfileName.length > 0) {
          Text(this.jobSummary())
            .fontSize(11)
            .lineHeight(16)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
        }
        if (this.snapshot.rows.length > 0) {
          Text($r('app.string.benchmark_results_hint'))
            .fontSize(11)
            .lineHeight(16)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      if (this.canExport()) {
        Row() {
          Blank()
          Button($r('app.string.export_report'))
            .type(ButtonType.Normal)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .height(36)
            .padding({ left: 14, right: 14 })
            .backgroundColor(styleChipBg(this.settings.uiStyle))
            .borderRadius(styleControlRadius(this.settings.uiStyle))
            .onClick((): void => {
              this.openExport();
            })
        }
        .width('100%')
      }

      if (this.snapshot.rows.length === 0) {
        Text($r('app.string.benchmark_no_results'))
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      } else {
        ForEach(this.snapshot.rows, (row: BenchmarkRowView, index: number) => {
          if (this.breakpoint === Breakpoint.Sm) {
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                Text(row.label)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                  .maxLines(1)
                Blank()
                Text(row.random ? $r('app.string.benchmark_random') :
                  $r('app.string.benchmark_sequential'))
                  .fontSize(10)
                  .fontColor($r('app.color.text_tertiary'))
              }
              .width('100%')

              Row({ space: 10 }) {
                this.directionBar($r('app.string.benchmark_direction_read'), row.read,
                  styleAccent(this.settings.uiStyle, this.settings.accentColor))
                this.directionBar($r('app.string.benchmark_direction_write'), row.write,
                  styleBenchmarkWrite(this.settings.uiStyle))
              }
              .width('100%')
            }
            .width('100%')
            .padding({ top: 10, bottom: 4 })
            Divider()
              .color($r('app.color.divider'))
          } else {
            Row({ space: 18 }) {
              Column({ space: 4 }) {
                Text(row.label)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontFamily('monospace')
                  .fontColor($r('app.color.text_primary'))
                  .maxLines(1)
                Text(row.random ? $r('app.string.benchmark_random') :
                  $r('app.string.benchmark_sequential'))
                  .fontSize(10)
                  .fontColor($r('app.color.text_tertiary'))
              }
              .width(140)
              .alignItems(HorizontalAlign.Start)

              this.directionBar($r('app.string.benchmark_direction_read'), row.read,
                styleAccent(this.settings.uiStyle, this.settings.accentColor))
              this.directionBar($r('app.string.benchmark_direction_write'), row.write,
                styleBenchmarkWrite(this.settings.uiStyle))
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .alignItems(VerticalAlign.Center)
            Divider()
              .color($r('app.color.divider'))
          }
        }, (row: BenchmarkRowView, index: number) =>
          row.label + index.toString() + '|' +
            row.read.valid.toString() + '|' + row.read.megabytesPerSecond.toString() +
            '|' + row.read.iops.toString() + '|' + row.read.latencyUs.toString() +
            '|' + row.write.valid.toString() + '|' + row.write.megabytesPerSecond.toString() +
            '|' + row.write.iops.toString() + '|' + row.write.latencyUs.toString())
      }
    }
    .width('100%')
    .padding(Layout.cardPadding(this.breakpoint))
    .backgroundColor(styleCardBg(this.settings.uiStyle))
    .backdropBlur(styleBlur(this.settings.uiStyle))
    .borderRadius(styleCardRadius(this.settings.uiStyle))
    .borderWidth(styleCardBorderWidth(this.settings.uiStyle))
    .borderColor(styleCardBorder(this.settings.uiStyle))
    .shadow(styleShadow(this.settings.uiStyle))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  attribution() {
    Text($r('app.string.benchmark_attribution'))
      .fontSize(11)
      .lineHeight(16)
      .fontColor($r('app.color.text_tertiary'))
      .width('100%')
  }

  build() {
    Stack() {
      Scroll() {
        Row() {
          Column({ space: Layout.pageGap(this.breakpoint) }) {
            this.safetyNotice()
            this.targetCard()
            this.hddNotice()
            this.settingsCard()
            this.noteCard()
            this.actionButtons()
            this.progressCard()
            this.finishedNotice()
            this.errorCard()
            this.cleanupPendingNotice()
            this.cleanupWarning()
            this.cacheWarning()
            this.workerWarning()
            this.trashNotice()
            this.resultsCard()
            this.attribution()
          }
          .width('100%')
          .constraintSize({ maxWidth: 960 })
          .padding({
            left: Layout.pagePadding(this.breakpoint),
            right: Layout.pagePadding(this.breakpoint),
            top: 12,
            bottom: 28
          })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)
      .backgroundColor(stylePageBg(this.settings.uiStyle))

      if (this.exportOpen) {
        ExportSheet({
          title: $r('app.string.export_benchmark_report'),
          subtitle: this.snapshot.jobProfileName + ' · ' +
            this.snapshot.jobSizeLabel + ' · ' + this.snapshot.jobTestCount.toString() + '×',
          styleName: this.settings.uiStyle,
          accentName: this.settings.accentColor,
          busy: this.exportBusy,
          status: this.exportStatus,
          failed: this.exportFailed,
          onClose: (): void => {
            if (!this.exportBusy) {
              this.exportOpen = false;
              this.exportStatus = '';
            }
          },
          onExport: (format: string, maskSerial: boolean): void => {
            this.runExport(format);
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

@Component
export struct BenchmarkPage {
  @StorageLink('diskinfoSettings') settings: AppSettings = new AppSettings();

  build() {
    NavDestination() {
      BenchmarkView()
    }
    .title($r('app.string.benchmark_title'), {
      barStyle: BarStyle.STANDARD,
      backgroundColor: styleSidebarBg(this.settings.uiStyle)
    })
    .onBackPressed(() => {
      if (BenchmarkService.get().isBusy()) {
        try {
          this.getUIContext().getPromptAction().showToast({
            message: $r('app.string.benchmark_leave_block'),
            duration: 2000
          });
        } catch (error) {
        }
        return true;
      }
      return false;
    })
    .backgroundColor(stylePageBg(this.settings.uiStyle))
  }
}
