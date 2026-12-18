@Entry
@ComponentV2
struct ReadingWidget {
  private open(destination: string): void {
    postCardAction(this, {
      action: 'router',
      bundleName: 'com.example.weibo',
      abilityName: 'EntryAbility',
      params: { 'weilanShortcut': destination }
    });
  }

  @Builder
  private shortcut(label: Resource, destination: string) {
    Text(label)
      .fontSize($r('app.float.type_body_size'))
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.hm_text_primary'))
      .textAlign(TextAlign.Center)
      .width('100%').layoutWeight(1)
      .backgroundColor($r('app.color.hm_card_background'))
      .borderRadius($r('app.float.radius_control'))
      .onClick((): void => this.open(destination))
  }

  build() {
    Column({ space: $r('app.float.space_8') }) {
      this.shortcut($r('app.string.hot_search_title'), 'trends')
      this.shortcut($r('app.string.reading_title'), 'reading')
    }.width('100%').height('100%').padding($r('app.float.space_12'))
    .backgroundColor($r('app.color.start_window_background'))
  }
}
