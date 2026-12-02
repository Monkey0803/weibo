/** 纯列表合并策略；不排序、不筛选、不修改对象或分页元数据。 */
export class ListMerge {
  /** 保留已有数组（含重复项），只追加新键；同键保留已有对象或新页第一个对象。 */
  static appendUnique<T>(current: T[], incoming: T[], keyOf: (item: T) => string): T[] {
    const merged: T[] = current.slice();
    const keys: Set<string> = new Set<string>();
    current.forEach((item: T): void => { keys.add(keyOf(item)); });
    incoming.forEach((item: T): void => {
      const key: string = keyOf(item);
      if (!keys.has(key)) {
        keys.add(key);
        merged.push(item);
      }
    });
    return merged;
  }

  /** 按 first → second 顺序整体去重；同键保留最先出现的对象。 */
  static concatUnique<T>(first: T[], second: T[], keyOf: (item: T) => string): T[] {
    return ListMerge.appendUnique<T>([], first.concat(second), keyOf);
  }
}
