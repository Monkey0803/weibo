import { LengthMetrics } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { EmotionEditorDocument, EmotionEditorRun } from './EmotionEditorDocument';

export class EmotionEditorMarker extends UserDataSpan {
  readonly marker: string;
  readonly imageUrl: string;
  constructor(marker: string, imageUrl: string) { super(); this.marker = marker; this.imageUrl = imageUrl; }
}

/** Metadata travels with an image through native selection, deletion and undo. */
export class EmotionEditorStyledText {
  static decode(content: StyledString): EmotionEditorDocument {
    if (content.length === 0) { return new EmotionEditorDocument([]); }
    const markers: SpanStyle[] = content.getStyles(0, content.length, StyledStringKey.IMAGE)
      .sort((left: SpanStyle, right: SpanStyle): number => left.start - right.start);
    const runs: EmotionEditorRun[] = [];
    const raw: string = content.getString();
    let cursor: number = 0;
    for (const style of markers) {
      const metadata: StyledStringValue | undefined = content.getStyles(style.start, 1, StyledStringKey.USER_DATA)
        .find((entry: SpanStyle): boolean => entry.styledValue instanceof EmotionEditorMarker)?.styledValue;
      // Require the corresponding image too: typed text must not inherit adjacent marker metadata.
      if (!(metadata instanceof EmotionEditorMarker) || style.start < cursor ||
        content.getStyles(style.start, 1, StyledStringKey.IMAGE).length === 0) { continue; }
      if (style.start > cursor) { runs.push(new EmotionEditorRun(raw.substring(cursor, style.start))); }
      runs.push(new EmotionEditorRun(metadata.marker, metadata.imageUrl));
      cursor = style.start + 1;
    }
    if (cursor < raw.length) { runs.push(new EmotionEditorRun(raw.substring(cursor))); }
    return new EmotionEditorDocument(runs);
  }

  static encode(document: EmotionEditorDocument, fontSize: Resource, lineHeight: Resource,
    fontColor: ResourceColor, pixels: Map<string, image.PixelMap>): MutableStyledString {
    const result: MutableStyledString = new MutableStyledString('');
    for (const run of document.runs) {
      const map: image.PixelMap | undefined = pixels.get(run.imageUrl);
      if (run.imageUrl.length > 0 && map !== undefined) {
        const attachment: ImageAttachment = new ImageAttachment({ value: map,
          size: { width: fontSize, height: fontSize }, verticalAlign: ImageSpanAlignment.CENTER, objectFit: ImageFit.Contain });
        const span: MutableStyledString = new MutableStyledString(attachment);
        span.setStyle({ start: 0, length: 1, styledKey: StyledStringKey.USER_DATA,
          styledValue: new EmotionEditorMarker(run.text, run.imageUrl) });
        result.appendStyledString(span);
      } else { result.appendStyledString(new StyledString(run.text)); }
    }
    if (result.length > 0) {
      result.setStyle({ start: 0, length: result.length, styledKey: StyledStringKey.FONT,
        styledValue: new TextStyle({ fontSize: LengthMetrics.resource(fontSize), fontColor: fontColor }) });
      result.setStyle({ start: 0, length: result.length, styledKey: StyledStringKey.LINE_HEIGHT,
        styledValue: new LineHeightStyle(LengthMetrics.resource(lineHeight)) });
    }
    return result;
  }

  /** Update only the changed span range. Never reset the controller for each keystroke. */
  static patch(current: MutableStyledString, target: StyledString, refreshFont: boolean = false): boolean {
    const contentChanged: boolean = EmotionEditorStyledText.patchContent(current, target);
    if (!refreshFont || target.length === 0) { return contentChanged; }
    const fonts: SpanStyle[] = target.getStyles(0, target.length, StyledStringKey.FONT);
    for (const font of fonts) { current.setStyle(font); }
    return contentChanged || fonts.length > 0;
  }

  private static patchContent(current: MutableStyledString, target: StyledString): boolean {
    const before: string[] = EmotionEditorStyledText.units(current);
    const after: string[] = EmotionEditorStyledText.units(target);
    let start: number = 0;
    while (start < before.length && start < after.length && before[start] === after[start]) { start++; }
    if (start === before.length && start === after.length) { return false; }
    // A UTF-16 pair is replaced together, even when its high surrogate is identical.
    if (start > 0 && /[\uD800-\uDBFF]/.test(before[start - 1] ?? '') && /[\uDC00-\uDFFF]/.test(before[start] ?? '')) { start--; }
    let oldEnd: number = before.length;
    let newEnd: number = after.length;
    while (oldEnd > start && newEnd > start && before[oldEnd - 1] === after[newEnd - 1]) { oldEnd--; newEnd--; }
    if (oldEnd < before.length && oldEnd > start && /[\uD800-\uDBFF]/.test(before[oldEnd - 1]) && /[\uDC00-\uDFFF]/.test(before[oldEnd])) {
      oldEnd++; newEnd++;
    }
    if (newEnd === start) { current.removeString(start, oldEnd - start); }
    else if (oldEnd === start) { current.insertStyledString(start, target.subStyledString(start, newEnd - start)); }
    else { current.replaceStyledString(start, oldEnd - start, target.subStyledString(start, newEnd - start)); }
    return true;
  }

  private static units(content: StyledString): string[] {
    const units: string[] = content.getString().split('');
    if (content.length > 0) {
      for (const style of content.getStyles(0, content.length, StyledStringKey.IMAGE)) {
        const marker: StyledStringValue | undefined = content.getStyles(style.start, 1, StyledStringKey.USER_DATA)
          .find((entry: SpanStyle): boolean => entry.styledValue instanceof EmotionEditorMarker)?.styledValue;
        if (marker instanceof EmotionEditorMarker && content.getStyles(style.start, 1, StyledStringKey.IMAGE).length > 0) {
          units[style.start] = JSON.stringify([marker.marker, marker.imageUrl]);
        }
      }
    }
    return units;
  }
}
