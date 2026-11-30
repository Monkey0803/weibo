export class AccountCookieRecord {
  readonly name: string;
  readonly value: string;
  readonly domain: string;
  readonly path: string;
  readonly expiresDate: string;
  readonly session: boolean;
  readonly httpOnly: boolean;
  readonly secure: boolean;

  constructor(name: string, value: string, domain: string, path: string, expiresDate: string,
    session: boolean, httpOnly: boolean, secure: boolean) {
    this.name = name;
    this.value = value;
    this.domain = domain;
    this.path = path;
    this.expiresDate = expiresDate;
    this.session = session;
    this.httpOnly = httpOnly;
    this.secure = secure;
  }
}

export class StoredAccountRecord {
  readonly userId: string;
  readonly cookies: AccountCookieRecord[];
  readonly updatedAt: number;

  constructor(userId: string, cookies: AccountCookieRecord[], updatedAt: number) {
    this.userId = userId;
    this.cookies = cookies;
    this.updatedAt = updatedAt;
  }
}

export class AccountVaultPayload {
  readonly version: number;
  readonly accounts: StoredAccountRecord[];
  readonly activeUserId: string;

  constructor(accounts: StoredAccountRecord[] = [], activeUserId: string = '') {
    this.version = 1;
    this.accounts = accounts;
    this.activeUserId = activeUserId;
  }
}

export class AccountSummary {
  readonly userId: string;
  readonly active: boolean;

  constructor(userId: string, active: boolean) {
    this.userId = userId;
    this.active = active;
  }
}
