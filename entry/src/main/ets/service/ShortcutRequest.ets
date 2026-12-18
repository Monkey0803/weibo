import { Want } from '@kit.AbilityKit';
import { RouterConstants } from '../common/constants/RouterConstants';

@ObservedV2
export class ShortcutRequest {
  @Trace destination: string = '';

  receive(want: Want): void {
    const key = want.parameters?.['weilanShortcut'];
    if (key === 'trends') { this.destination = RouterConstants.PAGE_HOT_SEARCH; }
    if (key === 'reading') { this.destination = RouterConstants.PAGE_SETTINGS_PRIVACY; }
  }
}

export const shortcutRequest = new ShortcutRequest();
