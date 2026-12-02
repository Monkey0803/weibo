import { accountManager } from './AccountManager';
import { WeiboWriteOperation } from './WriteOperationGuard';
import { ApiFailureKind, Result, WeiboPost } from '../model/WeiboModels';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WeiboParser } from './WeiboParser';
import { WeiboSession } from './WeiboSession';
import { WeiboRequestPolicy, WeiboWriteRequest } from './WeiboRequestPolicy';
import { composeImageUploadService, ComposePreparedUploadImage } from './ComposeImageUploadService';
import { WeiboRepositoryContext } from './WeiboRepositoryContext';

const REPOSITORY_DOMAIN: number = 0x0000;
const REPOSITORY_TAG: string = 'WeiboRepo';

interface WeiboUploadedPicture {
  pid?: string;
}

interface WeiboPictureUploadEnvelope {
  pic?: WeiboUploadedPicture;
  pic_id?: string;
}

export interface WeiboUploadPreparation {
  prepare(filePath: string, fileName: string): Promise<ComposePreparedUploadImage>;
}

export class WeiboPublishRepository {
  private readonly context: WeiboRepositoryContext;

  private readonly uploadPreparation: WeiboUploadPreparation;

  constructor(context: WeiboRepositoryContext, uploadPreparation: WeiboUploadPreparation = composeImageUploadService) {
    this.context = context;
    this.uploadPreparation = uploadPreparation;
  }

  async uploadPicture(filePath: string, fileName: string, contentType: string): Promise<Result<string>> {
    const generation: number = WeiboSession.generation();
    let prepared: ComposePreparedUploadImage;
    try {
      prepared = await this.uploadPreparation.prepare(filePath, fileName);
    } catch (error) {
      hilog.error(REPOSITORY_DOMAIN, REPOSITORY_TAG,
        'request diagnostic: code=UPLOAD_PREPARE_FAILED operation=picture.upload');
      return Result.fail<string>('', false, ApiFailureKind.PARSE);
    }
    if (generation !== WeiboSession.generation()) {
      return Result.fail<string>('', true, ApiFailureKind.AUTH_EXPIRED);
    }
    const response: Result<string> = prepared.contentType === 'image/gif' ?
      await this.context.client.postDesktopPicture(prepared.bytes, prepared.contentType) :
      await this.context.client.postMobilePicture(prepared.bytes, prepared.fileName, prepared.contentType);
    if (!response.success || !response.data) {
      return Result.fail<string>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      const json: string = this.pictureUploadJson(response.data);
      const root: WeiboPictureUploadEnvelope = JSON.parse(json) as WeiboPictureUploadEnvelope;
      const desktopPictureId: string = this.desktopPictureId(json);
      const pictureId: string = root.pic_id ?? root.pic?.pid ?? desktopPictureId;
      return pictureId.length > 0 ? Result.ok<string>(pictureId) :
        this.context.parseFailure<string>('picture.upload', response.data);
    } catch (error) {
      return this.context.parseFailure<string>('picture.upload', response.data);
    }
  }

  private pictureUploadJson(content: string): string {
    const objectStart: number = content.indexOf('{');
    const objectEnd: number = content.lastIndexOf('}');
    return objectStart >= 0 && objectEnd >= objectStart ? content.substring(objectStart, objectEnd + 1) : content;
  }

  private desktopPictureId(content: string): string {
    try {
      const root: Record<string, Object> = JSON.parse(content) as Record<string, Object>;
      const data: Record<string, Object> = root['data'] as Record<string, Object>;
      const pictures: Record<string, Object> = data?.['pics'] as Record<string, Object>;
      const first: Record<string, Object> = pictures?.['pic_1'] as Record<string, Object>;
      return (first?.['pid'] as string) ?? '';
    } catch (error) {
      return '';
    }
  }

  async publish(text: string, pictureIds: string[] = []): Promise<Result<WeiboPost>> {
    const operation: WeiboWriteOperation = new WeiboWriteOperation(accountManager.activeUserId, 'publish', '', JSON.stringify([text, pictureIds]));
    return this.context.write<WeiboPost>(operation,
      (): Promise<Result<WeiboPost>> => this.publishCurrent(text, pictureIds));
  }

  private async publishCurrent(text: string, pictureIds: string[] = []): Promise<Result<WeiboPost>> {
    const request: WeiboWriteRequest = WeiboRequestPolicy.publish(text, pictureIds);
    const response: Result<string> = await this.context.client.post(
      WeiboSession.MOBILE_ORIGIN + request.path,
      request.body, request.referer);
    if (!response.success || !response.data) {
      return Result.fail<WeiboPost>(response.message, response.authRequired,
        response.success ? ApiFailureKind.PARSE : response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      const post: WeiboPost = WeiboParser.parseCreatedPost(response.data);
      return post.id.length > 0 ? Result.ok<WeiboPost>(post) :
        this.context.parseFailure<WeiboPost>('post.publish', response.data);
    } catch (error) {
      return this.context.parseFailure<WeiboPost>('post.publish', response.data);
    }
  }
}
