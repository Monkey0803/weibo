import { appSettings } from '../../model/AppSettings';
import { MaterialController } from '../../service/MaterialController';

@Builder
function emptyAppSheetContent() {
}

/** 原生半模态宿主；放在页面根 Stack 中，不能放进可回收列表。 */
@ComponentV2
export struct AppSheet {
  @Param visible: boolean = false;
  @Param initialSize: SheetSize = SheetSize.LARGE;
  @Param showClose: boolean = true;
  @Param dragBar: boolean = true;
  @Param glassSurface: boolean = false;
  @BuilderParam content: () => void = emptyAppSheetContent;
  @Event onDismiss: () => void = (): void => {};
  @Event onClosing: () => void = (): void => {};

  @Builder
  private sheetContent() {
    Stack() {
      this.content()
    }
    .width('100%')
    .height('100%')
  }

  private options(): SheetOptions {
    const options: SheetOptions = {
      height: this.initialSize,
      detents: this.initialSize === SheetSize.LARGE ?
        [SheetSize.LARGE, SheetSize.MEDIUM, $r('app.float.sheet_compact_height')] :
        [SheetSize.MEDIUM, SheetSize.LARGE, $r('app.float.sheet_compact_height')],
      preferType: SheetType.BOTTOM,
      dragBar: this.dragBar,
      showClose: this.showClose,
      keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
      onWillDisappear: (): void => this.onClosing(),
      onDisappear: (): void => this.onDismiss()
    };
    return MaterialController.sheetOptions(options, appSettings.immersiveOn, this.glassSurface);
  }

  build() {
    Stack()
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.None)
      .bindSheet(this.visible, this.sheetContent(), this.options())
  }
}
