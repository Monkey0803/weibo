import { confirmRemoval } from '../common/components/ConfirmRemoval';
import { SavedReadingPosts } from './SavedReadingPosts';
import { AppSearch } from '../common/components/AppSearch';
import { AppIconButton } from '../common/components/AppIconButton';
import { AppIconName } from '../common/constants/AppIconName';
import { AppTextRole, AppTextStyle } from '../common/styles/AppVisualStyles';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { ReadingGroup, ReadingStore, readingStore } from '../service/ReadingStore';

@ComponentV2
export struct ReadingSection {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Local groupName: string = '';
  @Local invalidGroup: boolean = false;
  @Local rule: string = '';
  @Local expanded: boolean = false;

  @Local store: ReadingStore = readingStore;

  @Computed
  get savingEnabled(): boolean { return this.store.data.enabled; }

  @Monitor('store.accountRevision', 'savingEnabled')
  resetSearch(): void {
    this.groupName = '';
    this.invalidGroup = false;
    this.rule = '';
    this.expanded = false;
  }

  private createGroup(): void {
    this.invalidGroup = !this.store.createGroup(this.groupName);
    if (!this.invalidGroup) { this.groupName = ''; }
  }

  private confirmClear(focus: boolean): void {
    const revision = this.store.accountRevision;
    confirmRemoval(this.getUIContext(), focus ? $r('app.string.focus_clear', this.store.data.focus.length) :
      $r('app.string.reading_clear'), focus ? $r('app.string.focus_clear_message') :
      $r('app.string.reading_clear_message'), $r('app.string.reading_clear_confirm'), (): void => {
        if (revision !== this.store.accountRevision) { return; }
        if (focus) { this.store.clearFocus(); }
        else { this.store.clear(); this.resetSearch(); }
      });
  }

  private confirmRemoveGroup(name: string): void {
    const revision: number = this.store.accountRevision;
    this.getUIContext().showAlertDialog({
      title: $r('app.string.group_delete', name),
      message: $r('app.string.group_delete_help'),
      primaryButton: { value: $r('app.string.action_cancel'), action: (): void => {} },
      secondaryButton: { value: $r('app.string.group_delete_confirm'), action: (): void => {
        if (revision !== this.store.accountRevision) { return; }
        this.store.deleteGroup(name);
        this.invalidGroup = false;
      } }
    });
  }

  @Builder
  private groups() {
    Text($r('app.string.groups_help')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
      .fontColor($r('app.color.hm_text_secondary')).width('100%')
    AppSearch({ text: this.groupName, placeholder: $r('app.string.group_new'),
      onChange: (value: string): void => { this.groupName = value; this.invalidGroup = false; },
      onSubmit: (value: string): void => { this.groupName = value; this.createGroup(); } })
    Button($r('app.string.group_create')).buttonStyle(ButtonStyleMode.TEXTUAL)
      .enabled(this.groupName.trim().length > 0).onClick((): void => this.createGroup())
    if (this.invalidGroup) {
      Text($r('app.string.group_invalid')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor($r('app.color.hm_error'))
    }
    ForEach(this.store.data.groups, (group: ReadingGroup) => {
      Row() {
        Text($r('app.string.group_count', group.name, group.authors.length))
          .attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_primary')).layoutWeight(1)
        AppIconButton({ icon: AppIconName.REMOVE_HISTORY, label: $r('app.string.group_delete', group.name),
          onTap: (): void => { this.confirmRemoveGroup(group.name); } })
      }.width('100%')
    }, (group: ReadingGroup): string => group.name + ':' + group.authors.length.toString())
  }

  build() {
    Column({ space: $r('app.float.space_12') }) {
      Text($r('app.string.reading_rules_help')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor($r('app.color.hm_text_secondary')).width('100%')
      AppSearch({ text: this.rule, placeholder: $r('app.string.reading_add'),
        onChange: (value: string): void => { this.rule = value; },
        onSubmit: (value: string): void => {
          this.store.addRule(value);
          if (!this.store.failed) { this.rule = ''; }
        } })
      ForEach(this.store.data.rules, (rule: string) => {
        Row() {
          Text(rule).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_text_primary')).layoutWeight(1)
          AppIconButton({ icon: AppIconName.REMOVE_HISTORY,
            label: $r('app.string.reading_remove', rule), onTap: (): void => this.store.removeRule(rule) })
        }.width('100%')
      }, (rule: string): string => rule)
      if (authViewModel.loggedIn) {
        this.groups()
      }
      if (this.store.data.focus.length > 0) {
        Button($r('app.string.focus_clear', this.store.data.focus.length)).buttonStyle(ButtonStyleMode.TEXTUAL)
          .onClick((): void => this.confirmClear(true))
      }
      if (this.store.failed) {
        Text($r('app.string.reading_failed')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor($r('app.color.hm_error'))
      }
      if (this.savingEnabled) {
        Text($r('app.string.reading_help')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor($r('app.color.hm_text_secondary')).width('100%')
        if (this.store.hasSavedPosts()) {
          Row() {
            Text(this.expanded ? $r('app.string.reading_hide') : $r('app.string.reading_show'))
              .attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_primary'))
              .id('reading_saved_toggle').layoutWeight(1).onClick((): void => { this.expanded = !this.expanded; })
            AppIconButton({ icon: AppIconName.CLEAR_HISTORY, label: $r('app.string.reading_clear'),
              onTap: (): void => this.confirmClear(false) })
          }.width('100%')
          if (this.expanded) {
            SavedReadingPosts({ navPathStack: this.navPathStack })
          }
        }
      }
    }.width('100%').padding($r('app.float.list_card_padding'))
  }
}
