import { InfoEntry } from '../model/ViewModels';
import {
  styleBlur,
  styleCardBg,
  styleCardBorder,
  styleCardBorderWidth,
  styleCardRadius,
  styleShadow
} from '../service/UiStyle';

@Component
export struct DeviceInfoGrid {
  @Prop entries: InfoEntry[];
  @Prop uiStyle: string = 'classic';
  @Prop serialRevealed: boolean = false;
  onToggleSerial: () => void = (): void => {
  };

  @Builder
  cell(entry: InfoEntry) {
    Column({ space: 4 }) {
      Text(entry.label)
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .maxLines(1)
      if (entry.revealable) {
        Row({ space: 4 }) {
          Text(entry.value.length > 0 ? entry.value : '---')
            .fontSize(13)
            .fontColor($r('app.color.text_primary'))
            .fontFamily(this.uiStyle === 'nocturne' ? 'monospace' : 'sans-serif')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph(this.serialRevealed ?
              $r('sys.symbol.eye_slash') : $r('sys.symbol.eye'))
              .fontSize(16)
              .fontColor([$r('app.color.text_secondary')])
          }
          .width(30)
          .height(30)
          .padding(0)
          .backgroundColor(Color.Transparent)
          .accessibilityText(this.serialRevealed ?
            $r('app.string.a11y_hide_serial') : $r('app.string.a11y_show_serial'))
          .onClick((): void => {
            this.onToggleSerial();
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      } else {
        Text(entry.value.length > 0 ? entry.value : '---')
          .fontSize(13)
          .fontColor($r('app.color.text_primary'))
          .fontFamily(this.uiStyle === 'nocturne' ? 'monospace' : 'sans-serif')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .alignItems(HorizontalAlign.Start)
    .layoutWeight(1)
  }

  build() {
    Column({ space: 14 }) {
      Text($r('app.string.info_title'))
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')

      Column({ space: 14 }) {
        ForEach(this.entries, (entry: InfoEntry, index: number) => {
          if (index % 2 === 0) {
            Row({ space: 18 }) {
              this.cell(entry)
              if (index + 1 < this.entries.length) {
                this.cell(this.entries[index + 1])
              } else {
                Blank()
                  .layoutWeight(1)
              }
            }
            .width('100%')
          }
        }, (entry: InfoEntry, index: number) =>
          entry.label + index.toString() + ':' + entry.value)
      }
      .width('100%')
    }
    .width('100%')
    .padding(18)
    .backgroundColor(styleCardBg(this.uiStyle))
    .backdropBlur(styleBlur(this.uiStyle))
    .borderRadius(styleCardRadius(this.uiStyle))
    .borderWidth(styleCardBorderWidth(this.uiStyle))
    .borderColor(styleCardBorder(this.uiStyle))
    .shadow(styleShadow(this.uiStyle))
    .alignItems(HorizontalAlign.Start)
  }
}
