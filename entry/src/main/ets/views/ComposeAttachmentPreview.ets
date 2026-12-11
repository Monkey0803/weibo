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
  @Monitor('previewUri')
  private sourceChanged(): void { this.viewport.reset(); this.failed = false; }
  private zoom(): void {
    if (this.viewport.scale > 1) { this.viewport.reset(); }
    else { this.viewport.begin(); this.viewport.zoom(2, this.viewport.viewportWidth / 2, this.viewport.viewportHeight / 2); this.viewport.clamp(); }
  }
  build() {
    Column({ space: $r('app.float.space_12') }) {
      Text($r('app.string.compose_image_position', this.imageIndex + 1, this.imageCount))
        .attributeModifier(new AppTextStyle(AppTextRole.SECTION)).fontColor($r('app.color.hm_text_primary'))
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
          this.viewport.viewportWidth = Number(current.width); this.viewport.viewportHeight = Number(current.height); this.viewport.clamp();
        })
        .gesture(TapGesture({ count: 2 }).onAction((): void => this.zoom()))
        .parallelGesture(PinchGesture().onActionStart((): void => this.viewport.begin())
          .onActionUpdate((event: GestureEvent): void => this.viewport.zoom(event.scale, event.pinchCenterX, event.pinchCenterY))
          .onActionEnd((): void => this.viewport.clamp()).onActionCancel((): void => this.viewport.clamp()))
        .parallelGesture(PanGesture().onActionStart((): void => this.viewport.begin())
          .onActionUpdate((event: GestureEvent): void => { if (this.viewport.scale > 1) { this.viewport.pan(event.offsetX, event.offsetY); } })
          .onActionEnd((): void => this.viewport.clamp()).onActionCancel((): void => this.viewport.clamp()))
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
        Button($r('app.string.compose_image_previous')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .constraintSize({ minHeight: $r('app.float.control_min_height') }).enabled(this.imageIndex > 0)
          .onClick((): void => this.onNavigate(-1))
        Button($r('app.string.compose_image_next')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .constraintSize({ minHeight: $r('app.float.control_min_height') }).enabled(this.imageIndex + 1 < this.imageCount)
          .onClick((): void => this.onNavigate(1))
        Button(this.viewport.scale > 1 ? $r('app.string.compose_image_reset') : $r('app.string.compose_image_zoom'))
          .fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .constraintSize({ minHeight: $r('app.float.control_min_height') }).onClick((): void => this.zoom())
      }.width('100%')
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
        Button($r('app.string.compose_image_move_left')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .constraintSize({ minHeight: $r('app.float.control_min_height') }).enabled(this.imageIndex > 0)
          .onClick((): void => this.onMove(-1))
        Button($r('app.string.compose_image_move_right')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .constraintSize({ minHeight: $r('app.float.control_min_height') }).enabled(this.imageIndex + 1 < this.imageCount)
          .onClick((): void => this.onMove(1))
        Button($r('app.string.compose_image_remove', this.imageIndex + 1)).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .constraintSize({ minHeight: $r('app.float.control_min_height') }).onClick((): void => this.onRemove())
      }.width('100%')
    }.width('100%').height('100%').padding($r('app.float.content_card_padding')).backgroundColor($r('app.color.hm_compose_surface'))
  }
}
