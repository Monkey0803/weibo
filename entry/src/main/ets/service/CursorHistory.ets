/** One instance per timeline, reset with the first page. Empty page-number cursors are handled by callers. */
export class CursorHistory {
  private readonly seen: Set<string> = new Set<string>();

  reset(): void { this.seen.clear(); }

  advance(cursor: string): boolean {
    if (cursor.length === 0 || this.seen.has(cursor)) { return false; }
    this.seen.add(cursor);
    return true;
  }
}
