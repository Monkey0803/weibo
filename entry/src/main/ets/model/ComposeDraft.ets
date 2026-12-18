import { ComposeMediaAttachment } from './ComposeMediaModels';

export class ComposeDraft {
  text: string = '';
  missingAttachmentCount: number = 0;
  attachments: ComposeMediaAttachment[] = [];
}

export interface ComposeDraftStorage {
  load(accountId: string): ComposeDraft;
  save(accountId: string, text: string, attachments: ComposeMediaAttachment[]): boolean;
  clear(accountId: string): boolean;
}

/** The shell delegates back presses to the mounted editor; no independent navigation stack. */
export class ComposeExitController {
  onBack: () => boolean = (): boolean => false;
}
