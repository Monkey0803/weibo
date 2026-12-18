/*
 * ScrollerRegistry.ets — 页面滚动控制器注册表。
 *
 * 「内容穿透标题栏的动态模糊」需要把各页的滚动控制器交给 HdsNavigation.bindToScrollable()。
 * Scroller 是原生控制器对象，不适合跨组件用 @Param 传递（V2 的 @Param 类型不接受它），
 * 因此做成模块级单例：页面绑定、各页取用同一份实例。
 */

import { FeedKind } from '../model/WeiboModels';

export class ScrollerRegistry {
  /** 首页列表示例滚动控制器。 */
  readonly home: Scroller = new Scroller();
  readonly homeFollowing: Scroller = new Scroller();

  homeFor(kind: FeedKind): Scroller {
    return kind === FeedKind.FOLLOWING ? this.homeFollowing : this.home;
  }
  readonly search: Scroller = new Scroller();
  readonly profile: Scroller = new Scroller();
  /** 设置页滚动控制器。 */
  readonly settings: Scroller = new Scroller();
  readonly settingsAppearance: Scroller = new Scroller();
  readonly settingsPrivacy: Scroller = new Scroller();
  readonly hotSearch: Scroller = new Scroller();
  readonly socialList: Scroller = new Scroller();
  readonly favorites: Scroller = new Scroller();
  readonly repostList: Scroller = new Scroller();
  readonly entitySearch: Scroller = new Scroller();
  readonly notifications: Scroller = new Scroller();
  readonly directMessages: Scroller = new Scroller();
  readonly directMessageThread: Scroller = new Scroller();
  readonly detail: Scroller = new Scroller();
  readonly profilePage: Scroller = new Scroller();
}

/** 全局唯一实例。 */
export const scrollers: ScrollerRegistry = new ScrollerRegistry();
