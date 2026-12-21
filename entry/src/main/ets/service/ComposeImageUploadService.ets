import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';

const MAX_UPLOAD_SIDE: number = 2048;
const MAX_ANIMATED_SIDE: number = 960;
const RETRY_ANIMATED_SIDE: number = 640;
const FINAL_ANIMATED_SIDE: number = 400;
const MAX_UPLOAD_BYTES: number = 4 * 1024 * 1024;
const MAX_ANIMATED_BYTES: number = 20 * 1024 * 1024;
const ANIMATED_MEMORY_BUDGET: number = 64 * 1024 * 1024;

export class ComposePreparedUploadImage {
  readonly bytes: ArrayBuffer;
  readonly fileName: string;
  readonly contentType: string;

  constructor(bytes: ArrayBuffer, fileName: string, contentType: string) {
    this.bytes = bytes;
    this.fileName = fileName;
    this.contentType = contentType;
  }
}

export class ComposeImageUploadService {
  async prepare(filePath: string, fileName: string): Promise<ComposePreparedUploadImage> {
    try {
      const source: image.ImageSource = image.createImageSource(filePath);
      const packer: image.ImagePacker = image.createImagePacker();
      try {
        const info: image.ImageInfo = await source.getImageInfo();
        const frameCount: number = await source.getFrameCount();
        if (frameCount > 1) {
          const originalGif: ArrayBuffer | undefined = this.readOriginalGif(filePath, info);
          if (originalGif) {
            return new ComposePreparedUploadImage(
              originalGif, this.replaceExtension(fileName, 'gif'), 'image/gif');
          }
          return await this.prepareAnimated(source, packer, info, frameCount, fileName);
        }
        return await this.prepareStatic(source, packer, info, fileName);
      } finally {
        await packer.release();
        await source.release();
      }
    } catch (error) {
      console.error('ComposeImageUploadService.prepare failed');
      throw error as Error;
    }
  }

  private async prepareStatic(source: image.ImageSource, packer: image.ImagePacker,
    info: image.ImageInfo, fileName: string): Promise<ComposePreparedUploadImage> {
    try {
      const scale: number = Math.min(1, MAX_UPLOAD_SIDE / Math.max(info.size.width, info.size.height));
      const options: image.DecodingOptions = {
        desiredSize: this.scaledSize(info.size, scale),
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888
      };
      const pixelMap: image.PixelMap = await source.createPixelMap(options);
      try {
        let bytes: ArrayBuffer = await packer.packToData(pixelMap, {
          format: 'image/jpeg', quality: 85, bufferSize: 8 * 1024 * 1024
        });
        if (bytes.byteLength > MAX_UPLOAD_BYTES) {
          bytes = await packer.packToData(pixelMap, {
            format: 'image/jpeg', quality: 65, bufferSize: 8 * 1024 * 1024
          });
        }
        return new ComposePreparedUploadImage(bytes, this.replaceExtension(fileName, 'jpg'), 'image/jpeg');
      } finally {
        await pixelMap.release();
      }
    } catch (error) {
      console.error('ComposeImageUploadService.prepareStatic failed');
      throw error as Error;
    }
  }

  private async prepareAnimated(source: image.ImageSource, packer: image.ImagePacker,
    info: image.ImageInfo, frameCount: number, fileName: string): Promise<ComposePreparedUploadImage> {
    try {
      const sourceDelays: number[] = await source.getDelayTimeList();
      let sourceDisposals: number[] = [];
      try {
        sourceDisposals = await source.getDisposalTypeList();
      } catch (error) {
        sourceDisposals = [];
      }
      let bytes: ArrayBuffer = await this.packAnimated(source, packer, info, frameCount,
        sourceDelays, sourceDisposals, MAX_ANIMATED_SIDE);
      if (bytes.byteLength > MAX_UPLOAD_BYTES) {
        bytes = await this.packAnimated(source, packer, info, frameCount,
          sourceDelays, sourceDisposals, RETRY_ANIMATED_SIDE);
      }
      if (bytes.byteLength > MAX_UPLOAD_BYTES) {
        bytes = await this.packAnimated(source, packer, info, frameCount,
          sourceDelays, sourceDisposals, FINAL_ANIMATED_SIDE);
      }
      return new ComposePreparedUploadImage(bytes, this.replaceExtension(fileName, 'gif'), 'image/gif');
    } catch (error) {
      console.error('ComposeImageUploadService.prepareAnimated failed');
      throw error as Error;
    }
  }

  private async packAnimated(source: image.ImageSource, packer: image.ImagePacker,
    info: image.ImageInfo, frameCount: number, sourceDelays: number[], sourceDisposals: number[],
    maxSide: number): Promise<ArrayBuffer> {
    try {
      const originalPixels: number = Math.max(1, info.size.width * info.size.height);
      const sideScale: number = Math.min(1, maxSide / Math.max(info.size.width, info.size.height));
      const memoryScale: number = Math.sqrt(ANIMATED_MEMORY_BUDGET / Math.max(1,
        frameCount * 4 * originalPixels));
      const scale: number = Math.min(sideScale, memoryScale);
      const frames: image.PixelMap[] = await source.createPixelMapList({
        desiredSize: this.scaledSize(info.size, scale),
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888
      });
      try {
        const delays: number[] = [];
        const disposals: number[] = [];
        for (let index: number = 0; index < frames.length; index += 1) {
          const delayMs: number = sourceDelays[index] ?? sourceDelays[sourceDelays.length - 1] ?? 100;
          delays.push(Math.max(1, Math.round(delayMs / 10)));
          disposals.push(sourceDisposals[index] ?? sourceDisposals[sourceDisposals.length - 1] ?? 0);
        }
        return await packer.packToDataFromPixelmapSequence(frames, {
          frameCount: frames.length,
          delayTimeList: delays,
          disposalTypes: disposals,
          loopCount: 0
        });
      } finally {
        for (let index: number = 0; index < frames.length; index += 1) {
          await frames[index].release();
        }
      }
    } catch (error) {
      console.error('ComposeImageUploadService.packAnimated failed');
      throw error as Error;
    }
  }

  private scaledSize(original: image.Size, scale: number): image.Size {
    return {
      width: Math.max(1, Math.round(original.width * scale)),
      height: Math.max(1, Math.round(original.height * scale))
    };
  }

  private readOriginalGif(filePath: string, info: image.ImageInfo): ArrayBuffer | undefined {
    try {
      const stat: fileIo.Stat = fileIo.statSync(filePath);
      if (stat.size <= 0 || stat.size > MAX_ANIMATED_BYTES ||
        Math.max(info.size.width, info.size.height) > MAX_ANIMATED_SIDE) {
        return undefined;
      }
      const file: fileIo.File = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY);
      try {
        const bytes: ArrayBuffer = new ArrayBuffer(stat.size);
        const readLength: number = fileIo.readSync(file.fd, bytes);
        const header: Uint8Array = new Uint8Array(bytes, 0, Math.min(3, readLength));
        if (readLength !== stat.size || header.length < 3 ||
          header[0] !== 0x47 || header[1] !== 0x49 || header[2] !== 0x46) {
          return undefined;
        }
        return bytes;
      } finally {
        fileIo.closeSync(file);
      }
    } catch (error) {
      console.error('ComposeImageUploadService.readOriginalGif failed');
      throw error as Error;
    }
  }

  private replaceExtension(fileName: string, extension: string): string {
    return fileName.replace(/\.[^.]+$/, '') + '.' + extension;
  }
}

export const composeImageUploadService: ComposeImageUploadService = new ComposeImageUploadService();
