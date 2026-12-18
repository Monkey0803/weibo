import { WeiboUser, UserRouteParam } from '../model/WeiboModels';
import { RouterConstants } from '../common/constants/RouterConstants';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { SocialRichText } from '../common/components/SocialRichText';
import { ThemeColorController } from '../service/ThemeColorController';
import { socialEntityInteractionGuard } from '../service/SocialEntityInteractionGuard';
@ComponentV2
export struct SocialUserRow {
  @Param user: WeiboUser = new WeiboUser();
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param selectionMode: boolean = false;
  @Param inheritMaterial: boolean = false;
  @Event onSelect: () => void = (): void => {};
  private openUser(): void {
    if (this.selectionMode) { this.onSelect(); return; }
    if (!socialEntityInteractionGuard.blocked()) {
      this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_PROFILE, new UserRouteParam(this.user.id, this.user.name)));
    }
  }
  build() {
    Row({ space: $r('app.float.space_12') }) {
      Image(this.user.avatarUrl)
        .alt($r('app.media.social_avatar_placeholder'))
        .width($r('app.float.avatar_list_size')).height($r('app.float.avatar_list_size'))
        .borderRadius('50%').objectFit(ImageFit.Cover)
        .flexShrink(0)
      Column({ space: $r('app.float.space_4') }) {
        Text(this.user.name)
          .attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontWeight(FontWeight.Medium).fontColor(this.inheritMaterial ? $r('sys.color.font_primary') : $r('app.color.hm_text_primary'))
          .width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.user.description.length > 0 && !this.selectionMode) {
          SocialRichText({
            text: this.user.description,
            entities: this.user.descriptionEntities,
            fontSize: $r('app.float.type_secondary_size'),
          lineHeight: $r('app.float.type_secondary_line_height'),
            fontColor: $r('app.color.hm_text_secondary'),
            maxLines: 2,
            brandColor: ThemeColorController.brand(),
            navPathStack: this.navPathStack,
            onPlainTap: () => this.openUser()
          })
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }
    .alignItems(this.user.description.length > 0 ? VerticalAlign.Top : VerticalAlign.Center)
    .width('100%').padding($r('app.float.list_card_padding'))
    .backgroundColor(this.inheritMaterial ? Color.Transparent : $r('app.color.hm_card_glass')).borderRadius($r('app.float.radius_list_card'))
    .margin({ bottom: $r('app.float.space_8') })
    .constraintSize({ minHeight: $r('app.float.row_social_min_height') })
    .stateStyles({
      normal: { .backgroundColor(this.inheritMaterial ? Color.Transparent : $r('app.color.hm_card_glass')) },
      pressed: { .backgroundColor($r('app.color.hm_social_card_pressed')) }
    })
    .onClick(() => this.openUser())
  }
}
