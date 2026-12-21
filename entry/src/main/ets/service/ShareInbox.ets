import { Want } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { ComposeTextEditing } from './ComposeTextEditing';

export class SharedRecordReader {
  async read(want: Want): Promise<systemShare.SharedRecord[]> {
    try {
      const data = await systemShare.getSharedData(want);
      return data.getRecords();
    } catch (error) {
      console.error('ShareInbox.read failed');
      throw error as Error;
    }
  }
}

/** One pending external text, kept in memory only. The editor explicitly accepts it. */
@ObservedV2
export class ShareInbox {
  @Trace text: string = '';
  @Trace rejected: boolean = false;
  @Trace editorOpen: boolean = false;
  private sequence: number = 0;

  private readonly reader: SharedRecordReader;

  constructor(reader: SharedRecordReader = new SharedRecordReader()) {
    this.reader = reader;
  }

  static extract(records: systemShare.SharedRecord[]): string {
    if (records.length !== 1) { return ''; }
    const item = records[0];
    const text = item.content?.trim() ?? '';
    if (!text || text.length > ComposeTextEditing.MAX_LENGTH || text.includes('\u0000')) { return ''; }
    if (item.utd === uniformTypeDescriptor.UniformDataType.HYPERLINK) {
      return /^https?:\/\/[^\s/?#]+(?:[/?#][^\s]*)?$/i.test(text) ? text : '';
    }
    return item.utd === uniformTypeDescriptor.UniformDataType.TEXT ||
      item.utd === uniformTypeDescriptor.UniformDataType.PLAIN_TEXT ? text : '';
  }

  clear(): void {
    this.sequence++;
    this.text = '';
    this.rejected = false;
  }

  async receive(want: Want): Promise<void> {
    if (want.action !== 'ohos.want.action.sendData') { return; }
    this.clear();
    const sequence = this.sequence;
    try {
      const records = await this.reader.read(want);
      if (sequence !== this.sequence) { return; }
      this.text = ShareInbox.extract(records);
      this.rejected = !this.text;
    } catch (_) {
      if (sequence === this.sequence) { this.rejected = true; }
    }
  }
}

export const shareInbox = new ShareInbox();
