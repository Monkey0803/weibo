/** Plain-text insertion uses persisted UTF-16 offsets, including rich-editor selection conversion. */
export class ComposeTextEdit {
  readonly text: string;
  readonly caret: number;
  readonly accepted: boolean;
  constructor(text: string, caret: number, accepted: boolean) {
    this.text = text; this.caret = caret; this.accepted = accepted;
  }
}
export class ComposeTextEditing {
  static readonly MAX_LENGTH: number = 2000;
  static boundary(text: string, offset: number, end: boolean): number {
    const position: number = Math.max(0, Math.min(text.length, Math.floor(offset)));
    if (position > 0 && position < text.length && /[\uD800-\uDBFF]/.test(text[position - 1]) &&
      /[\uDC00-\uDFFF]/.test(text[position])) { return position + (end ? 1 : -1); }
    return position;
  }
  static insert(text: string, start: number, end: number, insertion: string): ComposeTextEdit {
    const left: number = ComposeTextEditing.boundary(text, Math.min(start, end), false);
    const right: number = ComposeTextEditing.boundary(text, Math.max(start, end), start !== end);
    const next: string = text.slice(0, left) + insertion + text.slice(Math.max(left, right));
    return next.length <= ComposeTextEditing.MAX_LENGTH ? new ComposeTextEdit(next, left + insertion.length, true) :
      new ComposeTextEdit(text, left, false);
  }
}
