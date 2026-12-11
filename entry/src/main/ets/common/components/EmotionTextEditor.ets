import { FrameCallback } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import { image } from '@kit.ImageKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { ComposeAssistItem } from '../../model/ComposeAssistModels';
import { SocialEmotionCatalog, socialEmotionCatalog } from '../../service/SocialEmotionCatalog';
import { EmotionEditorDocument, EmotionEditorHistory, EmotionEditorSnapshot, EmotionEditorRun } from '../../service/EmotionEditorDocument';
import { EmotionEditorImagePolicy } from '../../service/EmotionEditorImagePolicy';
import { EmotionEditorStyledText } from '../../service/EmotionEditorStyledText';
import { ComposeTextEditing } from '../../service/ComposeTextEditing';
import { DecodedImageLease, decodeImage } from '../../service/ImageResources';
import { MediaRequestCancellation } from '../../service/MediaRequestCancellation';
import { contentActionService } from '../../service/ContentActionService';
import { notificationService } from '../../service/NotificationService';
import { appTypographyMetrics } from '../styles/AppTypographyMetrics';
import { EmotionEditorLimits } from '../constants/EmotionEditorLimits';

class EmotionEditorLayoutFrame extends FrameCallback {
  private readonly action: () => void;
  constructor(action: () => void) { super(); this.action = action; }
  onFrame(_time: number): void { this.action(); }
}

/** Plain-text controller boundary used by the existing compose selection/assist flow. */
export class EmotionTextEditorController {
  private native: RichEditorStyledStringController | undefined = undefined;
  private editAction: ((text: string, caret: number) => void) | undefined = undefined;
  private undoAction: ((redo: boolean) => void) | undefined = undefined;
  private caretAction: ((offset: number) => void) | undefined = undefined;
  bind(native: RichEditorStyledStringController, caret: (offset: number) => void,
    edit: (text: string, caret: number) => void, history: (redo: boolean) => void): void {
    this.native = native; this.caretAction = caret; this.editAction = edit; this.undoAction = history;
  }
  unbind(native: RichEditorStyledStringController): void {
    if (this.native === native) { this.native = undefined; this.caretAction = undefined; this.editAction = undefined; this.undoAction = undefined; }
  }
  applyUserEdit(text: string, caret: number): void { this.editAction?.(text, caret); }
  undo(): void { this.undoAction?.(false); }
  redo(): void { this.undoAction?.(true); }
  stopEditing(): void { this.native?.stopEditing(); }
  caretPosition(offset: number): void { this.caretAction?.(offset); }
}

@ComponentV2
export struct EmotionTextEditor {
  @Param text: string = '';
  @Param placeholder: ResourceStr = '';
  @Param controlId: string = '';
  @Param limit: number = EmotionEditorLimits.UNBOUNDED_LENGTH;
  @Param editable: boolean = true;
  @Param editor: EmotionTextEditorController = new EmotionTextEditorController();
  @Param textColor: ResourceColor = $r('app.color.hm_text_primary');
  @Param hintColor: ResourceColor = $r('app.color.hm_text_secondary');
  @Param contentHeight: Length | undefined = undefined;
  @Param verticalInset: Resource = $r('app.float.space_8');
  @Param editorInsets: Padding | undefined = undefined;
  @Param visibleLines: number = 4;
  @Local measuredLines: number = 1;
  @Param caretTint: ResourceColor = $r('app.color.hm_brand');
  @Event onChange: (text: string) => void = (_text: string): void => {};
  @Event onSelection: (start: number, end: number) => void = (_start: number, _end: number): void => {};
  @Event onInputTap: () => void = (): void => {};
  @Local catalog: SocialEmotionCatalog = socialEmotionCatalog;
  private native: RichEditorStyledStringController = new RichEditorStyledStringController();
  private history: EmotionEditorHistory = new EmotionEditorHistory();
  private snapshot: EmotionEditorSnapshot = new EmotionEditorSnapshot('', 0);
  private beforeChange: EmotionEditorSnapshot = new EmotionEditorSnapshot('', 0);
  private leases: Map<string, DecodedImageLease> = new Map<string, DecodedImageLease>();
  private imagePolicy: EmotionEditorImagePolicy = new EmotionEditorImagePolicy();
  private pendingImages: Set<string> = new Set<string>();
  private pixels: Map<string, image.PixelMap> = new Map<string, image.PixelMap>();
  private cancellation: MediaRequestCancellation = new MediaRequestCancellation();
  private ready: boolean = false;
  private alive: boolean = false;
  private mutating: boolean = false;
  private composing: boolean = false;
  private editVersion: number = 0;
  private appliedColorKey: string | undefined = undefined;
  private renderedCatalogRevision: number = -1;

  aboutToAppear(): void {
    this.alive = true;
    this.cancellation = new MediaRequestCancellation();
    this.catalog.ensureLoaded();
  }
  aboutToDisappear(): void {
    this.alive = false; this.ready = false; this.editVersion++;
    this.cancellation.cancel(); this.editor.unbind(this.native); this.history.clear();
    this.leases.forEach((lease: DecodedImageLease): void => { lease.release(); });
    this.leases.clear(); this.pixels.clear(); this.pendingImages.clear(); this.imagePolicy.clear();
  }

  @Monitor('text', 'catalog.revision', 'textColor')
  private externalChanged(): void {
    if (!this.ready) { return; }
    if (this.text !== this.snapshot.text) {
      // External draft restoration, account replacement, send success and clear own their new baseline.
      this.editVersion++; this.history.clear(); this.composing = false;
      this.render(this.text, this.text.length, this.text.length);
    } else if (!this.composing && (this.renderedCatalogRevision !== this.catalog.revision ||
      this.appliedColorKey !== JSON.stringify(this.textColor))) {
      this.render(this.snapshot.text, this.snapshot.start, this.snapshot.end);
    }
    this.loadImages();
  }

  private currentDocument(): EmotionEditorDocument {
    return EmotionEditorStyledText.decode(this.native.getStyledString());
  }
  private selection(document: EmotionEditorDocument): EmotionEditorSnapshot {
    const range: RichEditorRange = this.native.getSelection();
    const caret: number = Math.max(0, this.native.getCaretOffset());
    return new EmotionEditorSnapshot(document.text, document.toText(range?.start ?? caret), document.toText(range?.end ?? caret));
  }
  private prepared(text: string): EmotionEditorDocument {
    return EmotionEditorDocument.parse(text, this.catalog.items.filter((item: ComposeAssistItem): boolean => this.pixels.has(item.imageUrl)));
  }
  private render(text: string, start: number, end: number): void {
    // Image completion can reach this method outside the editor window's resource scope.
    this.getUIContext().runScopedTask((): void => this.renderInContext(text, start, end));
  }

  private renderInContext(text: string, start: number, end: number): void {
    const target: EmotionEditorDocument = this.prepared(text);
    // Parent updates can recreate equivalent resource objects.
    const colorKey: string = JSON.stringify(this.textColor);
    const colorChanged: boolean = this.appliedColorKey !== colorKey;
    const styled: MutableStyledString = EmotionEditorStyledText.encode(target, $r('app.float.type_body_size'),
      $r('app.float.type_body_line_height'), this.textColor, this.pixels);
    this.mutating = true;
    try {
      const current: MutableStyledString = this.native.getStyledString();
      // SDK returns a snapshot. Only commit when the visual representation changes;
      // ordinary typing already exists in native content and never resets the controller.
      if (EmotionEditorStyledText.patch(current, styled, colorChanged)) { this.native.setStyledString(current); }
      const left: number = target.toVisual(start);
      const right: number = target.toVisual(end, start !== end);
      if (left === right) { this.native.setCaretOffset(left); }
      else { this.native.setSelection(left, right, { menuPolicy: MenuPolicy.HIDE }); }
      if (colorChanged) {
        this.native.setTypingStyle({ fontSize: $r('app.float.type_body_size'), fontColor: this.textColor,
          lineHeight: $r('app.float.type_body_line_height') });
        this.appliedColorKey = colorKey;
      }
      this.renderedCatalogRevision = this.catalog.revision;
      this.snapshot = new EmotionEditorSnapshot(text, start, end);
    } finally { this.mutating = false; }
    this.scheduleMeasure();
  }

  private initialize(): void {
    this.mutating = true;
    this.native.setStyledString(new MutableStyledString(''));
    this.appliedColorKey = undefined;
    this.native.onContentChanged({
      onWillChange: (change: StyledStringChangeValue): boolean => this.willChange(change),
      onDidChange: (_before: TextRange, _after: TextRange): void => this.didChange()
    });
    this.ready = true; this.mutating = false;
    this.editor.bind(this.native, (offset: number): void => {
      if (!this.ready) { return; }
      const doc: EmotionEditorDocument = this.currentDocument();
      this.native.setCaretOffset(doc.toVisual(offset));
    }, (text: string, caret: number): void => {
      if (!this.ready || !this.alive || !this.editable || this.composing || text.length > this.limit) { return; }
      const next: EmotionEditorSnapshot = new EmotionEditorSnapshot(text, caret);
      this.history.record(this.snapshot, next); this.editVersion++;
      this.render(text, caret, caret); this.onChange(text); this.onSelection(caret, caret); this.loadImages();
    }, (redo: boolean): void => this.restoreHistory(redo));
    this.render(this.text, this.text.length, this.text.length);
    this.loadImages();
  }

  private willChange(change: StyledStringChangeValue): boolean {
    if (this.mutating) { return true; }
    if (!this.editable || !this.alive) { return false; }
    const current: EmotionEditorDocument = this.currentDocument();
    this.beforeChange = this.selection(current);
    if (change.replacementString.length > 0 && change.replacementString.getStyles(0, change.replacementString.length, StyledStringKey.IMAGE)
      .some((span: SpanStyle): boolean => change.replacementString.getStyles(span.start, 1, StyledStringKey.USER_DATA).length === 0)) { return false; }
    const inserted: string = EmotionEditorStyledText.decode(change.replacementString).text;
    const removed: number = current.toText(change.range.end ?? current.visualLength()) - current.toText(change.range.start ?? 0);
    const nextLength: number = current.text.length - removed + inserted.length;
    // Keep IME preview native; never normalize its provisional content.
    this.composing = (change.previewText?.length ?? 0) > 0;
    if (!this.composing && nextLength > this.limit) {
      notificationService.showError(this.getUIContext(), $r('app.string.compose_limit_reached'));
      return false;
    }
    return true;
  }
  private didChange(): void {
    if (this.mutating || !this.ready || !this.alive || this.composing) { return; }
    const next: EmotionEditorSnapshot = this.selection(this.currentDocument());
    if (next.text.length > this.limit) { this.render(this.snapshot.text, this.snapshot.start, this.snapshot.end); return; }
    this.history.record(new EmotionEditorSnapshot(this.snapshot.text, this.beforeChange.start, this.beforeChange.end), next);
    this.editVersion++;
    this.render(next.text, next.start, next.end);
    this.onChange(next.text); this.onSelection(next.start, next.end); this.loadImages();
  }
  private selectionChanged(range: RichEditorRange): void {
    if (!this.ready || this.mutating || this.composing) { return; }
    const doc: EmotionEditorDocument = this.currentDocument();
    const start: number = doc.toText(range.start ?? 0);
    const end: number = doc.toText(range.end ?? range.start ?? 0);
    this.snapshot = new EmotionEditorSnapshot(this.snapshot.text, start, end);
    this.onSelection(start, end);
  }
  private replaceSelection(insertion: string): void {
    if (!this.ready || !this.alive || !this.editable || this.composing) { return; }
    const before: EmotionEditorSnapshot = this.selection(this.currentDocument());
    const left: number = ComposeTextEditing.boundary(before.text, Math.min(before.start, before.end), false);
    const right: number = ComposeTextEditing.boundary(before.text, Math.max(before.start, before.end), before.start !== before.end);
    const next: string = before.text.substring(0, left) + insertion + before.text.substring(right);
    if (next.length > this.limit) { notificationService.showError(this.getUIContext(), $r('app.string.compose_limit_reached')); return; }
    const after: EmotionEditorSnapshot = new EmotionEditorSnapshot(next, left + insertion.length);
    this.history.record(before, after); this.editVersion++;
    this.render(next, after.start, after.end);
    this.onChange(next); this.onSelection(after.start, after.end); this.loadImages();
  }

  private async copySelection(cut: boolean): Promise<void> {
    if (!this.ready || this.composing) { return; }
    const version: number = this.editVersion;
    const selection: EmotionEditorSnapshot = this.selection(this.currentDocument());
    const copied: boolean = await contentActionService.copy(selection.text.substring(Math.min(selection.start, selection.end), Math.max(selection.start, selection.end)),
      pasteboard.ShareOption.LOCALDEVICE);
    if (!this.alive || !this.ready || version !== this.editVersion) { return; }
    if (!copied) { notificationService.showError(this.getUIContext(), $r('app.string.notice_copy_failed')); return; }
    const current: EmotionEditorSnapshot = this.selection(this.currentDocument());
    if (cut && current.start === selection.start && current.end === selection.end) { this.replaceSelection(''); }
  }
  private async paste(): Promise<void> {
    const version: number = this.editVersion;
    const selection: EmotionEditorSnapshot = this.selection(this.currentDocument());
    try {
      const data: pasteboard.PasteData = await pasteboard.getSystemPasteboard().getData();
      if (!this.alive || !this.ready || version !== this.editVersion || !this.editable || this.composing) { return; }
      const current: EmotionEditorSnapshot = this.selection(this.currentDocument());
      if (current.start !== selection.start || current.end !== selection.end) { return; }
      const text: string = data.getPrimaryText();
      if (!data.hasType(pasteboard.MIMETYPE_TEXT_PLAIN) || text.length === 0) { return; }
      this.replaceSelection(text);
    } catch (_) { /* Preserve input if the user or platform denies clipboard access. */ }
  }
  private historyKey(event: KeyEvent): boolean {
    if (event.type !== KeyType.Down || this.composing || !this.editable || !event.getModifierKeyState?.(['Ctrl'])) { return false; }
    const redo: boolean = event.keyCode === KeyCode.KEYCODE_Y ||
      (event.keyCode === KeyCode.KEYCODE_Z && (event.getModifierKeyState?.(['Shift']) ?? false));
    if (event.keyCode !== KeyCode.KEYCODE_Z && !redo) { return false; }
    this.restoreHistory(redo);
    return true;
  }
  private restoreHistory(redo: boolean): void {
    if (!this.ready || !this.alive || !this.editable || this.composing) { return; }
    const current: EmotionEditorSnapshot = this.selection(this.currentDocument());
    const next: EmotionEditorSnapshot | undefined = redo ? this.history.redo(current) : this.history.undo(current);
    if (next !== undefined) {
      this.editVersion++; this.render(next.text, next.start, next.end);
      this.onChange(next.text); this.onSelection(next.start, next.end); this.loadImages();
    }
  }

  private scheduleMeasure(): void {
    if (this.contentHeight !== undefined) { return; }
    this.getUIContext().postFrameCallback(new EmotionEditorLayoutFrame((): void => {
      if (this.ready && this.alive) { this.measuredLines = Math.max(1, this.native.getLayoutManager().getLineCount()); }
    }));
  }

  private loadImages(): void {
    if (!this.ready || !this.alive || !this.imagePolicy.beginPass(Date.now())) { return; }
    const doc: EmotionEditorDocument = EmotionEditorDocument.parse(this.snapshot.text, this.catalog.items);
    const side: number = this.getUIContext().vp2px(this.getUIContext().px2vp(this.getUIContext().getHostContext()?.resourceManager.getNumber($r('app.float.type_body_size').id) ?? 0));
    if (side <= 0) { return; }
    for (const run of doc.runs) {
      if (run.imageUrl.length > 0 && !this.pixels.has(run.imageUrl) && !this.pendingImages.has(run.imageUrl) && this.leases.size + this.pendingImages.size < EmotionEditorLimits.RETAINED_IMAGES && this.imagePolicy.allowed(run.imageUrl, Date.now())) {
        this.pendingImages.add(run.imageUrl);
        this.loadImage(run.imageUrl, side, this.cancellation);
      }
    }
  }
  private async loadImage(url: string, side: number, token: MediaRequestCancellation): Promise<void> {
    try {
      let lease: DecodedImageLease | undefined = undefined;
      try { lease = await decodeImage(url, side, token); } catch (_) {}
      if (!this.alive || token !== this.cancellation || token.cancelled) { await lease?.release(); return; }
      if (lease === undefined) {
        this.imagePolicy.failed(url, Date.now()); return;
      }
      const used: Set<string> = new Set<string>(EmotionEditorDocument.parse(this.snapshot.text, this.catalog.items).runs
        .filter((run: EmotionEditorRun): boolean => run.imageUrl.length > 0).map((run: EmotionEditorRun): string => run.imageUrl));
      if (!used.has(url) || this.leases.size >= EmotionEditorLimits.RETAINED_IMAGES) { await lease.release(); return; }
      // Native undo may still reference image objects; retain a bounded working set until disposal.
      this.leases.set(url, lease); this.pixels.set(url, lease.pixelMap); this.imagePolicy.succeeded(url);
      if (!this.composing) { this.render(this.snapshot.text, this.snapshot.start, this.snapshot.end); }
    } finally {
      if (token === this.cancellation) {
        this.pendingImages.delete(url);
        // An old draft's request may have occupied the last slot. Resume only current-document work.
        if (this.alive) { this.loadImages(); }
      }
    }
  }

  build() {
    RichEditor({ controller: this.native })
      .padding(this.editorInsets)
      .id(this.controlId)
      .placeholder(this.placeholder, { font: { size: $r('app.float.type_secondary_size') }, fontColor: this.hintColor })
      .caretColor(this.caretTint)
      .onReady((): void => this.initialize())
      .onSelectionChange((range: RichEditorRange): void => this.selectionChanged(range))
      .onCopy((event: CopyEvent): void => { event.preventDefault?.(); this.copySelection(false); })
      .onCut((event: CutEvent): void => { event.preventDefault?.(); this.copySelection(true); })
      .onPaste((event?: PasteEvent): void => { event?.preventDefault?.(); this.paste(); })
      .onKeyPreIme((event: KeyEvent): boolean => this.historyKey(event))
      .onClick((): void => this.onInputTap())
      .enablePreviewText(true)
      .enableDataDetector(false)
      .copyOptions(CopyOptions.LocalDevice)
      .enterKeyType(EnterKeyType.NEW_LINE)
      .barState(BarState.Auto)
      .enabled(this.editable)
      .height(this.contentHeight ?? appTypographyMetrics.inputMinHeight(this.getUIContext(), this.verticalInset, Math.min(this.visibleLines, this.measuredLines)))
      .onAreaChange((): void => this.scheduleMeasure())
      .width('100%')
  }
}
