import { describe, expect, it } from '@ohos/hypium';
import { PostDateFormatter } from '../../../main/ets/service/PostDateFormatter';

function expectDateResource(actual: ResourceStr, expected: Resource): void {
  expect(typeof actual === 'string').assertFalse();
  if (typeof actual === 'string') { return; }
  expect(actual.id).assertEqual(expected.id);
  expect(JSON.stringify(actual.params)).assertEqual(JSON.stringify(expected.params));
}

export default function socialDateTextTest(): void {
  describe('SocialDateText', (): void => {
    it('uses_shared_localized_minutes_for_post_and_comment_timestamps', 0, (): void => {
      const now: number = new Date(2026, 11, 3, 12).getTime();
      const raw: string = new Date(now - 5 * 60000).toString();
      expectDateResource(PostDateFormatter.text(raw, false, now), $r('app.string.post_date_minutes_ago', 5));
      expectDateResource(PostDateFormatter.text(new Date(now - 5 * 60000).toISOString(), false, now),
        $r('app.string.post_date_minutes_ago', 5));
    });
    it('keeps_just_now_and_hours_semantics', 0, (): void => {
      const now: number = new Date(2026, 11, 3, 12).getTime();
      expectDateResource(PostDateFormatter.text(new Date(now - 30000).toISOString(), false, now),
        $r('app.string.post_date_just_now'));
      expectDateResource(PostDateFormatter.text(new Date(now - 3 * 3600000).toISOString(), false, now),
        $r('app.string.post_date_hours_ago', 3));
    });
    it('uses_yesterday_and_calendar_dates_like_the_home_feed', 0, (): void => {
      const now: number = new Date(2026, 11, 3, 12).getTime();
      expectDateResource(PostDateFormatter.text(new Date(2026, 11, 2, 8).toISOString(), false, now),
        $r('app.string.post_date_yesterday'));
      expectDateResource(PostDateFormatter.text(new Date(2026, 10, 26, 8).toISOString(), false, now),
        $r('app.string.post_date_month_day', 11, 26));
      expectDateResource(PostDateFormatter.text(new Date(2025, 10, 26, 8).toISOString(), false, now),
        $r('app.string.post_date_year_month_day', 2025, 11, 26));
    });
    it('retains_full_timestamp_for_expanded_posts', 0, (): void => {
      expectDateResource(PostDateFormatter.text(new Date(2026, 11, 3, 2, 3).toISOString(), true),
        $r('app.string.post_date_full', 2026, 12, 3, '02', '03'));
    });
    it('preserves_unparseable_or_already_friendly_server_text', 0, (): void => {
      expect(PostDateFormatter.text('刚刚')).assertEqual('刚刚');
      expect(PostDateFormatter.text('unknown date')).assertEqual('unknown date');
      expect(PostDateFormatter.text('')).assertEqual('');
    });
  });
}
