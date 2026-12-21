import { common } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { ComposeDraft, ComposeDraftStorage } from '../model/ComposeDraft';
import { ComposeMediaAttachment, ComposeMediaPolicy } from '../model/ComposeMediaModels';
import { UserContentLimits } from '../common/constants/UserContentLimits';

interface ComposeDraftImageRecord { id: string; fileName: string; contentType: string; }
interface ComposeDraftRecord { version: number; text: string; updatedAt: number; images: ComposeDraftImageRecord[]; }

/** One draft per account. Only owned file names are persisted; uploads and credentials never are. */
export class ComposeDraftStore implements ComposeDraftStorage {
  private directory: string = '';
  private cacheDirectory: string = '';

  initialize(context: common.Context): void {
    this.directory = context.filesDir + '/compose-drafts';
    this.cacheDirectory = context.cacheDir;
    try { if (!fileIo.accessSync(this.directory)) { fileIo.mkdirSync(this.directory); } }
    catch (_) { this.directory = ''; }
  }

  private accountDirectory(accountId: string): string {
    if (this.directory.length === 0 || !/^[a-zA-Z0-9_-]+$/.test(accountId)) { throw new Error('Draft unavailable'); }
    return this.directory + '/' + accountId;
  }

  private validName(name: string): boolean { return /^compose_[a-zA-Z0-9_.-]+$/.test(name); }

  load(accountId: string): ComposeDraft {
    try {
      const draft: ComposeDraft = new ComposeDraft();
      const directory: string = this.accountDirectory(accountId);
      if (!fileIo.accessSync(directory + '/draft.json')) { return draft; }
      const record: ComposeDraftRecord = JSON.parse(fileIo.readTextSync(directory + '/draft.json')) as ComposeDraftRecord;
      if (record.version !== 1 || typeof record.text !== 'string' || !Array.isArray(record.images) ||
        record.images.length > ComposeMediaPolicy.MAX_IMAGE_COUNT) { throw new Error('Invalid draft'); }
      draft.text = record.text;
      record.images.forEach((image: ComposeDraftImageRecord): void => {
        try {
          if (!this.validName(image.fileName) || !fileIo.accessSync(directory + '/' + image.fileName)) {
            draft.missingAttachmentCount++; return;
          }
          const target: string = this.cacheDirectory + '/' + image.fileName;
          fileIo.copyFileSync(directory + '/' + image.fileName, target);
          draft.attachments.push(new ComposeMediaAttachment(image.id, target, fileUri.getUriFromPath(target),
            image.fileName, image.contentType));
        } catch (_) { draft.missingAttachmentCount++; }
      });
      return draft;
    } catch (error) {
      console.error('ComposeDraftStore.load failed');
      throw error as Error;
    }
  }

  save(accountId: string, text: string, attachments: ComposeMediaAttachment[]): boolean {
    try {
      if (text.length === 0 && attachments.length === 0) { return this.clear(accountId); }
      if (attachments.length > ComposeMediaPolicy.MAX_IMAGE_COUNT) { return false; }
      const directory: string = this.accountDirectory(accountId);
      if (!fileIo.accessSync(directory)) {
        if (fileIo.listFileSync(this.directory).length >= UserContentLimits.MAX_DRAFT_ACCOUNTS) { return false; }
        fileIo.mkdirSync(directory);
      }
      const images: ComposeDraftImageRecord[] = [];
      attachments.forEach((image: ComposeMediaAttachment): void => {
        if (!this.validName(image.fileName) || fileIo.statSync(image.path).size > UserContentLimits.MAX_DRAFT_IMAGE_BYTES) {
          throw new Error('Invalid draft attachment');
        }
        const target: string = directory + '/' + image.fileName;
        if (!fileIo.accessSync(target)) { fileIo.copyFileSync(image.path, target); }
        images.push({ id: image.id, fileName: image.fileName, contentType: image.contentType });
      });
      const record: ComposeDraftRecord = { version: 1, text: text, updatedAt: Date.now(), images: images };
      const temporary: string = directory + '/draft.tmp';
      const file: fileIo.File = fileIo.openSync(temporary, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      try { fileIo.writeSync(file.fd, JSON.stringify(record)); fileIo.fsyncSync(file.fd); }
      finally { fileIo.closeSync(file); }
      fileIo.renameSync(temporary, directory + '/draft.json');
      fileIo.listFileSync(directory).forEach((name: string): void => {
        if (this.validName(name) && !images.some((image: ComposeDraftImageRecord): boolean => image.fileName === name)) {
          fileIo.unlinkSync(directory + '/' + name);
        }
      });
      return true;
    } catch (_) {
      try { this.removeUncommitted(this.accountDirectory(accountId)); } catch (_) {}
      return false;
    }
  }

  private removeUncommitted(directory: string): void {
    try {
      if (!fileIo.accessSync(directory)) { return; }
      const record: ComposeDraftRecord = fileIo.accessSync(directory + '/draft.json') ?
        JSON.parse(fileIo.readTextSync(directory + '/draft.json')) as ComposeDraftRecord :
        { version: 1, text: '', updatedAt: 0, images: [] };
      fileIo.listFileSync(directory).forEach((name: string): void => {
        if (name === 'draft.tmp' || this.validName(name) &&
          !record.images.some((image: ComposeDraftImageRecord): boolean => image.fileName === name)) {
          fileIo.unlinkSync(directory + '/' + name);
        }
      });
    } catch (error) {
      console.error('ComposeDraftStore.removeUncommitted failed');
      throw error as Error;
    }
  }

  clear(accountId: string): boolean {
    try {
      const directory: string = this.accountDirectory(accountId);
      if (fileIo.accessSync(directory + '/draft.json')) { fileIo.unlinkSync(directory + '/draft.json'); }
      try { if (fileIo.accessSync(directory)) { fileIo.rmdirSync(directory); } } catch (_) {}
      return true;
    } catch (_) { return false; }
  }
}
export const composeDraftStore: ComposeDraftStore = new ComposeDraftStore();
