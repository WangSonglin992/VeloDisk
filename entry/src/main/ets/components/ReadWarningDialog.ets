import {
  styleAccent,
  styleAccentBg,
  styleControlRadius,
  styleInsetBg
} from '../service/UiStyle';

/**
 * Confirmation shown before VeloDisk claims the USB interface for a SMART read.
 * The warning is intentionally split into three numbered points and a separate
 * note so the connection side effects and the backup requirement stay readable.
 */
@CustomDialog
export struct ReadWarningDialog {
  controller?: CustomDialogController;
  uiStyle: string = 'classic';
  accentName: string = 'velo';
  maxBodyHeight: number = 420;
  onCancel: () => void = () => {
  };
  onConfirm: () => void = () => {
  };

  @Builder
  warningPoint(step: string, title: Resource, body: Resource, critical: boolean) {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Text(step)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(critical ? $r('app.color.bad') : $r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
          .width(22)
          .height(22)
          .backgroundColor(critical ? '#1FD93025' : $r('app.color.chip_bg'))
          .borderRadius(7)
        Text(title)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(critical ? $r('app.color.bad') : $r('app.color.text_primary'))
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(body)
        .fontSize(13)
        .lineHeight(20)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
        .padding({ left: 32, right: 2 })
    }
    .width('100%')
    .padding(critical ? 12 : 0)
    .backgroundColor(critical ? '#14D93025' : Color.Transparent)
    .borderRadius(12)
  }

  build() {
    Column({ space: 16 }) {
      Row({ space: 14 }) {
        Stack({ alignContent: Alignment.Center }) {
          Circle()
            .width(42)
            .height(42)
            .fill('#1FD93025')
          Text('!')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.bad'))
        }
        .width(42)
        .height(42)

        Column({ space: 4 }) {
          Text($r('app.string.read_warning_title'))
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Text($r('app.string.read_warning_intro'))
            .fontSize(12.5)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 7 }) {
            Row({ space: 7 }) {
              SymbolGlyph($r('sys.symbol.info_circle'))
                .fontSize(16)
                .fontColor([styleAccent(this.uiStyle, this.accentName)])
              Text($r('app.string.read_warning_reason_title'))
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text() {
              Span($r('app.string.read_warning_reason_body'))
              Span($r('app.string.read_warning_reason_emphasis'))
                .fontWeight(FontWeight.Bold)
                .fontColor(styleAccent(this.uiStyle, this.accentName))
            }
            .fontSize(12.5)
            .lineHeight(19)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
          }
          .width('100%')
          .padding(12)
          .backgroundColor(styleAccentBg(this.uiStyle, this.accentName))
          .borderRadius(12)

          Column({ space: 14 }) {
            this.warningPoint('1', $r('app.string.read_warning_point1_title'),
              $r('app.string.read_warning_point1_body'), false)
            this.warningPoint('2', $r('app.string.read_warning_point2_title'),
              $r('app.string.read_warning_point2_body'), false)
            this.warningPoint('3', $r('app.string.read_warning_point3_title'),
              $r('app.string.read_warning_point3_body'), true)
          }
          .width('100%')

          Column({ space: 6 }) {
            Row({ space: 7 }) {
              SymbolGlyph($r('sys.symbol.info_circle'))
                .fontSize(15)
                .fontColor([$r('app.color.text_tertiary')])
              Text($r('app.string.read_warning_note_title'))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary'))
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text($r('app.string.read_warning_note_body'))
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
          }
          .width('100%')
          .padding(12)
          .backgroundColor(styleInsetBg(this.uiStyle))
          .borderRadius(12)
        }
        .width('100%')
      }
      .width('100%')
      .height(this.maxBodyHeight)
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)

      Row({ space: 12 }) {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text($r('app.string.read_warning_cancel'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
        }
        .layoutWeight(1)
        .height(46)
        .backgroundColor(styleInsetBg(this.uiStyle))
        .borderRadius(styleControlRadius(this.uiStyle))
        .hoverEffect(HoverEffect.Highlight)
        .accessibilityText($r('app.string.read_warning_cancel'))
        .onClick(() => {
          this.onCancel();
        })

        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text($r('app.string.read_warning_confirm'))
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
        }
        .layoutWeight(1)
        .height(46)
        .backgroundColor('#D93025')
        .borderRadius(styleControlRadius(this.uiStyle))
        .hoverEffect(HoverEffect.Highlight)
        .accessibilityText($r('app.string.read_warning_confirm'))
        .onClick(() => {
          this.onConfirm();
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 22, right: 22, top: 22, bottom: 18 })
  }
}
