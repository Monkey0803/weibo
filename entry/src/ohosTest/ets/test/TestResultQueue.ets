import { Result } from '../../../main/ets/model/WeiboModels';

/** 仅用于测试：显式决定响应完成顺序，不使用网络或定时等待。 */
export class TestPendingResult<T> {
  readonly response: Promise<Result<T>>;
  private complete: (result: Result<T>) => void = (_result: Result<T>): void => {};

  constructor() {
    this.response = new Promise<Result<T>>((resolve: (result: Result<T>) => void): void => {
      this.complete = resolve;
    });
  }

  finish(result: Result<T>): void {
    this.complete(result);
  }
}

export class TestResultQueue<T> {
  private readonly responses: Promise<Result<T>>[] = [];

  enqueue(result: Result<T>): void {
    this.responses.push(Promise.resolve<Result<T>>(result));
  }

  defer(): TestPendingResult<T> {
    const pending: TestPendingResult<T> = new TestPendingResult<T>();
    this.responses.push(pending.response);
    return pending;
  }

  next(): Promise<Result<T>> {
    const response: Promise<Result<T>> | undefined = this.responses.shift();
    return response === undefined ? Promise.resolve<Result<T>>(Result.fail<T>('missing test response')) : response;
  }
}
