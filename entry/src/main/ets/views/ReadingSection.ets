import { confirmRemoval } from '../common/components/ConfirmRemoval';
import { SavedReadingPosts } from './SavedReadingPosts';
import { AppIcon } from '../common/components/AppIcon';
import { AppIconButton } from '../common/components/AppIconButton';
import { UserContentLimits } from '../common/constants/UserContentLimits';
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
  @Local rulesOpen: boolean = false;
  @Local groupsOpen: boolean = false;

  @Local store: ReadingStore = readingStore;

  @Computed
  get savingEnabled(): boolean { return this.store.data.enabled; }

  @Monitor('store.accountRevision', 'savingEnabled')
  resetSearch(): void {
    this.groupName = '';
    this.invalidGroup = false;
    this.rule = '';
    this.expanded = false;
    this.rulesOpen = false;
    this.groupsOpen = false;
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
    this.entryField(true)
    if (this.groupName.length > 0 && !this.invalidGroup) {
      Text($r('app.string.group_limits')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor($r('app.color.hm_text_secondary')).width('100%')
    }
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

  private submitEntry(group: boolean): void {
    if (group) { this.createGroup(); return; }
    if (!this.rule.trim()) { return; }
    this.store.addRule(this.rule);
    if (!this.store.failed) { this.rule = ''; }
  }

  @Builder
  private entryField(group: boolean) {
    TextInput({ text: group ? this.groupName : this.rule,
      placeholder: group ? $r('app.string.group_new') : $r('app.string.reading_add') })
      .fontSize($r('app.float.type_body_size')).width('100%')
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      .enterKeyType(EnterKeyType.Done)
      .onChange((value: string): void => {
        if (group) { this.groupName = value; this.invalidGroup = false; }
        else { this.rule = value; }
      })
      .onSubmit((): void => this.submitEntry(group))
    Button(group ? $r('app.string.group_create') : $r('app.string.reading_add_button'))
      .buttonStyle(ButtonStyleMode.TEXTUAL).fontSize($r('app.float.type_body_size'))
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      .enabled((group ? this.groupName : this.rule).trim().length > 0)
      .onClick((): void => this.submitEntry(group))
  }

  @Builder
  private disclosure(group: boolean) {
    Button() {
      Row() {
        Text(group ? $r('app.string.reading_groups_title') : $r('app.string.reading_rules_title'))
          .attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_text_primary')).layoutWeight(1)
        AppIcon({ icon: (group ? this.groupsOpen : this.rulesOpen) ? AppIconName.UP : AppIconName.DOWN,
          iconSize: $r('app.float.icon_disclosure_size'), tint: $r('app.color.hm_text_secondary') })
      }.width('100%')
    }.buttonStyle(ButtonStyleMode.TEXTUAL).width('100%')
    .constraintSize({ minHeight: $r('app.float.control_min_height') })
      .onClick((): void => {
        if (group) { this.groupsOpen = !this.groupsOpen; }
        else { this.rulesOpen = !this.rulesOpen; }
      })
  }

  build() {
    Column({ space: $r('app.float.space_8') }) {
      if (this.savingEnabled) {
        Text($r('app.string.reading_help')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor($r('app.color.hm_text_secondary')).width('100%')
        if (this.store.hasReadingData()) {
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
      Divider().color($r('app.color.hm_divider'))
      Text($r('app.string.reading_filters')).attributeModifier(new AppTextStyle(AppTextRole.SECTION))
        .fontColor($r('app.color.hm_text_primary')).width('100%')
      this.disclosure(false)
      if (this.rulesOpen) {
        Text($r('app.string.reading_rules_help')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor($r('app.color.hm_text_secondary')).width('100%')
        this.entryField(false)
        if (this.rule.length > 0) {
          Text($r('app.string.reading_rule_limits', UserContentLimits.READING_RULES, UserContentLimits.READING_RULE_LENGTH))
            .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontColor(this.rule.trim().length > UserContentLimits.READING_RULE_LENGTH ||
              this.store.data.rules.length >= UserContentLimits.READING_RULES ?
              $r('app.color.hm_error') : $r('app.color.hm_text_secondary')).width('100%')
        }
        ForEach(this.store.data.rules, (rule: string) => {
          Row() {
            Text(rule).attributeModifier(new AppTextStyle(AppTextRole.BODY))
              .fontColor($r('app.color.hm_text_primary')).layoutWeight(1)
            AppIconButton({ icon: AppIconName.REMOVE_HISTORY,
              label: $r('app.string.reading_remove', rule), onTap: (): void => this.store.removeRule(rule) })
          }.width('100%')
        }, (rule: string): string => rule)
      }
      if (authViewModel.loggedIn) {
        this.disclosure(true)
        if (this.groupsOpen) { this.groups() }
      }
      if (this.store.data.focus.length > 0) {
        Button($r('app.string.focus_clear', this.store.data.focus.length)).buttonStyle(ButtonStyleMode.TEXTUAL)
          .onClick((): void => this.confirmClear(true))
      }
      if (this.store.failed) {
        Text($r('app.string.reading_failed')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor($r('app.color.hm_error'))
      }
    }.width('100%').padding($r('app.float.list_card_padding'))
  }
}
