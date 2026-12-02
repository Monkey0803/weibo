/** 动图请求、等待队列和解码内存的独立预算。 */
export class AnimatedImageLimits {
  static readonly MAX_BYTES: number = 20 * 1024 * 1024;
  static readonly CONCURRENT_LOADS: number = 2;
  static readonly WAITING_LOADS: number = 32;
  static readonly DECODED_BYTES: number = 24 * 1024 * 1024;
}
