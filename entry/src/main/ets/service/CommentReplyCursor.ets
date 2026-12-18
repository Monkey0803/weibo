import { CommentFlowCursor } from './CommentFlowCursor';

/** 保持已有楼中楼游标格式；主评论与回复复用相同的 ID/type 编解码。 */
export class CommentReplyCursor extends CommentFlowCursor {
  constructor(cursor: string) { super(cursor, 'reply'); }
  static encode(id: string, type: string): string { return CommentFlowCursor.encode(id, type, 'reply'); }
}
