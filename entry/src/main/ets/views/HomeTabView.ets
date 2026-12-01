import { FeedKind } from '../model/WeiboModels';
import { feedViewModel } from '../viewmodel/FeedViewModel';
import { HomeFeedListView } from './HomeFeedListView';

/** 分类面板首次访问后常驻，保留各自的虚拟列表与原生滚动位置。 */
@ComponentV2
export struct HomeTabView {
  @Param navPathStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    feedViewModel.ensureLoaded();
  }

  build() {
    Stack() {
      if (feedViewModel.hot.visited) {
        HomeFeedListView({
          navPathStack: this.navPathStack,
          feedKind: FeedKind.HOT,
          timeline: feedViewModel.hot,
          active: feedViewModel.kind === FeedKind.HOT
        })
          .visibility(feedViewModel.kind === FeedKind.HOT ? Visibility.Visible : Visibility.Hidden)
      }
      if (feedViewModel.following.visited) {
        HomeFeedListView({
          navPathStack: this.navPathStack,
          feedKind: FeedKind.FOLLOWING,
          timeline: feedViewModel.following,
          active: feedViewModel.kind === FeedKind.FOLLOWING
        })
          .visibility(feedViewModel.kind === FeedKind.FOLLOWING ? Visibility.Visible : Visibility.Hidden)
      }
    }
    .width('100%').height('100%')
  }
}
