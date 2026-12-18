import { AppIconButton } from '../common/components/AppIconButton';
import { AppActionLabel } from '../common/components/AppActionLabel';
import { AppIconName } from '../common/constants/AppIconName';
import { AttachmentSwipeSession } from '../service/AttachmentSwipeSession';
import { ImageViewport } from '../service/ImageViewport';
import { AppTextRole, AppTextStyle } from '../common/styles/AppVisualStyles';

/** Local attachments retain ownership in ComposeViewModel; preview never downloads or deletes files itself. */
@ComponentV2
export struct ComposeAttachmentPreview {
  @Param previewUri: string = '';
  @Param imageIndex: number = 0;
  @Param imageCount: number = 0;
  @Event onNavigate: (direction: number) => void = (_direction: number): void => {};
  @Event onMove: (direction: number) => void = (_direction: number): void => {};
  @Event onRemove: () => void = (): void => {};
  @Local viewport: ImageViewport = new ImageViewport();
  @Local failed: boolean = false;
  private swipe: AttachmentSwipeSession = new AttachmentSwipeSession();
  private panBlocked: boolean = false;
  private pinching: boolean = false;
  @Monitor('previewUri')
  private sourceChanged(): void {
    this.cancelPan(); this.pinching = false; this.viewport.reset(); this.failed = false;
    this.viewport.sourceWidth = 0; this.viewport.sourceHeight = 0;
  }
  aboutToDisappear(): void { this.cancelPan(); this.pinching = false; }
  private cancelPan(): void { this.swipe.cancel(); this.panBlocked = true; }
  private touchChanged(event: TouchEvent): void {
    if (event.type === TouchType.Down && event.touches.length === 1) { this.panBlocked = false; }
    if (event.touches.length > 1 || event.type === TouchType.Cancel) { this.cancelPan(); }
  }
  private beginPan(): void {
    if (this.panBlocked || this.pinching) { return; }
    this.viewport.clamp(); this.viewport.begin();
    this.swipe.begin(this.viewport.viewportWidth, this.viewport.offsetX, this.viewport.horizontalLimit());
  }
  private updatePan(event: GestureEvent): void {
    if (this.panBlocked || this.pinching) { return; }
    if (this.viewport.scale > 1) { this.viewport.pan(event.offsetX, event.offsetY); this.viewport.clamp(); }
  }
  private endPan(event: GestureEvent): void {
    const direction: number = this.swipe.finish(event.offsetX, event.offsetY, this.imageIndex, this.imageCount);
    this.viewport.clamp();
    if (!this.panBlocked && !this.pinching && direction !== 0) {
      this.cancelPan(); this.viewport.reset(); this.onNavigate(direction);
    }
  }
  private zoom(): void {
    this.cancelPan();
    if (this.failed) { return; }
    if (this.viewport.scale > 1) { this.viewport.reset(); }
    else { this.viewport.begin(); this.viewport.zoom(2, this.viewport.viewportWidth / 2, this.viewport.viewportHeight / 2); this.viewport.clamp(); }
  }
  build() {
    Column({ space: $r('app.float.space_12') }) {
      Row({ space: $r('app.float.space_8') }) {
        if (this.imageCount > 1) {
          AppIconButton({ icon: AppIconName.PREVIEW_PREVIOUS, label: $r('app.string.compose_image_previous'),
            controlId: 'compose_preview_previous', disabled: this.imageIndex <= 0,
            onTap: (): void => this.onNavigate(-1) })
        }
        Text($r('app.string.compose_image_position_compact', this.imageIndex + 1, this.imageCount))
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY)).fontColor($r('app.color.hm_text_secondary'))
          .layoutWeight(1).textAlign(TextAlign.Center).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .accessibilityText($r('app.string.compose_image_position', this.imageIndex + 1, this.imageCount))
          .id('compose_preview_position')
        if (this.imageCount > 1) {
          AppIconButton({ icon: AppIconName.PREVIEW_NEXT, label: $r('app.string.compose_image_next'),
            controlId: 'compose_preview_next', disabled: this.imageIndex + 1 >= this.imageCount,
            onTap: (): void => this.onNavigate(1) })
        }
      }.width('100%').constraintSize({ minHeight: $r('app.float.icon_button_size') })
        // Symmetric space keeps the counter centered and clears the native sheet close control.
        .padding({ left: $r('app.float.icon_button_size'), right: $r('app.float.icon_button_size') })
      Stack() {
        Image(this.previewUri).width('100%').height('100%').objectFit(ImageFit.Contain)
          .scale({ x: this.viewport.scale, y: this.viewport.scale })
          .translate({ x: this.viewport.offsetX, y: this.viewport.offsetY })
          .onComplete((event) => {
            this.viewport.sourceWidth = event?.width ?? 0; this.viewport.sourceHeight = event?.height ?? 0;
          })
          .onError((): void => { this.failed = true; })
        if (this.failed) {
          Text($r('app.string.compose_image_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_text_primary'))
        }
      }.width('100%').layoutWeight(1).clip(true)
        .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => {
          this.cancelPan();
          this.viewport.viewportWidth = Number(current.width); this.viewport.viewportHeight = Number(current.height); this.viewport.clamp();
        })
        .gesture(TapGesture({ count: 2 }).onAction((): void => this.zoom()))
        .id('compose_preview_image_area')
        .onTouch((event: TouchEvent): void => this.touchChanged(event))
        .parallelGesture(PinchGesture().onActionStart((): void => {
          this.cancelPan(); this.pinching = true; this.viewport.begin();
        })
          .onActionUpdate((event: GestureEvent): void => {
            if (this.pinching) { this.viewport.zoom(event.scale, event.pinchCenterX, event.pinchCenterY); }
          })
          .onActionEnd((): void => { this.pinching = false; this.viewport.clamp(); })
          .onActionCancel((): void => { this.pinching = false; this.viewport.clamp(); }))
        .parallelGesture(PanGesture({ fingers: 1 }).onActionStart((): void => this.beginPan())
          .onActionUpdate((event: GestureEvent): void => this.updatePan(event))
          .onActionEnd((event: GestureEvent): void => this.endPan(event))
          .onActionCancel((): void => { this.cancelPan(); this.viewport.clamp(); }))
      Flex({ wrap: FlexWrap.Wrap, justifyContent: this.imageCount > 1 ? FlexAlign.SpaceBetween : FlexAlign.Center,
        alignItems: ItemAlign.Center }) {
        if (this.imageCount > 1) {
          Row({ space: $r('app.float.space_8') }) {
            Button() {
              AppActionLabel({ icon: AppIconName.ATTACHMENT_MOVE_BEFORE, label: $r('app.string.compose_image_move_left') })
            }.type(ButtonType.Normal).buttonStyle(ButtonStyleMode.TEXTUAL)
              .borderRadius($r('app.float.radius_control'))
              .padding($r('app.float.space_8')).constraintSize({ minHeight: $r('app.float.control_min_height') })
              .enabled(this.imageIndex > 0).accessibilityText($r('app.string.compose_image_move_before_accessibility', this.imageIndex + 1))
              .id('compose_preview_move_before').onClick((): void => this.onMove(-1))
            Button() {
              AppActionLabel({ icon: AppIconName.ATTACHMENT_MOVE_AFTER, label: $r('app.string.compose_image_move_right') })
            }.type(ButtonType.Normal).buttonStyle(ButtonStyleMode.TEXTUAL)
              .borderRadius($r('app.float.radius_control'))
              .padding($r('app.float.space_8')).constraintSize({ minHeight: $r('app.float.control_min_height') })
              .enabled(this.imageIndex + 1 < this.imageCount).accessibilityText($r('app.string.compose_image_move_after_accessibility', this.imageIndex + 1))
              .id('compose_preview_move_after').onClick((): void => this.onMove(1))
          }.margin({ top: $r('app.float.space_4'), bottom: $r('app.float.space_4') })
        }
        Row({ space: $r('app.float.space_12') }) {
          AppIconButton({ icon: this.viewport.scale > 1 ? AppIconName.PREVIEW_ZOOM_RESET : AppIconName.PREVIEW_ZOOM_IN,
            label: this.viewport.scale > 1 ? $r('app.string.compose_image_reset') : $r('app.string.compose_image_zoom'),
            controlId: 'compose_preview_zoom', disabled: this.failed, onTap: (): void => this.zoom() })
          AppIconButton({ icon: AppIconName.DELETE, label: $r('app.string.compose_image_remove', this.imageIndex + 1),
            controlId: 'compose_preview_remove', danger: true, onTap: (): void => this.onRemove() })
        }.margin({ top: $r('app.float.space_4'), bottom: $r('app.float.space_4') })
      }.width('100%')
    }.width('100%').height('100%').padding($r('app.float.content_card_padding')).backgroundColor($r('app.color.hm_compose_surface'))
  }
}
