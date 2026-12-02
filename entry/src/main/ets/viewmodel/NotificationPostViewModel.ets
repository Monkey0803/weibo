import { ApiFailureKind, Result, WeiboPost } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';
import { WeiboSession } from '../service/WeiboSession';

export interface NotificationPostRepository {
  postDetail(postId: string): Promise<Result<WeiboPost>>;
}

@ObservedV2
export class NotificationPostViewModel {
  @Trace openingPostId: string = '';
  private sequence: number = 0;
  private readonly repository: NotificationPostRepository;
  constructor(repository: NotificationPostRepository = weiboRepository) { this.repository = repository; }

  invalidate(): void { this.sequence++; this.openingPostId = ''; }

  async open(postId: string): Promise<Result<WeiboPost>> {
    if (postId.length === 0 || this.openingPostId.length > 0) { return Result.fail<WeiboPost>(''); }
    const sequence: number = ++this.sequence;
    const generation: number = WeiboSession.generation();
    this.openingPostId = postId;
    try {
      const result: Result<WeiboPost> = await this.repository.postDetail(postId);
      return sequence === this.sequence && generation === WeiboSession.generation() ? result :
        Result.fail<WeiboPost>('', true, ApiFailureKind.AUTH_EXPIRED);
    } finally {
      if (sequence === this.sequence) { this.openingPostId = ''; }
    }
  }
}
