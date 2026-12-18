import { LengthMetrics } from '@kit.ArkUI';
import { EmotionTextEditor, EmotionTextEditorController } from '../../../../main/ets/common/components/EmotionTextEditor';
import { SocialRichText } from '../../../../main/ets/common/components/SocialRichText';
import { EmotionEditorLimits } from '../../../../main/ets/common/constants/EmotionEditorLimits';
import { appTypographyMetrics } from '../../../../main/ets/common/styles/AppTypographyMetrics';
import { AppTextRole, AppTextStyle } from '../../../../main/ets/common/styles/AppVisualStyles';
import { ComposeTextEdit, ComposeTextEditing } from '../../../../main/ets/service/ComposeTextEditing';
import { ResponsiveContent } from '../../../../main/ets/views/ResponsiveContent';

const SAMPLE: string = 'A[千古玦尘]B[浪]C';
const INSERTION: string = '[浪]';
const READ_ONLY_SAMPLE: string = '[千古玦尘][浪]';

enum HarnessEditorMode {
  COMPOSE,
  COMMENT,
  REPOST,
  DIRECT_MESSAGE
}

@Entry
@ComponentV2
struct EmotionEditorHarness {
  @Local mode: HarnessEditorMode = HarnessEditorMode.COMPOSE;
  @Local text: string = SAMPLE;
  @Local selectionStart: number = SAMPLE.length;
  @Local selectionEnd: number = SAMPLE.length;
  @Local pasteText: string = '';
  private readonly editor: EmotionTextEditorController = new EmotionTextEditorController();

  private placeholder(): Resource {
    switch (this.mode) {
      case HarnessEditorMode.COMMENT: return $r('app.string.comment_hint');
      case HarnessEditorMode.REPOST: return $r('app.string.repost_hint');
      case HarnessEditorMode.DIRECT_MESSAGE: return $r('app.string.direct_message_input_hint');
      default: return $r('app.string.compose_hint');
    }
  }

  private lengthLimit(): number {
    switch (this.mode) {
      case HarnessEditorMode.DIRECT_MESSAGE: return EmotionEditorLimits.MESSAGE_LENGTH;
      case HarnessEditorMode.COMPOSE: return ComposeTextEditing.MAX_LENGTH;
      default: return EmotionEditorLimits.UNBOUNDED_LENGTH;
    }
  }

  private changeMode(mode: HarnessEditorMode): void {
    this.editor.stopEditing();
    this.mode = mode;
  }

  private replaceFixture(next: string): void {
    this.editor.stopEditing();
    this.text = next;
    this.selectionStart = next.length;
    this.selectionEnd = next.length;
    this.editor.caretPosition(next.length);
  }

  private insert(): void {
    const edit: ComposeTextEdit = ComposeTextEditing.insert(this.text, this.selectionStart, this.selectionEnd, INSERTION);
    if (edit.accepted) {
      this.editor.applyUserEdit(edit.text, edit.caret);
    }
  }

  @Builder
  private action(label: Resource, controlId: string, mode: HarnessEditorMode | undefined, run: () => void) {
    Button(label)
      .id(controlId)
      .type(ButtonType.Normal)
      .buttonStyle(this.mode === mode ? ButtonStyleMode.EMPHASIZED : ButtonStyleMode.NORMAL)
      .fontSize($r('app.float.type_body_size'))
      .labelStyle({ maxLines: 2 })
      .borderRadius($r('app.float.radius_control'))
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      .focusOnTouch(false)
      .onClick(run)
  }

  build() {
    Column() {
      ResponsiveContent() {
        Scroll() {
          Column({ space: $r('app.float.space_8') }) {
            Text($r('app.string.emotion_editor_test_title'))
              .attributeModifier(new AppTextStyle(AppTextRole.TITLE))
            Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.resource($r('app.float.space_4')),
              cross: LengthMetrics.resource($r('app.float.space_4')) } }) {
              this.action($r('app.string.action_publish'), 'harness_mode_compose', HarnessEditorMode.COMPOSE,
                (): void => this.changeMode(HarnessEditorMode.COMPOSE))
              this.action($r('app.string.comments_title'), 'harness_mode_comment', HarnessEditorMode.COMMENT,
                (): void => this.changeMode(HarnessEditorMode.COMMENT))
              this.action($r('app.string.action_repost'), 'harness_mode_repost', HarnessEditorMode.REPOST,
                (): void => this.changeMode(HarnessEditorMode.REPOST))
              this.action($r('app.string.direct_message_title'), 'harness_mode_dm', HarnessEditorMode.DIRECT_MESSAGE,
                (): void => this.changeMode(HarnessEditorMode.DIRECT_MESSAGE))
            }
            .width('100%')
            EmotionTextEditor({ text: this.text, editor: this.editor, placeholder: this.placeholder(),
              controlId: 'harness_editor', limit: this.lengthLimit(), visibleLines: 4,
              contentHeight: this.mode === HarnessEditorMode.COMPOSE ?
                appTypographyMetrics.inputMinHeight(this.getUIContext(), $r('app.float.space_16'), 3) : undefined,
              verticalInset: this.mode === HarnessEditorMode.COMPOSE ? $r('app.float.space_16') : $r('app.float.space_8'),
              onChange: (updated: string): void => { this.text = updated; },
              onSelection: (start: number, end: number): void => {
                this.selectionStart = start;
                this.selectionEnd = end;
              } })
              .width('100%')
              .padding({ left: $r('app.float.space_12'), right: $r('app.float.space_12') })
              .borderRadius($r('app.float.radius_control'))
              .backgroundColor($r('app.color.hm_card_background'))
            Text($r('app.string.emotion_editor_test_text', this.text))
              .id('harness_text')
              .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            Text($r('app.string.emotion_editor_test_selection', this.selectionStart.toString() + '–' + this.selectionEnd.toString()))
              .id('harness_selection')
              .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.resource($r('app.float.space_4')),
              cross: LengthMetrics.resource($r('app.float.space_4')) } }) {
              this.action($r('app.string.emotion_editor_test_reset'), 'harness_reset', undefined,
                (): void => this.replaceFixture(SAMPLE))
              this.action($r('app.string.emotion_editor_test_insert'), 'harness_insert', undefined, (): void => this.insert())
              this.action($r('app.string.emotion_editor_test_undo'), 'harness_undo', undefined, (): void => this.editor.undo())
              this.action($r('app.string.emotion_editor_test_redo'), 'harness_redo', undefined, (): void => this.editor.redo())
              this.action($r('app.string.search_history_clear'), 'harness_clear', undefined, (): void => this.replaceFixture(''))
            }
            .width('100%')
            SocialRichText({ text: READ_ONLY_SAMPLE, emotionsOnly: true, copyPlainText: true })
              .id('harness_reading_text')
            TextInput({ text: this.pasteText, placeholder: $r('app.string.emotion_editor_test_paste') })
              .id('harness_paste_probe')
              .copyOption(CopyOptions.LocalDevice)
              .fontSize($r('app.float.type_body_size'))
              .constraintSize({ minHeight: appTypographyMetrics.inputMinHeight(this.getUIContext(), $r('app.float.space_8')) })
              .borderRadius($r('app.float.radius_control'))
              .onChange((incoming: string): void => { this.pasteText = incoming; })
          }
          .width('100%')
          .padding($r('app.float.page_gutter'))
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .height('100%')
        .align(Alignment.TopStart)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.start_window_background'))
  }
}
