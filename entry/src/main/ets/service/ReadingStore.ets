import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { WeiboPost } from '../model/WeiboModels';
import { UserContentLimits } from '../common/constants/UserContentLimits';

function clipped(value: string, limit: number): string {
  if (value.length <= limit) { return value; }
  const last = value.charCodeAt(limit - 2);
  return value.slice(0, last >= 0xD800 && last <= 0xDBFF ? limit - 2 : limit - 1) + '…';
}

export class ReadingEntry {
  id: string = '';
  author: string = '';
  quote?: string;
  text: string = '';

  constructor(post: WeiboPost) {
    this.id = post.id;
    this.author = clipped(post.user.name, UserContentLimits.READING_NAME);
    this.text = clipped(post.text, UserContentLimits.READING_TEXT);
    if (post.repost && !post.repost.unavailable) {
      this.quote = clipped('@' + post.repost.user.name + '：' + post.repost.text, UserContentLimits.READING_TEXT);
    }
  }
}

export class ReadingGroup {
  name: string = '';
  authors: string[] = [];
}

export class ReadingData {
  groups: ReadingGroup[] = [];
  following: ReadingEntry[] = [];
  enabled: boolean = false;
  hotAnchor: string = '';
  followingAnchor: string = '';
  large: boolean = false;
  rules: string[] = [];
  focus: string[] = [];
  history: ReadingEntry[] = [];
  hot: ReadingEntry[] = [];
}

export interface ReadingStorage {
  read(key: string): string;
  write(key: string, value: string, onFailure: () => void): void;
}

class LocalReadingStorage implements ReadingStorage {
  private store?: preferences.Preferences;

  initialize(context: common.Context): void {
    try { this.store = preferences.getPreferencesSync(context, { name: 'weilan_reading_v1' }); }
    catch (_) { this.store = undefined; }
  }

  read(key: string): string {
    try {
      if (!this.store) { throw new Error('unavailable'); }
      return this.store.getSync(key, '') as string;
    } catch (error) {
      console.warn('ReadingStore.read failed');
      throw error as Error;
    }
  }

  write(key: string, value: string, onFailure: () => void): void {
    try {
      if (!this.store) { throw new Error('unavailable'); }
      const prefs = this.store;
      const previous = this.read(key);
      prefs.putSync(key, value);
      prefs.flush().catch((): void => {
        try {
          if (prefs.getSync(key, '') === value) { prefs.putSync(key, previous); }
        } finally { onFailure(); }
      });
    } catch (error) {
      console.warn('ReadingStore.write failed');
      return onFailure();
    }
  }
}

@ObservedV2
export class ReadingStore {
  @Trace data: ReadingData = new ReadingData();
  @Trace activeGroup: string = '';
  @Trace focusOnly: boolean = false;
  @Trace failed: boolean = false;
  @Trace accountRevision: number = 0;
  // 清空或删除期间已在途的首页读取不能回填离线快照。
  private cacheRevision: number = 0;

  get cacheGeneration(): number { return this.cacheRevision; }

  private writeSequence: number = 0;
  private key: string = '';
  private readonly storage: ReadingStorage;

  constructor(storage: ReadingStorage) { this.storage = storage; }

  setAccount(account: string): void {
    const key = account.length > 0 ? 'user_' + account : 'guest';
    if (this.key === key) { return; }
    this.key = key;
    this.accountRevision++;
    this.cacheRevision++;
    this.activeGroup = '';
    this.focusOnly = false;
    this.data = new ReadingData();
    this.failed = false;
    try {
      const raw = this.storage.read(key);
      if (!raw) { return; }
      const saved = JSON.parse(raw) as ReadingData;
      if (typeof saved.enabled !== 'boolean' || !Array.isArray(saved.rules) ||
        !saved.rules.every((rule: string): boolean => typeof rule === 'string') ||
        !this.valid(saved.history) || !this.valid(saved.hot)) {
        this.failed = true;
        return;
      }
      if (!Array.isArray(saved.focus) || !saved.focus.every((id: string): boolean => typeof id === 'string')) {
        saved.focus = [];
      }
      saved.following = saved.enabled && account && this.valid(saved.following) ?
        saved.following.slice(0, UserContentLimits.READING_FEED_LIMIT) : [];
      const groups: ReadingGroup[] = [];
      if (account && Array.isArray(saved.groups)) {
        for (const group of saved.groups) {
          if (groups.length >= UserContentLimits.READING_GROUPS) { break; }
          if (!group || typeof group.name !== 'string' || !group.name.trim() ||
            group.name.length > UserContentLimits.READING_GROUP_NAME || !Array.isArray(group.authors) ||
            groups.some((item: ReadingGroup): boolean => item.name.toLowerCase() === group.name.trim().toLowerCase())) {
            continue;
          }
          const authors = group.authors.filter((id: string): boolean => typeof id === 'string' && id.length > 0);
          groups.push({ name: group.name.trim(), authors: Array.from(new Set<string>(authors)).slice(0, UserContentLimits.READING_FOCUS) });
        }
      }
      saved.groups = groups;
      saved.large = saved.large === true;
      saved.hotAnchor = saved.enabled && typeof saved.hotAnchor === 'string' ? saved.hotAnchor : '';
      saved.followingAnchor = saved.enabled && typeof saved.followingAnchor === 'string' ? saved.followingAnchor : '';
      saved.history = saved.enabled ? saved.history.slice(0, UserContentLimits.READING_HISTORY) : [];
      saved.hot = saved.enabled ? saved.hot.slice(0, UserContentLimits.READING_FEED_LIMIT) : [];
      saved.focus = account ? saved.focus.slice(0, UserContentLimits.READING_FOCUS) : [];
      saved.rules = saved.rules.slice(0, UserContentLimits.READING_RULES);
      this.data = saved;
    } catch (_) { this.failed = true; }
  }

  private valid(entries: ReadingEntry[]): boolean {
    return Array.isArray(entries) && entries.every((item: ReadingEntry): boolean =>
      item !== null && typeof item.id === 'string' && typeof item.author === 'string' && typeof item.text === 'string' &&
      item.text.length <= UserContentLimits.READING_TEXT &&
      (item.quote === undefined || (typeof item.quote === 'string' && item.quote.length <= UserContentLimits.READING_TEXT)));
  }

  private snapshot(): ReadingData {
    const data = this.data;
    return { focus: data.focus, large: data.large, enabled: data.enabled, rules: data.rules,
      history: data.history, hot: data.hot, following: data.following, groups: data.groups,
      hotAnchor: data.hotAnchor, followingAnchor: data.followingAnchor };
  }

  private persist(next: ReadingData): void {
    try {
      if (!this.key) { this.failed = true; return; }
      const revision = this.accountRevision;
      const previous = this.data;
      const previousFocus = this.focusOnly;
      const previousGroup = this.activeGroup;
      const sequence = ++this.writeSequence;
      this.storage.write(this.key, JSON.stringify(next), (): void => {
        if (revision !== this.accountRevision || this.writeSequence !== sequence) { return; }
        this.data = previous;
        this.focusOnly = previousFocus;
        this.activeGroup = previousGroup;
        this.failed = true;
      });
      this.data = next;
      this.failed = false;
    } catch (_) { this.failed = true; }
  }

  createGroup(input: string): boolean {
    const name = input.trim();
    if (!this.key.startsWith('user_') || !name || name.length > UserContentLimits.READING_GROUP_NAME ||
      this.data.groups.length >= UserContentLimits.READING_GROUPS ||
      this.data.groups.some((group: ReadingGroup): boolean => group.name.toLowerCase() === name.toLowerCase())) {
      return false;
    }
    const next = this.snapshot();
    next.groups = next.groups.concat([{ name: name, authors: [] }]);
    this.persist(next);
    return !this.failed;
  }

  deleteGroup(name: string): void {
    const next = this.snapshot();
    next.groups = next.groups.filter((group: ReadingGroup): boolean => group.name !== name);
    this.persist(next);
    if (!this.failed && this.activeGroup === name) { this.activeGroup = ''; }
  }

  selectGroup(name: string, focus: boolean = false): void {
    this.focusOnly = focus && this.data.focus.length > 0;
    this.activeGroup = !this.focusOnly && this.data.groups.some((group: ReadingGroup): boolean =>
      group.name === name) ? name : '';
  }

  selectedAuthors(): string[] | undefined {
    if (this.focusOnly) { return this.data.focus; }
    return this.data.groups.find((group: ReadingGroup): boolean => group.name === this.activeGroup)?.authors;
  }

  toggleFocus(id: string, name: string = ''): void {
    if (!id || !this.key.startsWith('user_')) { return; }
    const next = this.snapshot();
    const members = name ? next.groups.find((group: ReadingGroup): boolean => group.name === name)?.authors : next.focus;
    if (!members) { return; }
    const authors = members.includes(id) ? members.filter((value: string): boolean => value !== id) : [id].concat(members);
    if (authors.length > UserContentLimits.READING_FOCUS) { this.failed = true; return; }
    if (name) {
      next.groups = next.groups.map((group: ReadingGroup): ReadingGroup =>
        group.name === name ? { name: name, authors: authors } : group);
    } else {
      next.focus = authors;
    }
    this.persist(next);
    if (this.data.focus.length === 0) { this.focusOnly = false; }
  }

  clearFocus(): void {
    const next = this.snapshot();
    next.focus = [];
    this.persist(next);
    if (!this.failed) { this.focusOnly = false; }
  }

  useLarge(value: boolean): void {
    const next = this.snapshot();
    next.large = value;
    this.persist(next);
  }

  enable(value: boolean): void {
    if (this.data.enabled !== value) { this.cacheRevision++; }
    const next = this.snapshot();
    next.enabled = value;
    if (!value) { this.clearSaved(next); }
    this.persist(next);
  }

  private clearSaved(next: ReadingData): void {
    next.hot = [];
    next.following = [];
    next.history = [];
    next.hotAnchor = '';
    next.followingAnchor = '';
  }

  clear(): void {
    this.cacheRevision++;
    const next = this.snapshot();
    this.clearSaved(next);
    this.persist(next);
  }

  savePositions(hot: string, following: string): void {
    const next = this.snapshot();
    if (!next.enabled || (next.hotAnchor === hot && next.followingAnchor === following)) { return; }
    next.hotAnchor = hot;
    next.followingAnchor = following;
    this.persist(next);
  }

  hasReadingData(): boolean {
    return this.hasSavedPosts() || this.data.hotAnchor.length > 0 || this.data.followingAnchor.length > 0;
  }

  hasSavedPosts(): boolean {
    return this.data.enabled && (this.data.history.length + this.data.hot.length + this.data.following.length > 0);
  }

  search(items: ReadingEntry[], input: string): ReadingEntry[] {
    const query = input.trim().toLowerCase();
    return !query ? items : items.filter((item: ReadingEntry): boolean =>
      item.author.toLowerCase().includes(query) || item.text.toLowerCase().includes(query) ||
      (item.quote ?? '').toLowerCase().includes(query));
  }

  remove(id: string): void {
    this.cacheRevision++;
    const next = this.snapshot();
    const keep = (item: ReadingEntry): boolean => item.id !== id;
    next.history = next.history.filter(keep);
    next.hot = next.hot.filter(keep);
    next.following = next.following.filter(keep);
    if (next.hotAnchor === id) { next.hotAnchor = ''; }
    if (next.followingAnchor === id) { next.followingAnchor = ''; }
    this.persist(next);
  }

  enrich(post: WeiboPost, revision: number): void {
    if (this.accountRevision !== revision || !this.data.enabled || !post.id || post.unavailable ||
      !this.data.history.some((item: ReadingEntry): boolean => item.id === post.id)) { return; }
    const entry = new ReadingEntry(post);
    const current = this.data.history.find((item: ReadingEntry): boolean => item.id === entry.id);
    if (current && current.text === entry.text && current.author === entry.author && current.quote === entry.quote) { return; }
    const replace = (item: ReadingEntry): ReadingEntry => item.id === post.id ? entry : item;
    const next = this.snapshot();
    next.history = next.history.map(replace);
    next.hot = next.hot.map(replace);
    next.following = next.following.map(replace);
    this.persist(next);
  }

  addRule(input: string): void {
    const rule = input.trim().toLowerCase();
    if (rule === '@' || rule === '#') { this.failed = true; return; }
    if (!rule || this.data.rules.includes(rule)) { return; }
    if (rule.length > UserContentLimits.READING_RULE_LENGTH || this.data.rules.length >= UserContentLimits.READING_RULES) {
      this.failed = true;
      return;
    }
    const next = this.snapshot();
    next.rules = [rule].concat(next.rules);
    this.persist(next);
  }

  removeRule(rule: string): void {
    const next = this.snapshot();
    next.rules = next.rules.filter((value: string): boolean => value !== rule);
    this.persist(next);
  }

  visible(post: WeiboPost): boolean {
    if (this.data.rules.length === 0) { return true; }
    const text = post.text.toLowerCase();
    const source = post.source.trim().toLowerCase();
    const name = post.user.name.toLowerCase();
    return !this.data.rules.some((rule: string): boolean => rule.startsWith('@') ?
      rule.slice(1) === name || rule.slice(1) === post.user.id.toLowerCase() :
      rule.startsWith('#') ? rule.slice(1) === source : text.includes(rule)) &&
      (!post.repost || this.visible(post.repost));
  }

  private snapshotPost(post: WeiboPost): ReadingEntry {
    const item = new ReadingEntry(post);
    const existing = this.data.history.find((saved: ReadingEntry): boolean => saved.id === post.id);
    if (existing && post.isLongText && existing.text.length > item.text.length) { item.text = existing.text; }
    if (existing && !post.repost) { item.quote = existing.quote; }
    return item;
  }

  visit(post: WeiboPost): void {
    if (!this.data.enabled || !post.id || post.unavailable) { return; }
    const item = this.snapshotPost(post);
    const items = [item].concat(this.data.history.filter((item: ReadingEntry): boolean =>
      item.id !== post.id)).slice(0, UserContentLimits.READING_HISTORY);
    const next = this.snapshot();
    next.history = items;
    this.persist(next);
  }

  cacheHot(posts: WeiboPost[]): void { this.cacheFeed(posts, false); }

  cacheFeed(posts: WeiboPost[], following: boolean): void {
    if (following && !this.key.startsWith('user_')) { return; }
    if (!this.data.enabled) { return; }
    const items: ReadingEntry[] = [];
    const seen = new Set<string>();
    for (const post of posts) {
      if (!post.id || seen.has(post.id) || post.unavailable || !this.visible(post)) { continue; }
      seen.add(post.id);
      items.push(this.snapshotPost(post));
      if (items.length === UserContentLimits.READING_FEED_LIMIT) { break; }
    }
    if (!items.length) { return; }
    const next = this.snapshot();
    if (following) { next.following = items; } else { next.hot = items; }
    this.persist(next);
  }
}

export const readingStorage = new LocalReadingStorage();
export const readingStore = new ReadingStore(readingStorage);
