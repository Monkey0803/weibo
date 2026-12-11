import { ComposeAssistItem } from '../model/ComposeAssistModels';
import { SocialRichTextCache, SocialRichTextPart } from './SocialRichTextCache';
import { EmotionEditorLimits } from '../common/constants/EmotionEditorLimits';

export class EmotionEditorRun {
  readonly text: string;
  readonly imageUrl: string;
  constructor(text: string, imageUrl: string = '') { this.text = text; this.imageUrl = imageUrl; }
  visualLength(): number { return this.imageUrl.length > 0 ? 1 : this.text.length; }
}

/** The only conversion between persisted UTF-16 offsets and visual image units. */
export class EmotionEditorDocument {
  readonly runs: EmotionEditorRun[];
  readonly text: string;
  constructor(runs: EmotionEditorRun[]) {
    this.runs = runs;
    this.text = runs.map((run: EmotionEditorRun): string => run.text).join('');
  }
  static parse(text: string, items: ComposeAssistItem[]): EmotionEditorDocument {
    const cache: SocialRichTextCache = new SocialRichTextCache();
    cache.setEmotions(items);
    return new EmotionEditorDocument(cache.parts(text, []).map((part: SocialRichTextPart): EmotionEditorRun =>
      new EmotionEditorRun(part.text, part.imageUrl)));
  }
  visualLength(): number {
    return this.runs.reduce((total: number, run: EmotionEditorRun): number => total + run.visualLength(), 0);
  }
  toText(offset: number): number {
    let visual: number = 0;
    let plain: number = 0;
    for (const run of this.runs) {
      const length: number = run.visualLength();
      if (offset < visual + length) { return plain + Math.max(0, offset - visual); }
      visual += length; plain += run.text.length;
    }
    return plain;
  }
  toVisual(offset: number, end: boolean = false): number {
    let visual: number = 0;
    let plain: number = 0;
    for (const run of this.runs) {
      if (offset < plain + run.text.length) {
        return visual + (run.imageUrl.length > 0 ? (end && offset > plain ? 1 : 0) : Math.max(0, offset - plain));
      }
      visual += run.visualLength(); plain += run.text.length;
    }
    return visual;
  }

}

export class EmotionEditorSnapshot {
  readonly text: string;
  readonly start: number;
  readonly end: number;
  constructor(text: string, start: number, end: number = start) { this.text = text; this.start = start; this.end = end; }
}

/** Bounded plain-text history never retains native images or account credentials. */
export class EmotionEditorHistory {
  private undoStack: EmotionEditorSnapshot[] = [];
  private redoStack: EmotionEditorSnapshot[] = [];
  record(before: EmotionEditorSnapshot, after: EmotionEditorSnapshot): void {
    if (before.text === after.text) { return; }
    this.redoStack = [];
    this.retain(this.undoStack, this.redoStack, before);
  }
  undo(current: EmotionEditorSnapshot): EmotionEditorSnapshot | undefined {
    const previous: EmotionEditorSnapshot | undefined = this.undoStack.pop();
    if (previous !== undefined) { this.retain(this.redoStack, this.undoStack, current); }
    return previous;
  }
  redo(current: EmotionEditorSnapshot): EmotionEditorSnapshot | undefined {
    const next: EmotionEditorSnapshot | undefined = this.redoStack.pop();
    if (next !== undefined) { this.retain(this.undoStack, this.redoStack, current); }
    return next;
  }
  clear(): void { this.undoStack = []; this.redoStack = []; }

  private retain(destination: EmotionEditorSnapshot[], source: EmotionEditorSnapshot[], snapshot: EmotionEditorSnapshot): void {
    if (snapshot.text.length > EmotionEditorLimits.HISTORY_TEXT_UNITS) {
      // A missing adjacent snapshot breaks the history path in this direction.
      destination.length = 0;
      return;
    }
    destination.push(snapshot);
    let units: number = this.undoStack.reduce((total: number, item: EmotionEditorSnapshot): number => total + item.text.length, 0) +
      this.redoStack.reduce((total: number, item: EmotionEditorSnapshot): number => total + item.text.length, 0);
    while (this.undoStack.length + this.redoStack.length > EmotionEditorLimits.HISTORY_ENTRIES ||
      units > EmotionEditorLimits.HISTORY_TEXT_UNITS) {
      // Keep the adjacent return step by evicting from the far end of either stack.
      const removed: EmotionEditorSnapshot | undefined = source.shift() ?? destination.shift();
      units -= removed?.text.length ?? 0;
    }
  }
}
