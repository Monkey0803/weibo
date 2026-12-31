import { describe, it, expect } from '@ohos/hypium';
import { WeiboPicture } from '../../../main/ets/model/WeiboModels';
import { ImageQualityPolicy } from '../../../main/ets/service/ImageQualityPolicy';
import { ImageViewport } from '../../../main/ets/service/ImageViewport';
import { IMAGE_QUALITY_OPTIONS, IMAGE_CACHE_SIZE_OPTIONS } from '../../../main/ets/model/SettingsOptions';

export default function imageQualityPolicyTest(): void {
  describe('ImageQualityPolicy', (): void => {
    it('tile_decode_uses_bounded_pixel_buckets', 0, (): void => {
      expect(ImageQualityPolicy.tileSide(302, 270)).assertEqual(360);
      expect(ImageQualityPolicy.tileSide(360, 240)).assertEqual(360);
      expect(ImageQualityPolicy.tileSide(1200, 900)).assertEqual(720);
      expect(ImageQualityPolicy.tileSide(0, 0)).assertEqual(720);
    });
    it('preview_decode_side_uses_stable_buckets', 0, (): void => {
      expect(ImageQualityPolicy.previewSide(0)).assertEqual(720);
      expect(ImageQualityPolicy.previewSide(-1)).assertEqual(720);
      expect(ImageQualityPolicy.previewSide(480)).assertEqual(720);
      expect(ImageQualityPolicy.previewSide(720)).assertEqual(720);
      expect(ImageQualityPolicy.previewSide(721)).assertEqual(960);
      expect(ImageQualityPolicy.previewSide(1316)).assertEqual(1440);
      expect(ImageQualityPolicy.previewSide(1300)).assertEqual(ImageQualityPolicy.previewSide(1316));
      expect(ImageQualityPolicy.previewSide(Number.NaN)).assertEqual(720);
    });
    it('quality_modes_and_missing_variants_use_only_provided_urls', 0, (): void => {
      const picture = new WeiboPicture(); picture.thumbnailUrl = 'small'; picture.screenUrl = 'screen'; picture.originalUrl = 'original';
      expect(ImageQualityPolicy.preview(picture, 'balanced')).assertEqual('screen');
      expect(ImageQualityPolicy.preview(picture, 'economy')).assertEqual('small');
      expect(ImageQualityPolicy.preview(picture, 'quality')).assertEqual('original');
      picture.originalUrl = ''; picture.screenUrl = '';
      expect(ImageQualityPolicy.preview(picture, 'quality')).assertEqual('small');
      expect(ImageQualityPolicy.higher(picture, 'small')).assertEqual('');
      expect(IMAGE_QUALITY_OPTIONS.normalize('invalid')).assertEqual('balanced');
      expect(IMAGE_CACHE_SIZE_OPTIONS.normalize('invalid')).assertEqual('300');
    });
    it('viewport_zoom_keeps_touched_point_and_clamps_pan', 0, (): void => {
      const viewport = new ImageViewport(); viewport.viewportWidth = 400; viewport.viewportHeight = 800;
      viewport.sourceWidth = 800; viewport.sourceHeight = 800;
      viewport.begin(); viewport.zoom(2, 300, 400);
      expect(viewport.offsetX).assertEqual(-100); expect(viewport.scale).assertEqual(2);
      viewport.begin(); viewport.pan(9999, 9999); viewport.clamp();
      expect(viewport.offsetX).assertEqual(200); expect(viewport.offsetY).assertEqual(0);
      viewport.reset(); expect(viewport.offsetX).assertEqual(0); expect(viewport.scale).assertEqual(1);
    });
    it('long_image_and_animated_indicators_require_reliable_information', 0, (): void => {
      const picture = new WeiboPicture(); expect(ImageQualityPolicy.isLong(picture)).assertFalse();
      picture.pixelWidth = 100; picture.pixelHeight = 400;
      expect(ImageQualityPolicy.isLong(picture)).assertTrue();
      picture.screenUrl = 'https://example.com/static.webp'; expect(ImageQualityPolicy.isAnimated(picture)).assertFalse();
      picture.format = 'gif'; expect(ImageQualityPolicy.isAnimated(picture)).assertTrue();
    });
  });
}
