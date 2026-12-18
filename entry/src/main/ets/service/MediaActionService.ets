import { MediaCacheRegistry } from './MediaCacheRegistry';
import { MediaTransfer } from './MediaTransfer';
import { MediaActionKind, MediaActionResult, MediaActionStage } from './MediaActionPolicy';
import { MediaUrlPolicy } from './MediaUrlPolicy';
import { common } from '@kit.AbilityKit';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { systemShare } from '@kit.ShareKit';
import { WeiboSession } from './WeiboSession';

export { MediaActionKind, MediaActionPolicy, MediaActionResult, MediaActionStage } from './MediaActionPolicy';

const SHARE_DISMISS_GRACE_MS: number = 5 * 60 * 1000;

@ObservedV2
export class MediaActionController {
  @Trace stage: MediaActionStage = MediaActionStage.IDLE;
  @Trace receivedBytes: number = 0;
  @Trace totalBytes: number = 0;
  @Trace errorMessage: string = '';
  @Trace saving: boolean = false;
  private revision: number = 0;
  private transfer: MediaTransfer | undefined = undefined;

  busy(): boolean {
    return this.saving || this.stage === MediaActionStage.CONNECTING || this.stage === MediaActionStage.DOWNLOADING;
  }

  progressPercent(): number {
    if (this.totalBytes <= 0) {
      return 0;
    }
    return Math.min(100, Math.floor(this.receivedBytes * 100 / this.totalBytes));
  }

  cancel(): void {
    this.revision++;
    this.transfer?.cancel();
  }

  version(): number { return this.revision; }

  reset(): void {
    this.stage = MediaActionStage.IDLE;
    this.receivedBytes = 0;
    this.totalBytes = 0;
    this.errorMessage = '';
  }

  async download(context: common.UIAbilityContext, url: string, kind: MediaActionKind): Promise<MediaActionResult> {
    this.transfer?.cancel();
    this.reset();
    if (MediaUrlPolicy.https(url).length === 0) {
      this.stage = MediaActionStage.FAILED;
      this.errorMessage = 'invalid-url';
      return new MediaActionResult(false, false, '', '', this.errorMessage);
    }
    const transfer: MediaTransfer = new MediaTransfer();
    this.transfer = transfer;
    const result: MediaActionResult = await transfer.run(context, url, kind,
      (stage: MediaActionStage, received: number, total: number): void => {
        if (this.transfer !== transfer) {
          return;
        }
        this.stage = stage;
        this.receivedBytes = received;
        this.totalBytes = total;
      });
    if (this.transfer === transfer) {
      this.transfer = undefined;
      if (result.success || result.cancelled) {
        this.reset();
      } else {
        this.stage = MediaActionStage.FAILED;
        this.errorMessage = result.message;
      }
    }
    return result;
  }
}

export class MediaActionService {
  async save(context: common.UIAbilityContext, controller: MediaActionController, url: string,
    kind: MediaActionKind): Promise<MediaActionResult> {
    return this.saveItems(context, controller, [url], kind);
  }

  async saveItems(context: common.UIAbilityContext, controller: MediaActionController, urls: string[],
    kind: MediaActionKind): Promise<MediaActionResult> {
    if (controller.busy() || !urls.length) { return new MediaActionResult(false, true); }
    const generation = WeiboSession.generation();
    const version = controller.version();
    const current = (): boolean => generation === WeiboSession.generation() && version === controller.version();
    const unique = Array.from(new Set<string>(urls));
    let saved = 0;
    controller.saving = true;
    try {
      // Limit temporary file use and let the system request consent for each group.
      for (let start = 0; start < unique.length; start += MediaCacheRegistry.batchSize()) {
        const group = unique.slice(start, start + MediaCacheRegistry.batchSize());
        const files: MediaActionResult[] = [];
        try {
          for (const url of group) {
            if (!current()) { return new MediaActionResult(false, true, '', '', '', saved); }
            const result = await controller.download(context, url, kind);
            if (!result.success) { return new MediaActionResult(false, result.cancelled, '', '', result.message, saved); }
            files.push(result);
          }
          if (!current()) { return new MediaActionResult(false, true, '', '', '', saved); }
          const helper = photoAccessHelper.getPhotoAccessHelper(context);
          try {
            const configs = files.map((file: MediaActionResult): photoAccessHelper.PhotoCreationConfig => {
              const dot = file.fileName.lastIndexOf('.');
              return { title: file.fileName.substring(0, dot), fileNameExtension: file.fileName.substring(dot + 1),
                photoType: kind === MediaActionKind.IMAGE ? photoAccessHelper.PhotoType.IMAGE : photoAccessHelper.PhotoType.VIDEO };
            });
            const targets = await helper.showAssetsCreationDialog(
              files.map((file: MediaActionResult): string => fileUri.getUriFromPath(file.path)), configs);
            if (!targets.length || !current()) { return new MediaActionResult(false, true, '', '', '', saved); }
            if (targets.length !== files.length) { return new MediaActionResult(false, false, '', '', 'gallery', saved); }
            for (let i = 0; i < targets.length; i++) {
              if (!current()) { return new MediaActionResult(false, true, '', '', '', saved); }
              const source = await fs.open(files[i].path, fs.OpenMode.READ_ONLY);
              try {
                const target = await fs.open(targets[i], fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
                try {
                  if (!current()) { return new MediaActionResult(false, true, '', '', '', saved); }
                  await fs.copyFile(source.fd, target.fd);
                  saved++;
                } finally { await fs.close(target); }
              } finally { await fs.close(source); }
            }
          } finally { await helper.release(); }
        } finally {
          files.forEach((file: MediaActionResult): void => this.remove(file.path));
        }
      }
      return new MediaActionResult(true, false, '', '', '', saved);
    } catch (_) {
      return new MediaActionResult(false, false, '', '', 'gallery', saved);
    } finally {
      controller.saving = false;
    }
  }

  async share(context: common.UIAbilityContext, controller: MediaActionController, url: string,
    kind: MediaActionKind): Promise<MediaActionResult> {
    if (controller.busy()) { return new MediaActionResult(false, true); }
    const download: MediaActionResult = await controller.download(context, url, kind);
    if (!download.success) {
      return download;
    }
    try {
      const record: systemShare.SharedRecord = {
        utd: kind === MediaActionKind.IMAGE
          ? uniformTypeDescriptor.UniformDataType.IMAGE : uniformTypeDescriptor.UniformDataType.VIDEO,
        uri: fileUri.getUriFromPath(download.path),
        title: download.fileName
      };
      const data: systemShare.SharedData = new systemShare.SharedData(record);
      const shareController: systemShare.ShareController = new systemShare.ShareController(data);
      let dismissTimer: number = -1;
      const onCompleted = (_result: systemShare.ShareOperationResult): void => {
        if (dismissTimer >= 0) {
          clearTimeout(dismissTimer);
          dismissTimer = -1;
        }
        this.remove(download.path);
        try {
          shareController.off('shareCompleted', onCompleted);
          shareController.off('dismiss', onDismissed);
        } catch (error) {
        }
      };
      const onDismissed = (): void => {
        if (dismissTimer >= 0) {
          return;
        }
        // 面板关闭可能早于接收方读取完成，保留宽限期并继续监听 shareCompleted。
        dismissTimer = setTimeout((): void => {
          MediaCacheRegistry.release(download.path);
          try {
            shareController.off('shareCompleted', onCompleted);
            shareController.off('dismiss', onDismissed);
          } catch (error) {
          }
          dismissTimer = -1;
        }, SHARE_DISMISS_GRACE_MS);
      };
      shareController.on('shareCompleted', onCompleted);
      shareController.on('dismiss', onDismissed);
      try {
        await shareController.show(context, {
          selectionMode: systemShare.SelectionMode.SINGLE,
          previewMode: systemShare.SharePreviewMode.DEFAULT
        });
      } catch (error) {
        if (dismissTimer >= 0) {
          clearTimeout(dismissTimer);
          dismissTimer = -1;
        }
        shareController.off('shareCompleted', onCompleted);
        shareController.off('dismiss', onDismissed);
        this.remove(download.path);
        return new MediaActionResult(false, false, '', '', 'share');
      }
      return new MediaActionResult(true);
    } catch (error) {
      this.remove(download.path);
      return new MediaActionResult(false, false, '', '', 'share');
    }
  }

  private remove(path: string): void {
    if (path.length === 0) {
      return;
    }
    try {
      fs.unlinkSync(path);
    } catch (error) {
    }
    MediaCacheRegistry.release(path);
  }
}

export const mediaActionService: MediaActionService = new MediaActionService();
