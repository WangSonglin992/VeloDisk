import { UsbReadGroup } from '../service/UsbReadGrouping';
import {
  styleAccent,
  styleControlRadius,
  styleInsetBg
} from '../service/UiStyle';

/**
 * Selects USB model groups for the next SMART read. Groups are the smallest
 * safely identifiable unit because the public APIs expose no diskId -> USB
 * bus/device mapping. Unselected groups remain mounted and are never scanned.
 */
@CustomDialog
export struct ReadScopeDialog {
  controller?: CustomDialogController;
  uiStyle: string = 'classic';
  accentName: string = 'velo';
  maxBodyHeight: number = 420;
  groups: UsbReadGroup[] = [];
  initialSelected: string[] = [];
  onCancel: () => void = () => {
  };
  onConfirm: (keys: string[]) => void = () => {
  };
  @State selectedKeys: string[] = [];

  aboutToAppear(): void {
    this.selectedKeys = this.initialSelected.slice();
  }

  private isSelected(key: string): boolean {
    return this.selectedKeys.indexOf(key) >= 0;
  }

  private setSelected(key: string, selected: boolean): void {
    const index = this.selectedKeys.indexOf(key);
    if (selected && index < 0) {
      this.selectedKeys = this.selectedKeys.concat([key]);
    } else if (!selected && index >= 0) {
      const next = this.selectedKeys.slice();
      next.splice(index, 1);
      this.selectedKeys = next;
    }
  }

  build() {
    Column({ space: 16 }) {
      Column({ space: 6 }) {
        Text($r('app.string.read_scope_title'))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        Text($r('app.string.read_scope_intro'))
          .fontSize(12.5)
          .lineHeight(19)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Scroll() {
        Column({ space: 10 }) {
          if (this.groups.length === 0) {
            Text($r('app.string.read_scope_empty'))
              .fontSize(13)
              .lineHeight(20)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
              .padding({ left: 14, right: 14, top: 16, bottom: 16 })
              .backgroundColor(styleInsetBg(this.uiStyle))
              .borderRadius(12)
          } else {
            ForEach(this.groups, (group: UsbReadGroup) => {
              Row({ space: 10 }) {
                Checkbox({ name: group.key, group: 'veloReadScope' })
                  .select(this.isSelected(group.key))
                  .selectedColor(styleAccent(this.uiStyle, this.accentName))
                  .width(24)
                  .height(24)
                  .onChange((selected: boolean): void => {
                    this.setSelected(group.key, selected);
                  })
                Column({ space: 4 }) {
                  Text(group.label)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                    .width('100%')
                    .maxLines(2)
                  Text(group.ready ? $r('app.string.read_scope_status_ready') :
                    $r('app.string.read_scope_status_eject'))
                    .fontSize(12)
                    .lineHeight(17)
                    .fontColor(group.ready ?
                      styleAccent(this.uiStyle, this.accentName) :
                      $r('app.color.caution'))
                    .width('100%')
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 12, bottom: 12 })
              .backgroundColor(styleInsetBg(this.uiStyle))
              .borderRadius(12)
              .alignItems(VerticalAlign.Center)
            }, (group: UsbReadGroup) => group.key)
          }

          Text($r('app.string.read_scope_same_model_note'))
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .padding({ left: 4, right: 4 })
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
          Text($r('app.string.read_scope_next'))
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
        }
        .layoutWeight(1)
        .height(46)
        .enabled(this.selectedKeys.length > 0)
        .backgroundColor(styleAccent(this.uiStyle, this.accentName))
        .borderRadius(styleControlRadius(this.uiStyle))
        .hoverEffect(HoverEffect.Highlight)
        .accessibilityText($r('app.string.read_scope_next'))
        .onClick(() => {
          if (this.selectedKeys.length > 0) {
            this.onConfirm(this.selectedKeys.slice());
          }
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 22, right: 22, top: 22, bottom: 18 })
  }
}
