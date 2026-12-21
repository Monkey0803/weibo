import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { Hypium } from '@ohos/hypium';
import { NativeTestRunGate, NativeTestScreenOn, NativeTestWindowLease } from '../testrunner/NativeTestRunGate';
import testsuite from '../test/List.test';

const ON_DESTROY_ERROR: number = -2;
const STARTUP_TIMEOUT_MS: number = 15000;

class TestScreenOnWindow implements NativeTestScreenOn {
  private readonly target: window.Window;
  constructor(target: window.Window) { this.target = target; }
  setWindowKeepScreenOn(keep: boolean): Promise<void> {
    try {
      return this.target.setWindowKeepScreenOn(keep);
    } catch (error) {
      console.error('TestAbility.setWindowKeepScreenOn failed');
      throw error as Error;
    }
  }
}

export default class TestAbility extends UIAbility {
  abilityDelegator: abilityDelegatorRegistry.AbilityDelegator;
  private readonly gate: NativeTestRunGate = new NativeTestRunGate();
  private startupTimer: number | undefined = undefined;
  private testStage: window.WindowStage | undefined = undefined;
  private windowLease: NativeTestWindowLease | undefined = undefined;
  private readonly stageListener: (event: window.WindowStageEventType) => void =
    (event: window.WindowStageEventType): void => {
      if (event === window.WindowStageEventType.SHOWN) { this.startWhenReady(this.gate.shown()); }
      else if (event === window.WindowStageEventType.HIDDEN) { this.gate.hidden(); }
    };

  constructor() {
    super();
    this.abilityDelegator = abilityDelegatorRegistry.getAbilityDelegator();
  }

  onCreate(_want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, 'testTag', 'waiting for test content and SHOWN window; unlock device before running');
    this.startupTimer = setTimeout((): void => {
      this.fail('TestAbility startup timed out; unlock device and keep the test window visible. ' + this.gate.diagnostic());
    }, STARTUP_TIMEOUT_MS);
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    try {
      this.testStage = stage;
      const lease: NativeTestWindowLease = new NativeTestWindowLease();
      this.windowLease = lease;
      stage.on('windowStageEvent', this.stageListener);
      stage.loadContent('testability/pages/Index', (err): void => {
        if (this.testStage !== stage) { return; }
        if (err.code) {
          this.fail('TestAbility loadContent failed: ' + err.code.toString());
          return;
        }
        this.prepareWindow(stage, lease);
      });
    } catch (error) {
      console.error('TestAbility.onWindowStageCreate failed');
      throw error as Error;
    }
  }

  private async prepareWindow(stage: window.WindowStage, lease: NativeTestWindowLease): Promise<void> {
    if (this.testStage !== stage) { return; }
    const ready: boolean = await lease.prepare((): NativeTestScreenOn => new TestScreenOnWindow(stage.getMainWindowSync()));
    if (this.testStage !== stage) { return; }
    if (!ready) { this.fail('TestAbility window preparation failed; unlock device before running'); return; }
    this.startWhenReady(this.gate.contentReady());
  }

  private startWhenReady(ready: boolean): void {
    if (!ready) { return; }
    this.clearStartupTimer();
    hilog.info(0x0000, 'testTag', 'start run testcase: content loaded and test window SHOWN');
    Hypium.hypiumTest(this.abilityDelegator, abilityDelegatorRegistry.getArguments(), testsuite);
  }

  private fail(message: string): void {
    this.clearStartupTimer();
    if (this.gate.close()) { this.abilityDelegator.finishTest(message, ON_DESTROY_ERROR, (): void => {}); }
  }

  private clearStartupTimer(): void {
    if (this.startupTimer !== undefined) { clearTimeout(this.startupTimer); this.startupTimer = undefined; }
  }

  onWindowStageDestroy(): void {
    this.releaseWindow();
    this.fail('TestAbility window destroyed; unlock device and keep the test window visible. ' + this.gate.diagnostic());
  }

  onDestroy(): void {
    this.releaseWindow();
    const message: string = this.gate.started ? 'TestAbility onDestroy unexpectedly!' :
      'TestAbility destroyed before ready; unlock device before running. ' + this.gate.diagnostic();
    this.fail(message);
  }

  private releaseWindow(): void {
    this.clearStartupTimer();
    const stage: window.WindowStage | undefined = this.testStage;
    this.testStage = undefined;
    if (stage !== undefined) {
      try { stage.off('windowStageEvent', this.stageListener); } catch (_err) {}
    }
    const lease: NativeTestWindowLease | undefined = this.windowLease;
    this.windowLease = undefined;
    lease?.release();
  }
}
