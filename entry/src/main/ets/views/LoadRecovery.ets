import { ApiFailureKind } from '../model/WeiboModels';
import { FailurePresentation } from '../service/FailurePresentation';
import { RouterConstants } from '../common/constants/RouterConstants';
import { AppTextRole, AppTextStyle } from '../common/styles/AppVisualStyles';
import { ThemeColorController } from '../service/ThemeColorController';

@ComponentV2
export struct LoadRecovery {
  @Require @Param navPathStack: NavPathStack;
  @Param kind: ApiFailureKind = ApiFailureKind.NONE;
  @Param fallback: Resource = $r('app.string.error_api_unavailable');
  @Param disabled: boolean = false;
  @Event retry: () => void = () => {};

  build() {
    Column() {
      Text(FailurePresentation.read(this.kind, this.fallback))
        .attributeModifier(new AppTextStyle(AppTextRole.BODY))
        .textAlign(TextAlign.Center).fontColor($r('app.color.hm_text_secondary'))
      Button(FailurePresentation.loginKind(this.kind) ? $r('app.string.action_login') : $r('app.string.action_retry'))
        .buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(ThemeColorController.brand())
        .fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
        .constraintSize({ minHeight: $r('app.float.control_min_height') }).enabled(!this.disabled)
        .onClick((): void => {
          if (FailurePresentation.loginKind(this.kind)) {
            this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
          } else { this.retry(); }
        })
    }.width('100%')
  }
}
