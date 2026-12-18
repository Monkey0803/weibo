@ObservedV2
export class AppVisibility {
  @Trace foreground: boolean = true;
}
export const appVisibility: AppVisibility = new AppVisibility();
