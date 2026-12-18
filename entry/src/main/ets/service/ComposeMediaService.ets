import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { ComposeMediaAttachment, ComposeMediaPickResult } from '../model/ComposeMediaModels';

export class ComposeMediaService {
  private nextFileId: number = 0;

  async pickImages(context: common.Context, maxSelectNumber: number): Promise<ComposeMediaPickResult> {
    if (maxSelectNumber <= 0) {
      return new ComposeMediaPickResult();
    }
    try {
      const options: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = maxSelectNumber;
      const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const result: photoAccessHelper.PhotoSelectResult = await picker.select(options);
      const attachments: ComposeMediaAttachment[] = [];
      let failedCount: number = 0;
      for (let index: number = 0; index < result.photoUris.length; index += 1) {
        const attachment: ComposeMediaAttachment | undefined =
          await this.copyToCache(context, result.photoUris[index]);
        if (attachment) {
          attachments.push(attachment);
        } else {
          failedCount += 1;
        }
      }
      return new ComposeMediaPickResult(attachments, failedCount);
    } catch (error) {
      const businessError: BusinessError = error as BusinessError;
      console.error('ComposeMediaService.pickImages failed: ' + businessError.code.toString());
      return new ComposeMediaPickResult([], 1);
    }
  }

  remove(attachment: ComposeMediaAttachment): void {
    try {
      fileIo.unlinkSync(attachment.path);
    } catch (error) {
    }
  }

  removeAll(attachments: ComposeMediaAttachment[]): void {
    attachments.forEach((attachment: ComposeMediaAttachment) => this.remove(attachment));
  }

  private async copyToCache(context: common.Context, uri: string): Promise<ComposeMediaAttachment | undefined> {
    const extension: string = this.extensionForUri(uri);
    const id: string = Date.now().toString() + '-' + this.nextFileId.toString();
    this.nextFileId += 1;
    const fileName: string = 'compose_' + id + '.' + extension;
    const target: string = context.cacheDir + '/' + fileName;
    try {
      const source: fileIo.File = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      try {
        const destination: fileIo.File = await fileIo.open(target,
          fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
        try {
          await fileIo.copyFile(source.fd, destination.fd);
        } finally {
          await fileIo.close(destination);
        }
      } finally {
        await fileIo.close(source);
      }
      return new ComposeMediaAttachment(id, target, fileUri.getUriFromPath(target), fileName,
        this.contentTypeForExtension(extension));
    } catch (error) {
      try {
        await fileIo.unlink(target);
      } catch (cleanupError) {
      }
      return undefined;
    }
  }

  private extensionForUri(uri: string): string {
    const queryIndex: number = uri.indexOf('?');
    const cleanUri: string = queryIndex >= 0 ? uri.substring(0, queryIndex) : uri;
    const dotIndex: number = cleanUri.lastIndexOf('.');
    if (dotIndex < 0 || dotIndex === cleanUri.length - 1) {
      return 'jpg';
    }
    const extension: string = cleanUri.substring(dotIndex + 1).toLowerCase();
    return /^[a-z0-9]{2,5}$/.test(extension) ? extension : 'jpg';
  }

  private contentTypeForExtension(extension: string): string {
    if (extension === 'png') {
      return 'image/png';
    }
    if (extension === 'gif') {
      return 'image/gif';
    }
    if (extension === 'webp') {
      return 'image/webp';
    }
    if (extension === 'heic' || extension === 'heif') {
      return 'image/heic';
    }
    return 'image/jpeg';
  }
}

export const composeMediaService: ComposeMediaService = new ComposeMediaService();
