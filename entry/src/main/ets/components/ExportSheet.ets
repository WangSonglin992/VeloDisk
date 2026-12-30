import { REPORT_FORMAT_PNG, REPORT_FORMAT_TXT } from '../service/ReportExporter';
import {
  styleAccent,
  styleAccentBg,
  styleBlur,
  styleCardBg,
  styleCardBorder,
  styleCardRadius,
  styleChipBg,
  styleControlRadius,
  styleOnAccent,
  styleShadow
} from '../service/UiStyle';

/**
 * Report export sheet shared by the health dashboard and the benchmark page.
 * The parent owns the async save state (busy/status/failed); this component
 * only picks a format and asks the platform save picker to run.
 */
@Component
export struct ExportSheet {
  @Prop title: Resource = $r('app.string.export_report');
  @Prop subtitle: string = '';
  @Prop styleName: string = 'classic';
  @Prop accentName: string = 'blue';
  @Prop busy: boolean = false;
  @Prop status: string = '';
  @Prop failed: boolean = false;
  @Prop hasSerial: boolean = false;
  @State format: string = REPORT_FORMAT_TXT;
  @State maskSerial: boolean = true;
  onClose: () => void = (): void => {
  };
  onExport: (format: string, maskSerial: boolean) => void =
    (format: string, maskSerial: boolean): void => {
  };

  private formatSelected(format: string): boolean {
    return this.format === format;
  }

  @Builder
  formatCard(format: string, title: Resource, description: Resource) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(styleAccent(this.styleName, this.accentName))
        Blank()
        if (this.formatSelected(format)) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(18)
            .fontColor([styleAccent(this.styleName, this.accentName)])
        }
      }
      .width('100%')
      Text(description)
        .fontSize(12)
        .lineHeight(17)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .layoutWeight(1)
    .padding(14)
    .borderRadius(14)
    .backgroundColor(this.formatSelected(format) ?
      styleAccentBg(this.styleName, this.accentName) : styleChipBg(this.styleName))
    .borderWidth(this.formatSelected(format) ? 2 : 1)
    .borderColor(this.formatSelected(format) ?
      styleAccent(this.styleName, this.accentName) : styleCardBorder(this.styleName))
    .opacity(this.busy ? 0.5 : 1)
    .onClick((): void => {
      if (!this.busy) {
        this.format = format;
      }
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick((): void => {
          if (!this.busy) {
            this.onClose();
          }
        })

      Column({ space: 14 }) {
        Row() {
          Text(this.title)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Blank()
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(18)
              .fontColor([$r('app.color.text_secondary')])
          }
          .width(36)
          .height(36)
          .backgroundColor(styleChipBg(this.styleName))
          .enabled(!this.busy)
          .onClick((): void => {
            this.onClose();
          })
        }
        .width('100%')

        Column({ space: 4 }) {
          Text(this.subtitle)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text($r('app.string.export_note'))
            .fontSize(12)
            .lineHeight(17)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Row({ space: 12 }) {
          this.formatCard(REPORT_FORMAT_TXT, $r('app.string.export_txt'),
            $r('app.string.export_txt_desc'))
          this.formatCard(REPORT_FORMAT_PNG, $r('app.string.export_png'),
            $r('app.string.export_png_desc'))
        }
        .width('100%')

        if (this.hasSerial) {
          Row({ space: 12 }) {
            Column({ space: 3 }) {
              Text($r('app.string.export_mask_serial'))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
              Text($r('app.string.export_mask_serial_hint'))
                .fontSize(11)
                .lineHeight(16)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.maskSerial })
              .selectedColor(styleAccent(this.styleName, this.accentName))
              .enabled(!this.busy)
              .onChange((isOn: boolean): void => {
                this.maskSerial = isOn;
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ left: 14, right: 12, top: 10, bottom: 10 })
          .backgroundColor(styleChipBg(this.styleName))
          .borderRadius(styleCardRadius(this.styleName))
        }

        if (this.status.length > 0) {
          Text(this.status)
            .fontSize(13)
            .lineHeight(18)
            .fontColor(this.failed ? $r('app.color.bad') : $r('app.color.good'))
            .width('100%')
            .maxLines(4)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }

        Row({ space: 10 }) {
          Button($r('app.string.export_cancel'))
            .type(ButtonType.Normal)
            .fontSize(14)
            .fontColor($r('app.color.text_primary'))
            .backgroundColor(styleChipBg(this.styleName))
            .borderRadius(styleControlRadius(this.styleName))
            .height(44)
            .layoutWeight(1)
            .enabled(!this.busy)
            .onClick((): void => {
              this.onClose();
            })
          Button(this.busy ? $r('app.string.export_generating') :
            $r('app.string.export_save'))
            .type(ButtonType.Normal)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(styleOnAccent(this.styleName))
            .backgroundColor(styleAccent(this.styleName, this.accentName))
            .borderRadius(styleControlRadius(this.styleName))
            .height(44)
            .layoutWeight(1.4)
            .enabled(!this.busy)
            .onClick((): void => {
              if (!this.busy) {
                this.onExport(this.format, this.maskSerial);
              }
            })
        }
        .width('100%')
        .margin({ top: 2 })
      }
      .width('100%')
      .constraintSize({ maxWidth: 640 })
      .padding({ left: 22, right: 22, top: 18, bottom: 22 })
      .backgroundColor(styleCardBg(this.styleName))
      .backdropBlur(styleBlur(this.styleName))
      .borderRadius({ topLeft: styleCardRadius(this.styleName),
        topRight: styleCardRadius(this.styleName) })
      .shadow(styleShadow(this.styleName))
      .onClick((): void => {
      })
    }
    .width('100%')
    .height('100%')
  }
}
