import { SmartRow } from '../model/ViewModels';
import {
  styleBlur,
  styleCardBg,
  styleCardBorder,
  styleCardBorderWidth,
  styleCardRadius,
  styleChipBg,
  styleInsetBg,
  styleShadow
} from '../service/UiStyle';

@Component
export struct SmartTable {
  @Prop rows: SmartRow[];
  @Prop showAta: boolean = true;
  @Prop uiStyle: string = 'classic';

  @Builder
  headerCell(label: Resource, width: number) {
    Text(label)
      .fontSize(11)
      .fontColor($r('app.color.text_tertiary'))
      .width(width)
      .textAlign(TextAlign.End)
  }

  build() {
    Column() {
      Text($r('app.string.smart_title'))
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
        .padding({ bottom: 10 })

      if (!this.showAta) {
        Text($r('app.string.smart_nvme_hint'))
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .padding({ bottom: 8 })
      }

      Scroll() {
        Column() {
          Row() {
            Text($r('app.string.col_id'))
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .width(44)
            Text($r('app.string.col_name'))
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .layoutWeight(3)
            if (this.showAta) {
              this.headerCell($r('app.string.col_current'), 68)
              this.headerCell($r('app.string.col_worst'), 68)
              this.headerCell($r('app.string.col_threshold'), 68)
            }
            this.headerCell($r('app.string.col_raw'), 132)
          }
          .width('100%')
          .height(28)
          .borderRadius(8)
          .backgroundColor(this.uiStyle === 'classic' ? Color.Transparent : styleChipBg(this.uiStyle))
          .padding({ left: 6, right: 6 })

          Divider()
            .color($r('app.color.divider'))

          ForEach(this.rows, (row: SmartRow) => {
            Row() {
              Text(row.id)
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
                .width(44)
              Text(row.name)
                .fontSize(12)
                .fontColor($r('app.color.text_primary'))
                .layoutWeight(3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (this.showAta) {
                Text(row.current)
                  .fontSize(12)
                  .fontColor(row.warn ? $r('app.color.bad') : $r('app.color.text_primary'))
                  .fontFamily(this.uiStyle === 'nocturne' ? 'monospace' : 'sans-serif')
                  .width(68)
                  .textAlign(TextAlign.End)
                Text(row.worst)
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
                  .width(68)
                  .textAlign(TextAlign.End)
                Text(row.threshold)
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
                  .width(68)
                  .textAlign(TextAlign.End)
              }
              Text(row.raw)
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
                .fontFamily(this.uiStyle === 'nocturne' ? 'monospace' : 'sans-serif')
                .width(132)
                .textAlign(TextAlign.End)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .height(32)

            Divider()
              .color($r('app.color.divider'))
          }, (row: SmartRow) => row.id + row.name + row.current + '/' +
            row.worst + '/' + row.threshold + '/' + row.raw + '/' + row.warn.toString())
        }
        .width('100%')
        .constraintSize({ minWidth: 500 })
      }
      .width('100%')
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Auto)

      Text($r('app.string.smart_usb_warning'))
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .width('100%')
        .padding({ top: 10 })
        .lineHeight(16)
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
