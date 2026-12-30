import { DiskListItem } from '../model/ViewModels';
import {
  styleAccent,
  styleAccentBg,
  styleBlur,
  styleChipBg,
  styleNavRadius,
  styleSidebarBg
} from '../service/UiStyle';

/**
 * VeloDisk navigation rail. The rail is intentionally icon-first and has no
 * inline drive list; device selection lives on the Overview and Devices pages.
 */
@Component
export struct DiskSidebar {
  @Prop items: DiskListItem[];
  @Prop selectedNode: string;
  @Prop homeSelected: boolean;
  @Prop disksSelected: boolean;
  @Prop benchmarkSelected: boolean = false;
  @Prop scanning: boolean;
  @Prop lastScan: string;
  @Prop warningCount: number;
  @Prop accentName: string = 'velo';
  @Prop uiStyle: string = 'classic';
  onSelect: (node: string) => void = () => {
  };
  onOpenHome: () => void = () => {
  };
  onOpenDisks: () => void = () => {
  };
  onOpenAbout: () => void = () => {
  };
  onOpenBenchmark: () => void = () => {
  };

  @Styles
  pressedRow() {
    .backgroundColor(styleChipBg(this.uiStyle))
  }

  private brandRadius(): number {
    return this.uiStyle === 'crystal' ? 14 : (this.uiStyle === 'nocturne' ? 8 : 11);
  }

  build() {
    Column() {
      Column({ space: 4 }) {
        Image($r('app.media.startIcon'))
          .width(44)
          .height(44)
          .borderRadius(this.brandRadius())
          .clip(true)
        Text($r('app.string.brand_name'))
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
      }
      .width('100%')
      .padding({ top: 18, bottom: 16 })
      .alignItems(HorizontalAlign.Center)

      Column({ space: 6 }) {
        Column({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.house'))
            .fontSize(22)
            .fontColor([this.homeSelected ? styleAccent(this.uiStyle, this.accentName) :
              $r('app.color.text_secondary')])
          Text($r('app.string.home'))
            .fontSize(10)
            .fontWeight(this.homeSelected ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.homeSelected ?
              styleAccent(this.uiStyle, this.accentName) : $r('app.color.text_secondary'))
            .maxLines(1)
        }
        .width('100%')
        .height(58)
        .justifyContent(FlexAlign.Center)
        .borderRadius(styleNavRadius(this.uiStyle))
        .backgroundColor(this.homeSelected ?
          styleAccentBg(this.uiStyle, this.accentName) : Color.Transparent)
        .stateStyles({ pressed: this.pressedRow })
        .hoverEffect(HoverEffect.Highlight)
        .focusable(true)
        .accessibilityGroup(true)
        .accessibilityText($r('app.string.home'))
        .onClick((): void => {
          this.onOpenHome();
        })

        Column({ space: 4 }) {
          Stack({ alignContent: Alignment.TopEnd }) {
            SymbolGlyph($r('sys.symbol.externaldrive'))
              .fontSize(22)
              .fontColor([this.disksSelected ? styleAccent(this.uiStyle, this.accentName) :
                $r('app.color.text_secondary')])
            if (this.scanning) {
              LoadingProgress()
                .width(12)
                .height(12)
                .color(styleAccent(this.uiStyle, this.accentName))
                .margin({ top: -2, right: -5 })
            } else if (this.warningCount > 0) {
              Circle()
                .width(7)
                .height(7)
                .fill($r('app.color.caution'))
                .margin({ top: -1, right: -4 })
            }
          }
          .width(22)
          .height(22)
          Text($r('app.string.disks'))
            .fontSize(10)
            .fontWeight(this.disksSelected ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.disksSelected ?
              styleAccent(this.uiStyle, this.accentName) : $r('app.color.text_secondary'))
            .maxLines(1)
        }
        .width('100%')
        .height(58)
        .justifyContent(FlexAlign.Center)
        .borderRadius(styleNavRadius(this.uiStyle))
        .backgroundColor(this.disksSelected ?
          styleAccentBg(this.uiStyle, this.accentName) : Color.Transparent)
        .stateStyles({ pressed: this.pressedRow })
        .hoverEffect(HoverEffect.Highlight)
        .focusable(true)
        .accessibilityGroup(true)
        .accessibilityText($r('app.string.disks'))
        .onClick((): void => {
          this.onOpenDisks();
        })

        Column({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.stopwatch'))
            .fontSize(22)
            .fontColor([this.benchmarkSelected ? styleAccent(this.uiStyle, this.accentName) :
              $r('app.color.text_secondary')])
          Text($r('app.string.benchmark_entry'))
            .fontSize(10)
            .fontWeight(this.benchmarkSelected ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.benchmarkSelected ?
              styleAccent(this.uiStyle, this.accentName) : $r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .height(58)
        .justifyContent(FlexAlign.Center)
        .borderRadius(styleNavRadius(this.uiStyle))
        .backgroundColor(this.benchmarkSelected ?
          styleAccentBg(this.uiStyle, this.accentName) : Color.Transparent)
        .stateStyles({ pressed: this.pressedRow })
        .hoverEffect(HoverEffect.Highlight)
        .focusable(true)
        .accessibilityGroup(true)
        .accessibilityText($r('app.string.benchmark_entry'))
        .onClick((): void => {
          this.onOpenBenchmark();
        })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)

      Blank()

      Column({ space: 4 }) {
        SymbolGlyph($r('sys.symbol.info_circle'))
          .fontSize(22)
          .fontColor([$r('app.color.text_secondary')])
        Text($r('app.string.about'))
          .fontSize(10)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
      }
      .width('100%')
      .height(58)
      .justifyContent(FlexAlign.Center)
      .borderRadius(styleNavRadius(this.uiStyle))
      .stateStyles({ pressed: this.pressedRow })
      .hoverEffect(HoverEffect.Highlight)
      .focusable(true)
      .accessibilityGroup(true)
      .accessibilityText($r('app.string.about'))
      .onClick((): void => {
        this.onOpenAbout();
      })
      .margin({ bottom: 12 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 6, right: 6 })
    .backgroundColor(styleSidebarBg(this.uiStyle))
    .backdropBlur(styleBlur(this.uiStyle))
  }
}
