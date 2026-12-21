import { VideoProgressConstants } from '../common/constants/VideoProgressConstants';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';

export interface VideoProgressStorage {
  load(): Promise<string>;
  save(value: string): Promise<void>;
}

export class VideoProgressIdentity {
  officialId: string;
  postId: string;
  url: string;
  constructor(officialId: string = '', postId: string = '', url: string = '') {
    this.officialId = officialId;
    this.postId = postId;
    this.url = url;
  }
}

export class VideoProgressRecord {
  scope: string = '';
  key: string = '';
  aliases: string[] = [];
  position: number = 0;
  duration: number = 0;
  completed: boolean = false;
  updatedAt: number = 0;
  version: number = 0;
}

interface VideoProgressPayload {
  version: number;
  records: VideoProgressRecord[];
}

/** Only hashes are used as aliases: signed URLs never enter persisted history. */
function progressDigest(value: string): string {
  if (canIUse('SystemCapability.Security.CryptoFramework.MessageDigest')) {
    try {
      // @SuppressWarnings syscap
      const digest: cryptoFramework.Md = cryptoFramework.createMd('SHA256');
      const data: cryptoFramework.DataBlob = { data: new util.TextEncoder().encodeInto(value) };
      digest.updateSync(data);
      return Array.from(digest.digestSync().data).map((part: number): string => part.toString(16).padStart(2, '0')).join('');
    } catch (error) {
      console.error('VideoProgressService.progressDigest failed');
      throw error as Error;
    }
  }
  throw new Error('Required system capability unavailable for progressDigest');
}

@ObservedV2
export class VideoProgressService {
  static readonly MAX_RECORDS: number = VideoProgressConstants.MAX_RECORDS;
  static readonly RETENTION_MS: number = VideoProgressConstants.RETENTION_MS;
  static readonly SAVE_INTERVAL_MS: number = VideoProgressConstants.SAVE_INTERVAL_MS;
  private static readonly MAX_ALIASES: number = VideoProgressConstants.MAX_ALIASES;
  @Trace revision: number = 0;
  private records: VideoProgressRecord[] = [];
  private redirects: Map<string, string> = new Map<string, string>();
  private storage: VideoProgressStorage | undefined;
  private initialization: Promise<void> | undefined = undefined;
  private ready: boolean = false;
  private canPersist: boolean = false;
  private account: string = '';
  private deletedScopes: Set<string> = new Set<string>();
  private nextOwner: number = 0;
  private activeOwner: number = 0;
  private activeKey: string = '';
  private dirty: boolean = false;
  private timer: number | undefined = undefined;
  private writes: Promise<void> = Promise.resolve();

  constructor(storage: VideoProgressStorage | undefined = undefined) { this.storage = storage; }

  initialize(storage: VideoProgressStorage | undefined = undefined): Promise<void> {
    if (this.initialization === undefined) {
      if (storage !== undefined) { this.storage = storage; }
      this.initialization = this.load();
    }
    return this.initialization;
  }

  private async load(): Promise<void> {
    try {
      const text: string = await this.storage?.load() ?? '';
      this.canPersist = true;
      if (text.length > 0) {
        const payload: VideoProgressPayload = JSON.parse(text) as VideoProgressPayload;
        if (payload !== null && payload.version === 1 && Array.isArray(payload.records)) {
          this.records = payload.records.filter((record: VideoProgressRecord): boolean => this.valid(record));
          this.prune();
          this.records.forEach((record: VideoProgressRecord): void => { this.revision = Math.max(this.revision, record.version); });
        }
      }
    } catch (_error) {
      hilog.warn(0, 'VideoProgress', 'history unavailable; using in-memory progress');
    }
    this.ready = true;
    this.revision += 1;
    if (this.dirty) { this.flush(); }
  }

  private valid(record: VideoProgressRecord): boolean {
    return record !== null && typeof record === 'object' && typeof record.scope === 'string' &&
      !this.deletedScopes.has(record.scope) && typeof record.key === 'string' && record.key.startsWith(record.scope + '|') &&
      /^[opu]:[a-f0-9]{64}$/.test(record.key.substring(record.scope.length + 1)) &&
      Array.isArray(record.aliases) && record.aliases.length <= VideoProgressService.MAX_ALIASES &&
      record.aliases.every((alias: string): boolean => typeof alias === 'string' && /^[opu]:[a-f0-9]{64}$/.test(alias)) &&
      Number.isFinite(record.position) && record.position >= 0 && Number.isFinite(record.duration) &&
      record.duration > 0 && record.position <= record.duration && typeof record.completed === 'boolean' &&
      Number.isFinite(record.updatedAt) && record.updatedAt <= Date.now() &&
      record.updatedAt > Date.now() - VideoProgressService.RETENTION_MS && Number.isSafeInteger(record.version) && record.version >= 0;
  }

  setAccount(userId: string): void {
    if (this.account === userId) { return; }
    this.release(this.activeOwner);
    this.account = userId;
    hilog.info(0, 'VideoProgress', 'account scope changed; owner invalidated');
    this.revision += 1;
  }

  invalidateWriter(): void {
    this.release(this.activeOwner);
    this.revision += 1;
  }

  removeAccount(userId: string): void {
    const scope: string = this.scope(userId);
    this.deletedScopes.add(scope);
    this.records = this.records.filter((record: VideoProgressRecord): boolean => record.scope !== scope);
    if (userId === this.account) {
      this.release(this.activeOwner);
      this.account = '';
    }
    this.changed(true);
  }

  private scope(userId: string): string { return userId.length === 0 ? 'guest' : 'account:' + userId; }
  accountId(): string { return this.account; }

  bind(identity: VideoProgressIdentity): string {
    if (!this.ready) { return ''; }
    const aliases: string[] = [];
    try {
      if (identity.officialId.length > 0) { aliases.push('o:' + progressDigest(identity.officialId)); }
      if (identity.postId.length > 0) { aliases.push('p:' + progressDigest(identity.postId)); }
      if (identity.url.length > 0) { aliases.push('u:' + progressDigest(identity.url)); }
    } catch (_error) { return ''; }
    if (aliases.length === 0) { return ''; }
    const scope: string = this.scope(this.account);
    this.deletedScopes.delete(scope);
    const official: string = aliases.find((alias: string): boolean => alias.startsWith('o:')) ?? '';
    let matches: VideoProgressRecord[] = this.records.filter((record: VideoProgressRecord): boolean => {
      const previousOfficial: string = record.aliases.find((alias: string): boolean => alias.startsWith('o:')) ?? '';
      return record.scope === scope && !(official.length > 0 && previousOfficial.length > 0 && official !== previousOfficial) &&
        record.aliases.some((alias: string): boolean => aliases.includes(alias));
    });
    // Without an official id, ambiguous post/URL aliases cannot merge two official videos.
    if (official.length === 0) {
      let selectedOfficial: string = '';
      for (const alias of aliases) {
        const candidate: VideoProgressRecord | undefined = matches.find((item: VideoProgressRecord): boolean => item.aliases.includes(alias));
        selectedOfficial = candidate?.aliases.find((item: string): boolean => item.startsWith('o:')) ?? '';
        if (selectedOfficial.length > 0) { break; }
      }
      if (selectedOfficial.length > 0) {
        matches = matches.filter((item: VideoProgressRecord): boolean =>
          !item.aliases.some((alias: string): boolean => alias.startsWith('o:')) || item.aliases.includes(selectedOfficial));
      }
    }
    matches.sort((a: VideoProgressRecord, b: VideoProgressRecord): number => b.version - a.version);
    const record: VideoProgressRecord = matches[0] ?? new VideoProgressRecord();
    if (matches.length === 0) {
      record.scope = scope;
      record.key = scope + '|' + aliases[0];
      this.records.push(record);
    }
    const previousAliases: string = record.aliases.join(',');
    // Preserve the stable record key so already-mounted players keep the same binding.
    const allAliases: string[] = aliases.concat(record.aliases);
    matches.forEach((other: VideoProgressRecord): void => {
      if (other !== record) {
        allAliases.push(...other.aliases);
        this.redirects.set(other.key, record.key);
        if (this.activeKey === other.key) { this.activeKey = record.key; }
      }
    });
    const unique: string[] = record.aliases.concat(allAliases).filter((alias: string, index: number, items: string[]): boolean =>
      items.indexOf(alias) === index);
    const stable: string[] = unique.filter((alias: string): boolean => alias.startsWith('o:')).concat(
      unique.filter((alias: string): boolean => alias.startsWith('p:')).slice(0, VideoProgressConstants.MAX_POST_ALIASES));
    const urls: string[] = allAliases.filter((alias: string, index: number, items: string[]): boolean =>
      alias.startsWith('u:') && items.indexOf(alias) === index);
    record.aliases = stable.concat(urls.slice(0, VideoProgressService.MAX_ALIASES - stable.length));
    this.records = this.records.filter((other: VideoProgressRecord): boolean => !matches.includes(other) || other === record);
    record.updatedAt = Date.now();
    this.prune();
    if (matches.length !== 1 || previousAliases !== record.aliases.join(',')) { this.changed(); }
    else { this.dirty = true; this.scheduleSave(); }
    hilog.info(0, 'VideoProgress', 'bind key=%{public}s aliases=%{public}s pos=%{public}d dur=%{public}d done=%{public}s',
      videoProgressKeyLabel(record.key), aliases.map((alias: string): string => alias.substring(0, 14)).join(','),
      record.position, record.duration, record.completed.toString());
    return record.key;
  }

  read(key: string): VideoProgressRecord {
    const record: VideoProgressRecord | undefined = this.find(key);
    if (record === undefined) { return new VideoProgressRecord(); }
    const copy: VideoProgressRecord = new VideoProgressRecord();
    copy.scope = record.scope;
    copy.key = record.key;
    copy.aliases = record.aliases.slice();
    copy.position = record.position;
    copy.duration = record.duration;
    copy.completed = record.completed;
    copy.updatedAt = record.updatedAt;
    copy.version = record.version;
    return copy;
  }

  private find(key: string): VideoProgressRecord | undefined {
    const resolved: string = this.resolveKey(key);
    return this.records.find((record: VideoProgressRecord): boolean => record.key === resolved && record.scope === this.scope(this.account));
  }

  private resolveKey(key: string): string {
    let resolved: string = key;
    for (let count: number = 0; count < VideoProgressService.MAX_RECORDS; count += 1) {
      const next: string | undefined = this.redirects.get(resolved);
      if (next === undefined) { break; }
      resolved = next;
    }
    return resolved;
  }

  restorePosition(key: string, duration: number): number {
    const record: VideoProgressRecord | undefined = this.find(key);
    if (record === undefined || !Number.isFinite(duration) || duration <= 0) { return 0; }
    return !record.completed && record.position < duration ? record.position : 0;
  }

  begin(key: string): number {
    const record: VideoProgressRecord | undefined = this.find(key);
    if (record === undefined) { return 0; }
    this.activeOwner = ++this.nextOwner;
    this.activeKey = record.key;
    if (record.completed) {
      record.position = 0;
      record.completed = false;
      record.updatedAt = Date.now();
      record.version = ++this.revision;
      this.dirty = true;
    }
    this.revision += 1;
    hilog.info(0, 'VideoProgress', 'begin owner=%{public}d key=%{public}s pos=%{public}d',
      this.activeOwner, videoProgressKeyLabel(record.key), record.position);
    return this.activeOwner;
  }

  owns(owner: number): boolean { return owner > 0 && owner === this.activeOwner; }

  ownerMatches(owner: number, key: string): boolean {
    const bound: VideoProgressRecord | undefined = this.find(key);
    const active: VideoProgressRecord | undefined = this.find(this.activeKey);
    return this.owns(owner) && bound !== undefined && active !== undefined && bound.key === active.key;
  }

  update(owner: number, position: number, duration: number, completed: boolean = false): void {
    if (!this.owns(owner) || !Number.isFinite(position) || position < 0 ||
      !Number.isFinite(duration) || duration <= 0 || position > duration) { return; }
    const record: VideoProgressRecord | undefined = this.find(this.activeKey);
    if (record === undefined) { return; }
    hilog.info(0, 'VideoProgress', 'update owner=%{public}d key=%{public}s pos=%{public}d dur=%{public}d done=%{public}s',
      owner, videoProgressKeyLabel(record.key), position, duration, completed.toString());
    record.position = position;
    record.duration = duration;
    record.completed = completed;
    record.updatedAt = Date.now();
    record.version = this.revision + 1;
    this.changed(completed);
  }

  release(owner: number): void {
    if (!this.owns(owner)) { return; }
    hilog.info(0, 'VideoProgress', 'release owner=%{public}d', owner);
    this.activeOwner = 0;
    this.activeKey = '';
    this.flush();
  }

  private changed(immediate: boolean = false): void {
    this.revision += 1;
    this.dirty = true;
    if (immediate) { this.flush(); }
    else { this.scheduleSave(); }
  }

  private scheduleSave(): void {
    if (this.timer === undefined) {
      this.timer = setTimeout((): void => { this.timer = undefined; this.flush(); }, VideoProgressService.SAVE_INTERVAL_MS);
    }
  }

  private prune(): void {
    const cutoff: number = Date.now() - VideoProgressService.RETENTION_MS;
    this.records = this.records.filter((record: VideoProgressRecord): boolean => record.updatedAt > cutoff);
    this.records.sort((a: VideoProgressRecord, b: VideoProgressRecord): number => b.updatedAt - a.updatedAt);
    this.records = this.records.slice(0, VideoProgressService.MAX_RECORDS);
    const keys: Set<string> = new Set<string>(this.records.map((item: VideoProgressRecord): string => item.key));
    for (const key of this.redirects.keys()) {
      const target: string = this.resolveKey(key);
      if (!keys.has(target)) { this.redirects.delete(key); }
      else { this.redirects.set(key, target); }
    }
    while (this.redirects.size > VideoProgressService.MAX_RECORDS * VideoProgressService.MAX_ALIASES) {
      const oldest: string | undefined = this.redirects.keys().next().value;
      if (oldest === undefined) { break; }
      this.redirects.delete(oldest);
    }
  }

  flush(): Promise<void> {
    if (this.timer !== undefined) { clearTimeout(this.timer); this.timer = undefined; }
    const write: () => Promise<void> = async (): Promise<void> => {
      if (!this.ready || !this.canPersist || !this.dirty || this.storage === undefined) { return; }
      this.prune();
      const revision: number = this.revision;
      const payload: VideoProgressPayload = { version: 1, records: this.records };
      try {
        await this.storage.save(JSON.stringify(payload));
        if (revision === this.revision) { this.dirty = false; }
      } catch (_error) { hilog.warn(0, 'VideoProgress', 'history save failed; retaining in-memory progress'); }
    };
    this.writes = this.writes.then(write, write);
    return this.writes;
  }
}

export const videoProgress: VideoProgressService = new VideoProgressService();

/** Redacted identity for native diagnostics; no account id, URL or signature. */
export function videoProgressKeyLabel(key: string): string {
  const separator: number = key.indexOf('|');
  return separator >= 0 ? key.substring(separator + 1, separator + 15) : 'unbound';
}
