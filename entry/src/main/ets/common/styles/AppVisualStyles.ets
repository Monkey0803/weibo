/** 微澜文字与卡片角色；所有数值只在 float.json 定义。 */
export enum AppTextRole {
  TITLE,
  SECTION,
  BODY,
  SECONDARY,
  METADATA,
  COMPACT
}

export class AppTextStyle implements AttributeModifier<TextAttribute> {
  private role: AppTextRole;

  constructor(role: AppTextRole = AppTextRole.BODY) {
    this.role = role;
  }

  applyNormalAttribute(instance: TextAttribute): void {
    if (this.role === AppTextRole.TITLE) {
      instance.fontSize($r('app.float.type_title_size')).lineHeight($r('app.float.type_title_line_height'))
        .fontWeight(FontWeight.Bold);
    } else if (this.role === AppTextRole.SECTION) {
      instance.fontSize($r('app.float.type_section_size')).lineHeight($r('app.float.type_section_line_height'))
        .fontWeight(FontWeight.Medium);
    } else if (this.role === AppTextRole.SECONDARY) {
      instance.fontSize($r('app.float.type_secondary_size')).lineHeight($r('app.float.type_secondary_line_height'));
    } else if (this.role === AppTextRole.METADATA) {
      instance.fontSize($r('app.float.type_metadata_size')).lineHeight($r('app.float.type_metadata_line_height'));
    } else if (this.role === AppTextRole.COMPACT) {
      instance.fontSize($r('app.float.type_compact_size')).lineHeight($r('app.float.type_compact_line_height'));
    } else {
      instance.fontSize($r('app.float.type_body_size')).lineHeight($r('app.float.type_body_line_height'));
    }
  }
}

export enum AppCardRole {
  CONTENT,
  LIST,
  OVERLAY
}

/** 只规范几何尺寸，不覆盖页面的背景、材质、阴影与点击反馈。 */
export class AppCardStyle implements AttributeModifier<CommonAttribute> {
  private role: AppCardRole;

  constructor(role: AppCardRole = AppCardRole.CONTENT) {
    this.role = role;
  }

  applyNormalAttribute(instance: CommonAttribute): void {
    if (this.role === AppCardRole.LIST) {
      instance.padding($r('app.float.list_card_padding')).borderRadius($r('app.float.radius_list_card'));
    } else if (this.role === AppCardRole.OVERLAY) {
      instance.padding($r('app.float.space_20')).borderRadius($r('app.float.radius_overlay'));
    } else {
      instance.padding($r('app.float.content_card_padding')).borderRadius($r('app.float.radius_content_card'));
    }
  }
}
