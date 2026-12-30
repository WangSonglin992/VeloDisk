import { bundleManager } from '@kit.AbilityKit';
import native from 'libdiskinfo.so';
import { Breakpoint, Layout } from '../service/Responsive';
import { AppSettings } from '../service/SettingsService';
import {
  styleBlur,
  styleCardBg,
  styleCardBorder,
  styleCardBorderWidth,
  styleCardRadius,
  styleInsetBg,
  stylePageBg,
  styleShadow,
  styleSidebarBg
} from '../service/UiStyle';
import { UsbReadScope } from '../service/UsbReadScope';

@Component
export struct DiagnosticsView {
  @StorageLink('diskinfoMessages') messages: string[] = [];
  @StorageLink('diskinfoBreakpoint') breakpoint: number = Breakpoint.Lg;
  @StorageLink('diskinfoSettings') settings: AppSettings = new AppSettings();
  @State usbDiagnostics: string[] = [];

  aboutToAppear(): void {
    void this.loadUsbDiagnostics();
  }

  private async loadUsbDiagnostics(): Promise<void> {
    try {
      this.usbDiagnostics = await UsbReadScope.diagnostics();
    } catch (error) {
      this.usbDiagnostics = ['USB diagnostics error'];
    }
  }

  private appVersion(): string {
    try {
      return bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName;
    } catch (error) {
      return '---';
    }
  }

  private nativeVersion(): string {
    try {
      if (typeof native.version === 'function') {
        return native.version();
      }
    } catch (error) {
    }
    return '---';
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        Column({ space: 8 }) {
          Text($r('app.string.brand_name'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Row() {
            Text($r('app.string.about_version'))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
            Text(this.appVersion())
              .fontSize(12)
              .fontColor($r('app.color.text_primary'))
              .fontFamily(this.settings.uiStyle === 'nocturne' ? 'monospace' : 'sans-serif')
          }
          .width('100%')
          Row() {
            Text('SMART engine')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
            Text(this.nativeVersion())
              .fontSize(12)
              .fontColor($r('app.color.text_primary'))
              .fontFamily(this.settings.uiStyle === 'nocturne' ? 'monospace' : 'sans-serif')
          }
          .width('100%')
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

        Column({ space: 8 }) {
          Text($r('app.string.diag_channels'))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')

          if (this.messages.length === 0) {
            Text('---')
              .fontSize(12)
              .fontColor($r('app.color.text_tertiary'))
          }
          ForEach(this.messages, (message: string, index: number) => {
            Text(message)
              .fontSize(11)
              .fontFamily('monospace')
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
          }, (message: string, index: number) => index.toString() + message)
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

        Column({ space: 8 }) {
          Text($r('app.string.diag_usb_scope'))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          if (this.usbDiagnostics.length === 0) {
            Text('---')
              .fontSize(12)
              .fontColor($r('app.color.text_tertiary'))
          }
          ForEach(this.usbDiagnostics, (line: string, index: number) => {
            Text(line)
              .fontSize(10)
              .lineHeight(15)
              .fontFamily('monospace')
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
              .wordBreak(WordBreak.BREAK_ALL)
          }, (line: string, index: number) => index.toString() + line)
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
      .width('100%')
      .padding({
        left: Layout.pagePadding(this.breakpoint),
        right: Layout.pagePadding(this.breakpoint),
        top: 16,
        bottom: 32
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .backgroundColor(stylePageBg(this.settings.uiStyle))
  }
}

@Component
export struct DiagnosticsPage {
  @StorageLink('diskinfoSettings') settings: AppSettings = new AppSettings();

  build() {
    NavDestination() {
      DiagnosticsView()
    }
    .title($r('app.string.diag_title'), {
      barStyle: BarStyle.STANDARD,
      backgroundColor: styleSidebarBg(this.settings.uiStyle)
    })
    .backgroundColor(stylePageBg(this.settings.uiStyle))
  }
}
