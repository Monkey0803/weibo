import { describe, it, expect } from '@ohos/hypium';
import { PostDateFormatter, PostDateKind } from '../../../main/ets/service/PostDateFormatter';

export default function postDateFormatterTest() {
  describe('PostDateFormatter', () => {
    it('formats_recent_and_old_dates', 0, () => {
      const now: number = Date.parse('2026-11-26T12:00:00+08:00');
      expect(PostDateFormatter.friendly('Thu Nov 26 11:55:00 +0800 2026', now).kind)
        .assertEqual(PostDateKind.MINUTES_AGO);
      expect(PostDateFormatter.friendly('Thu Nov 26 11:55:00 +0800 2026', now).first).assertEqual(5);
      expect(PostDateFormatter.friendly('Wed Nov 25 08:00:00 +0800 2026', now).kind)
        .assertEqual(PostDateKind.YESTERDAY);
      expect(PostDateFormatter.friendly('Mon Jul 07 14:10:43 +0800 2025', now).kind)
        .assertEqual(PostDateKind.YEAR_MONTH_DAY);
    });

    it('keeps_unparseable_source_text', 0, () => {
      expect(PostDateFormatter.friendly('unknown date', 0).kind).assertEqual(PostDateKind.RAW);
      expect(PostDateFormatter.friendly('unknown date', 0).raw).assertEqual('unknown date');
    });

    it('pads_full_date_time_fields', 0, () => {
      const display = PostDateFormatter.full('Wed Nov 25 02:03:00 +0800 2026');
      expect(display.kind).assertEqual(PostDateKind.FULL);
      expect(PostDateFormatter.twoDigits(display.fourth)).assertEqual('02');
      expect(PostDateFormatter.twoDigits(display.fifth)).assertEqual('03');
    });

    it('exposes_the_same_timestamp_used_by_display_formatting', 0, () => {
      const timestamp: number | undefined =
        PostDateFormatter.timestamp('Wed Nov 25 02:03:00 +0800 2026');
      expect(timestamp).assertEqual(Date.parse('2026-11-25T02:03:00+08:00'));
      expect(PostDateFormatter.timestamp('unknown date')).assertUndefined();
    });
  });
}
