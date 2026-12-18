import { ApiUser, WeiboUserParser } from './WeiboUserParser';
import { WeiboJson } from './WeiboJson';
import { SocialTextParser } from './SocialTextParser';
import { CommentFlowCursor } from './CommentFlowCursor';
import { CommentReplyCursor } from './CommentReplyCursor';
import { PageResult, SocialTextContent, WeiboComment } from '../model/WeiboModels';

interface ApiComment {
  id?: number | string;
  idstr?: string;
  text?: string;
  text_raw?: string;
  created_at?: string;
  like_counts?: number;
  like_count?: number;
  total_number?: number;
  comment?: ApiComment[] | boolean;
  comments?: ApiComment[] | boolean;
  user?: ApiUser;
}

interface ApiCommentData {
  data?: ApiComment[];
  comments?: ApiComment[];
  comment?: ApiComment;
  max_id?: number | string;
  max_id_str?: string;
  max_id_type?: number | string;
}

interface ApiReplyEnvelope {
  data?: ApiCommentData | ApiComment[];
  max_id?: number | string;
  max_id_str?: string;
  max_id_type?: number | string;
}

interface ApiCommentEnvelope {
  data?: ApiCommentData;
}

interface ApiDirectCommentEnvelope {
  data?: ApiComment;
}

interface ApiBasicCommentEnvelope {
  data?: ApiComment[];
}

export class WeiboCommentParser {
  static parseComments(content: string): PageResult<WeiboComment> {
    const envelope: ApiCommentEnvelope = WeiboJson.parse<ApiCommentEnvelope>(content);
    if (!Array.isArray(envelope.data?.comments) && !Array.isArray(envelope.data?.data)) {
      throw new Error('comment list missing');
    }
    const comments: ApiComment[] = envelope.data?.comments ?? envelope.data?.data ?? [];
    const items: WeiboComment[] = WeiboCommentParser.toComments(comments);
    if (comments.length > 0 && items.length === 0) { throw new Error('comment identities missing'); }
    const id: string = WeiboJson.id(envelope.data?.max_id_str ?? envelope.data?.max_id);
    const cursor: string = CommentFlowCursor.encode(id, (envelope.data?.max_id_type ?? 0).toString());
    return new PageResult<WeiboComment>(items, cursor, cursor.length > 0);
  }

  static parseCommentReplies(content: string): PageResult<WeiboComment> {
    const envelope: ApiReplyEnvelope = WeiboJson.parse<ApiReplyEnvelope>(content);
    const payload: ApiCommentData | ApiComment[] | undefined = envelope.data;
    let comments: ApiComment[];
    let cursor: string;
    let cursorType: string;
    if (Array.isArray(payload)) {
      comments = payload;
      cursor = WeiboJson.id(envelope.max_id_str ?? envelope.max_id);
      cursorType = (envelope.max_id_type ?? 0).toString();
    } else if (payload !== undefined && (Array.isArray(payload.data) || Array.isArray(payload.comments))) {
      comments = payload.data ?? payload.comments ?? [];
      cursor = WeiboJson.id(payload.max_id_str ?? payload.max_id ?? envelope.max_id_str ?? envelope.max_id);
      cursorType = (payload.max_id_type ?? envelope.max_id_type ?? 0).toString();
    } else {
      throw new Error('missing reply list');
    }
    const items: WeiboComment[] = WeiboCommentParser.toComments(comments);
    if (comments.length > 0 && items.length === 0) { throw new Error('missing reply identities'); }
    const next: string = CommentReplyCursor.encode(cursor, cursorType);
    return new PageResult<WeiboComment>(items, next, next.length > 0);
  }

  static parseBasicComments(content: string, currentPage: number): PageResult<WeiboComment> {
    const directEnvelope: ApiBasicCommentEnvelope = WeiboJson.parse<ApiBasicCommentEnvelope>(content);
    const nestedEnvelope: ApiCommentEnvelope = directEnvelope as ApiCommentEnvelope;
    let comments: ApiComment[] = [];
    if (Array.isArray(directEnvelope.data)) {
      comments = directEnvelope.data;
    } else if (Array.isArray(nestedEnvelope.data?.data) || Array.isArray(nestedEnvelope.data?.comments)) {
      comments = nestedEnvelope.data?.data ?? nestedEnvelope.data?.comments ?? [];
    } else {
      throw new Error('basic comment list missing');
    }
    const items: WeiboComment[] = WeiboCommentParser.toComments(comments);
    const hasMore: boolean = comments.length > 0;
    const nextPage: string = hasMore ? (currentPage + 1).toString() : '';
    return new PageResult<WeiboComment>(items, nextPage, hasMore);
  }

  static parseCreatedComment(content: string): WeiboComment {
    const envelope: ApiCommentEnvelope = WeiboJson.parse<ApiCommentEnvelope>(content);
    const directEnvelope: ApiDirectCommentEnvelope = envelope as ApiDirectCommentEnvelope;
    const empty: ApiComment = {};
    let comment: ApiComment = envelope.data?.comment ?? empty;
    const comments: ApiComment[] = envelope.data?.comments ?? [];
    const data: ApiComment[] = envelope.data?.data ?? [];
    if (!comment.idstr && !comment.id && comments.length > 0) {
      comment = comments[0];
    }
    if (!comment.idstr && !comment.id && data.length > 0) {
      comment = data[0];
    }
    if (!comment.idstr && !comment.id && (directEnvelope.data?.id || directEnvelope.data?.idstr)) {
      comment = directEnvelope.data ?? empty;
    }
    return WeiboCommentParser.toComment(comment);
  }

  private static toComments(comments: ApiComment[], depth: number = 0): WeiboComment[] {
    return comments.map((item: ApiComment): WeiboComment => WeiboCommentParser.toComment(item, depth))
      .filter((item: WeiboComment): boolean => item.id.length > 0);
  }

  private static toComment(raw: ApiComment, depth: number = 0): WeiboComment {
    const comment: WeiboComment = new WeiboComment();
    comment.id = WeiboJson.id(raw.idstr ?? raw.id);
    const emptyUser: ApiUser = {};
    comment.user = WeiboUserParser.toUser(raw.user ?? emptyUser);
    const commentContent: SocialTextContent = SocialTextParser.parse(raw.text_raw ?? '', raw.text ?? '');
    comment.text = commentContent.text;
    comment.textEntities = commentContent.entities;
    comment.createdAt = raw.created_at ?? '';
    comment.likesCount = raw.like_counts ?? raw.like_count ?? 0;
    const replies: ApiComment[] = WeiboCommentParser.childComments(raw);
    comment.replyCount = raw.total_number ?? replies.length;
    comment.replies = depth < 8 ? WeiboCommentParser.toComments(replies, depth + 1) : [];
    return comment;
  }

  private static childComments(raw: ApiComment): ApiComment[] {
    if (raw.comments instanceof Array) {
      return raw.comments;
    }
    if (raw.comment instanceof Array) {
      return raw.comment;
    }
    return [];
  }
}
