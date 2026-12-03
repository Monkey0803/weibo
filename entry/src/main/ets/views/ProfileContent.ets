import { WeiboWriteOperation, WriteVerificationSnapshot } from '../service/WriteOperationGuard';
import { presentUnknownWrite } from '../service/WriteVerificationPresenter';
import { AppCardStyle, AppCardRole } from '../common/styles/AppVisualStyles';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { LoadState, Result, SocialListKind, SocialListRouteParam } from '../model/WeiboModels';
import { ProfileViewModel } from '../viewmodel/ProfileViewModel';
import { ProfileMenuButton } from './ProfileMenuButton';
import { RouterConstants } from '../common/constants/RouterConstants';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { FailurePresentation } from '../service/FailurePresentation';
import { notificationService } from '../service/NotificationService';
import { ThemeColorController } from '../service/ThemeColorController';
import { appSettings } from '../model/AppSettings';
import { SocialCountFormatter } from '../service/SocialCountFormatter';
import { SocialRichText } from '../common/components/SocialRichText';

@ComponentV2
export struct ProfileContent {
  @Param viewModel: ProfileViewModel = new ProfileViewModel();
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param showHeader: boolean = true;
  @Local detailsExpanded: boolean = false;

  private openSocial(kind: SocialListKind): void {
    const title: ResourceStr = kind === SocialListKind.FOLLOWING ?
      $r('app.string.following_title') : $r('app.string.followers_title');
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_SOCIAL_LIST,
      new SocialListRouteParam(this.viewModel.user.id, kind, title)));
  }

  private async toggleFollow(): Promise<void> {
    const result: Result<boolean> = await this.viewModel.toggleFollow();
    if (presentUnknownWrite(this.getUIContext(), result, (): boolean => true,
      (operation: WeiboWriteOperation, snapshot: WriteVerificationSnapshot): void => this.viewModel.syncVerified(operation.target, snapshot))) {
      return;
    }
    if (!result.success) {
      FailurePresentation.show(this.getUIContext(), result, (): void => {
        this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
      });
    }
  }

  @Builder
  profileStat(count: number, label: ResourceStr, kind: number) {
    Column({ space: $r('app.float.space_4') }) {
      Text(SocialCountFormatter.format(count, appSettings.languageMode))
        .width('100%')
        .textAlign(TextAlign.Center)
        .attributeModifier(new AppTextStyle(AppTextRole.TITLE))
        .minFontSize($r('app.float.type_metadata_size'))
        .maxFontSize($r('app.float.type_title_size'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.hm_text_primary'))
      Text(label)
        .width('100%')
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
        .fontColor($r('app.color.hm_text_secondary'))
    }
    .layoutWeight(1)
    .constraintSize({ minHeight: $r('app.float.control_min_height') })
    .padding({ top: $r('app.float.space_4'), bottom: $r('app.float.space_4') })
    .alignItems(HorizontalAlign.Center)
    .accessibilityText(kind === SocialListKind.FOLLOWING ? $r('app.string.profile_following', count) :
      kind === SocialListKind.FOLLOWERS ? $r('app.string.profile_followers', count) :
        $r('app.string.profile_posts', count))
    .onClick(() => {
      if (kind === SocialListKind.FOLLOWING || kind === SocialListKind.FOLLOWERS) {
        this.openSocial(kind);
      }
    })
  }

  @Builder
  profileStats() {
    Row({ space: $r('app.float.icon_text_gap') }) {
      this.profileStat(this.viewModel.user.followingCount, $r('app.string.profile_following_label'),
        SocialListKind.FOLLOWING)
      this.profileStat(this.viewModel.user.followersCount, $r('app.string.profile_followers_label'),
        SocialListKind.FOLLOWERS)
      this.profileStat(this.viewModel.user.statusesCount, $r('app.string.profile_posts_label'), -1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  detailRow(label: ResourceStr, value: string) {
    Row({ space: $r('app.float.space_12') }) {
      Text(label)
        .width($r('app.float.profile_detail_label_width'))
        .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor($r('app.color.hm_text_secondary'))
      Text(value)
        .layoutWeight(1)
        .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor($r('app.color.hm_text_primary'))
        .textAlign(TextAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  profileDetails() {
    if (this.viewModel.user.verifiedReason.trim().length > 0) {
      Text(this.viewModel.user.verifiedReason)
        .width('100%')
        .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor(ThemeColorController.brand())
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ left: $r('app.float.space_12'), right: $r('app.float.space_12'),
          top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
        .backgroundColor(ThemeColorController.soft())
        .borderRadius($r('app.float.radius_media'))
    }
    if (this.viewModel.user.ipLocation.trim().length > 0 || this.hasProfileDetails()) {
      Row({ space: $r('app.float.space_8') }) {
        if (this.viewModel.user.ipLocation.trim().length > 0) {
          Text(this.viewModel.user.ipLocation)
            .layoutWeight(1)
            .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontColor($r('app.color.hm_text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        } else {
          Blank()
        }
        if (this.hasProfileDetails()) {
          Button(this.detailsExpanded ? $r('app.string.profile_details_collapse') :
            $r('app.string.profile_details_expand')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize($r('app.float.type_secondary_size'))
            .fontColor(ThemeColorController.brand())
            .constraintSize({ minHeight: $r('app.float.control_min_height') })
            .flexShrink(1)
            .onClick((): void => {
              this.detailsExpanded = !this.detailsExpanded;
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    if (this.detailsExpanded && this.hasProfileDetails()) {
      Column({ space: $r('app.float.space_12') }) {
        if (this.viewModel.user.location.trim().length > 0) {
          this.detailRow($r('app.string.profile_location_label'), this.viewModel.user.location)
        }
        if (this.viewModel.user.birthday.trim().length > 0) {
          this.detailRow($r('app.string.profile_birthday_label'), this.viewModel.user.birthday)
        }
        if (this.viewModel.user.joinedAt.trim().length > 0) {
          this.detailRow($r('app.string.profile_joined_label'), this.viewModel.user.joinedAt)
        }
      }
      .width('100%')
    }
  }

  private hasProfileDetails(): boolean {
    return this.viewModel.user.location.trim().length > 0 || this.viewModel.user.birthday.trim().length > 0 ||
      this.viewModel.user.joinedAt.trim().length > 0;
  }

  @Builder
  profileActions() {
    Row({ space: $r('app.float.space_8') }) {
      if (authViewModel.loggedIn && this.viewModel.user.id !== authViewModel.userId) {
        Button(this.viewModel.user.following ? $r('app.string.profile_followed') :
          $r('app.string.action_follow')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
          .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
            top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
          .layoutWeight(1)
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
          .fontColor(this.viewModel.user.following ? ThemeColorController.brand() : $r('sys.color.white'))
          .backgroundColor(this.viewModel.user.following ? ThemeColorController.soft() :
            ThemeColorController.brand())
          .accessibilityText(this.viewModel.user.following ? $r('app.string.action_unfollow') :
            $r('app.string.action_follow'))
          .enabled(!this.viewModel.followPending)
          .onClick((): void => { this.toggleFollow(); })
      } else {
        Blank()
      }
      ProfileMenuButton({ user: this.viewModel.user })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  profileHeader() {
    Column({ space: $r('app.float.space_12') }) {
      if (this.viewModel.user.description.trim().length > 0) {
        SocialRichText({
          text: this.viewModel.user.description,
          entities: this.viewModel.user.descriptionEntities,
          fontSize: $r('app.float.type_secondary_size'),
          lineHeight: $r('app.float.type_secondary_line_height'),
          fontColor: $r('app.color.hm_text_secondary'),
          maxLines: 2,
          brandColor: ThemeColorController.brand(),
          navPathStack: this.navPathStack
        })
      }
      this.profileStats()
      this.profileDetails()
      this.profileActions()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .attributeModifier(new AppCardStyle(AppCardRole.CONTENT))
    .backgroundColor($r('app.color.hm_card_background'))
    .borderRadius($r('app.float.radius_content_card'))
  }

  build() {
    Column({ space: $r('app.float.space_12') }) {
      if (this.viewModel.profileState === LoadState.LOADING && this.viewModel.posts.length === 0) {
        LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
      }
      if (this.viewModel.profileState === LoadState.ERROR) {
        if (this.viewModel.errorMessage.length > 0) {
          Text(this.viewModel.errorMessage).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_error'))
        } else {
          Text($r('app.string.error_api_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_error'))
        }
        Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
          .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
            top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .onClick(() => this.viewModel.retry())
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
      } else if (this.showHeader && this.viewModel.profileState === LoadState.READY) {
        this.profileHeader()
      }
      if (this.viewModel.postsState === LoadState.EMPTY) {
        Text($r('app.string.empty_profile_posts')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_text_secondary'))
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding($r('app.float.space_20'))
      } else if (this.viewModel.postsState === LoadState.ERROR) {
        Text(this.viewModel.postsErrorMessage.length > 0
          ? this.viewModel.postsErrorMessage : $r('app.string.error_api_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_error'))
        Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
          .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
            top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .onClick(() => this.viewModel.retry())
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
      }
    }.width('100%')
  }
}
