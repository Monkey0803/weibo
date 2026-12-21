import { describe, expect, it } from '@ohos/hypium';
import { ColorMetrics, window } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { EmotionEditorDocument, EmotionEditorRun } from '../../../main/ets/service/EmotionEditorDocument';
import { EmotionEditorStyledText } from '../../../main/ets/service/EmotionEditorStyledText';

function editorStyled(document: EmotionEditorDocument, pixels: Map<string, image.PixelMap>,
  color: ResourceColor = $r('app.color.hm_text_primary')): MutableStyledString {
  return EmotionEditorStyledText.encode(document, $r('app.float.type_body_size'), $r('app.float.type_body_line_height'),
    color, pixels);
}

function editorFontColor(content: StyledString, offset: number): string {
  try {
    const style: StyledStringValue | undefined = content.getStyles(offset, 1, StyledStringKey.FONT)[0]?.styledValue;
    return style instanceof TextStyle && style.fontColor !== undefined ?
      editorColorChannels(ColorMetrics.resourceColor(style.fontColor)) : '';
  } catch (error) {
    console.error('EmotionEditorStyledText.test.editorFontColor failed');
    throw error as Error;
  }
}

function editorColorChannels(color: ColorMetrics): string {
  return `${color.red},${color.green},${color.blue},${color.alpha}`;
}

export default function emotionEditorStyledTextTest(): void {
  describe('EmotionEditorStyledText', (): void => {
    it('preserves_markers_while_patching_native_image_units_and_surrogate_pairs', 0, async (): Promise<void> => {
      const map: image.PixelMap = await image.createPixelMap(new ArrayBuffer(16),
        { size: { width: 2, height: 2 }, pixelFormat: image.PixelMapFormat.RGBA_8888 });
      try {
        const pixels: Map<string, image.PixelMap> = new Map<string, image.PixelMap>();
        pixels.set('test-image', map);
        const doc: EmotionEditorDocument = new EmotionEditorDocument([
          new EmotionEditorRun('😀前'), new EmotionEditorRun('[浪]', 'test-image'), new EmotionEditorRun('后')
        ]);
        const styled: MutableStyledString = editorStyled(doc, pixels);
        expect(styled.length).assertEqual(5);
        expect(EmotionEditorStyledText.decode(styled).text).assertEqual('😀前[浪]后');
        const target: MutableStyledString = editorStyled(new EmotionEditorDocument([
          new EmotionEditorRun('😁前'), new EmotionEditorRun('[千古玦尘]', 'test-image'), new EmotionEditorRun('\n后')
        ]), pixels);
        expect(EmotionEditorStyledText.patch(styled, target)).assertTrue();
        expect(EmotionEditorStyledText.patch(styled, target)).assertFalse();
        expect(EmotionEditorStyledText.decode(styled).text).assertEqual('😁前[千古玦尘]\n后');
        expect(EmotionEditorStyledText.decode(styled).toText(4)).assertEqual(9);
        EmotionEditorStyledText.patch(styled, new StyledString(''));
        expect(styled.length).assertEqual(0);
      } finally { await map.release(); }
    });
    it('keeps_plain_marker_when_image_is_unavailable', 0, (): void => {
      const styled: MutableStyledString = editorStyled(new EmotionEditorDocument([
        new EmotionEditorRun('[浪]', 'missing')
      ]), new Map<string, image.PixelMap>());
      expect(styled.length).assertEqual(3);
      expect(EmotionEditorStyledText.decode(styled).text).assertEqual('[浪]');
    });
    it('refreshes_existing_font_color_without_replacing_image_marks', 0, async (): Promise<void> => {
      const map: image.PixelMap = await image.createPixelMap(new ArrayBuffer(16),
        { size: { width: 2, height: 2 }, pixelFormat: image.PixelMapFormat.RGBA_8888 });
      try {
        const ability = await abilityDelegatorRegistry.getAbilityDelegator().getCurrentTopAbility();
        const mainWindow: window.Window = await window.getLastWindow(ability.context);
        // The test compiler qualifies app resource IDs as entry_test. Resolve the actual theme by name.
        const primary: number = ability.context.resourceManager.getColorByNameSync('hm_text_primary');
        const secondary: number = ability.context.resourceManager.getColorByNameSync('hm_text_secondary');
        expect(primary === secondary).assertFalse();
        mainWindow.getUIContext().runScopedTask((): void => {
          const pixels: Map<string, image.PixelMap> = new Map<string, image.PixelMap>();
          pixels.set('test-image', map);
          const doc: EmotionEditorDocument = new EmotionEditorDocument([
            new EmotionEditorRun('前'), new EmotionEditorRun('[浪]', 'test-image'), new EmotionEditorRun('后')
          ]);
          const oldColor: string = editorColorChannels(ColorMetrics.numeric(primary));
          const newColor: string = editorColorChannels(ColorMetrics.numeric(secondary));
          const styled: MutableStyledString = editorStyled(doc, pixels, primary);
          const target: MutableStyledString = editorStyled(doc, pixels, secondary);
          expect(oldColor === newColor).assertFalse();
          expect(editorFontColor(styled, 0)).assertEqual(oldColor);
          expect(editorFontColor(target, 0)).assertEqual(newColor);
          expect(EmotionEditorStyledText.patch(styled, target)).assertFalse();
          expect(EmotionEditorStyledText.patch(styled, target, true)).assertTrue();
          expect(editorFontColor(styled, 0)).assertEqual(newColor);
          expect(editorFontColor(styled, 2)).assertEqual(newColor);
          expect(styled.getStyles(0, styled.length, StyledStringKey.LINE_HEIGHT).length > 0).assertTrue();
          expect(styled.getStyles(1, 1, StyledStringKey.IMAGE).length).assertEqual(1);
          expect(EmotionEditorStyledText.decode(styled).text).assertEqual('前[浪]后');
        });
      } finally { await map.release(); }
    });
    it('does_not_treat_adjacent_typed_text_as_image_metadata', 0, async (): Promise<void> => {
      const map: image.PixelMap = await image.createPixelMap(new ArrayBuffer(16),
        { size: { width: 2, height: 2 }, pixelFormat: image.PixelMapFormat.RGBA_8888 });
      try {
        const pixels: Map<string, image.PixelMap> = new Map<string, image.PixelMap>(); pixels.set('test-image', map);
        const styled: MutableStyledString = editorStyled(new EmotionEditorDocument([new EmotionEditorRun('[浪]', 'test-image')]), pixels);
        styled.insertString(0, '前'); styled.insertString(styled.length, '后');
        expect(EmotionEditorStyledText.decode(styled).text).assertEqual('前[浪]后');
        const selected: StyledString = styled.subStyledString(1, 1);
        expect(EmotionEditorStyledText.decode(selected).text).assertEqual('[浪]');
        styled.removeString(1, 1);
        expect(EmotionEditorStyledText.decode(styled).text).assertEqual('前后');
      } finally { await map.release(); }
    });
    it('patches_plain_text_insertions_and_deletions_without_losing_newlines', 0, (): void => {
      const styled: MutableStyledString = new MutableStyledString('甲\n乙');
      EmotionEditorStyledText.patch(styled, new StyledString('甲中\n乙'));
      expect(styled.getString()).assertEqual('甲中\n乙');
      EmotionEditorStyledText.patch(styled, new StyledString('甲\n乙'));
      expect(styled.getString()).assertEqual('甲\n乙');
    });
  });
}
