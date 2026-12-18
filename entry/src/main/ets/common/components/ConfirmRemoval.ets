import { UIContext } from '@kit.ArkUI';

export function confirmRemoval(context: UIContext, title: Resource, message: Resource, label: Resource,
  action: () => void): void {
  let handled = false;
  context.showAlertDialog({
    title: title, message: message,
    primaryButton: { value: $r('app.string.action_cancel'), action: (): void => { handled = true; } },
    secondaryButton: { value: label, action: (): void => {
      if (handled) { return; }
      handled = true;
      action();
    } }
  });
}
