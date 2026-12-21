import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { huks } from '@kit.UniversalKeystoreKit';
import { util } from '@kit.ArkTS';
import { AccountVaultPayload } from '../model/AccountModels';

interface EncryptedAccountPayload {
  nonce: string;
  cipher: string;
}

export class SecureAccountVault {
  private static readonly STORE_NAME: string = 'weibo_account_vault_v1';
  private static readonly PAYLOAD_KEY: string = 'encryptedAccounts';
  private static readonly KEY_ALIAS: string = 'weibo.account.vault.aes.gcm.v1';
  private static readonly AAD: Uint8Array = new util.TextEncoder().encodeInto('weibo-account-vault-v1');
  private readonly base64: util.Base64Helper = new util.Base64Helper();
  private store: preferences.Preferences | undefined = undefined;

  async initialize(context: common.Context): Promise<void> {
    try {
      this.store = await preferences.getPreferences(context, SecureAccountVault.STORE_NAME);
      await this.ensureKey();
    } catch (error) {
      console.error('SecureAccountVault.initialize failed');
      throw error as Error;
    }
  }

  async load(): Promise<AccountVaultPayload> {
    try {
      const store: preferences.Preferences | undefined = this.store;
      if (store === undefined) {
        return new AccountVaultPayload();
      }
      const encoded: string = store.getSync(SecureAccountVault.PAYLOAD_KEY, '') as string;
      if (encoded.length === 0) {
        return new AccountVaultPayload();
      }
      try {
        const envelope: EncryptedAccountPayload = JSON.parse(encoded) as EncryptedAccountPayload;
        const plain: string = await this.decrypt(envelope);
        const payload: AccountVaultPayload = JSON.parse(plain) as AccountVaultPayload;
        return payload.version === 1 ? payload : new AccountVaultPayload();
      } catch (error) {
        return new AccountVaultPayload();
      }
    } catch (error) {
      console.error('SecureAccountVault.load failed');
      throw error as Error;
    }
  }

  async save(payload: AccountVaultPayload): Promise<void> {
    try {
      const store: preferences.Preferences | undefined = this.store;
      if (store === undefined) {
        return;
      }
      const envelope: EncryptedAccountPayload = await this.encrypt(JSON.stringify(payload));
      store.putSync(SecureAccountVault.PAYLOAD_KEY, JSON.stringify(envelope));
      await store.flush();
    } catch (error) {
      console.error('SecureAccountVault.save failed');
      throw error as Error;
    }
  }

  private async ensureKey(): Promise<void> {
    try {
      const empty: huks.HuksOptions = { properties: [] };
      if (await huks.isKeyItemExist(SecureAccountVault.KEY_ALIAS, empty)) {
        return;
      }
      await huks.generateKeyItem(SecureAccountVault.KEY_ALIAS, {
        properties: [{
          tag: huks.HuksTag.HUKS_TAG_ALGORITHM,
          value: huks.HuksKeyAlg.HUKS_ALG_AES
        }, {
          tag: huks.HuksTag.HUKS_TAG_KEY_SIZE,
          value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256
        }, {
          tag: huks.HuksTag.HUKS_TAG_PURPOSE,
          value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT | huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT
        }]
      });
    } catch (error) {
      console.error('SecureAccountVault.ensureKey failed');
      throw error as Error;
    }
  }

  private operationProperties(purpose: huks.HuksKeyPurpose, nonce: Uint8Array,
    authTag: Uint8Array | undefined = undefined): huks.HuksParam[] {
    const properties: huks.HuksParam[] = [{
      tag: huks.HuksTag.HUKS_TAG_ALGORITHM,
      value: huks.HuksKeyAlg.HUKS_ALG_AES
    }, {
      tag: huks.HuksTag.HUKS_TAG_KEY_SIZE,
      value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256
    }, {
      tag: huks.HuksTag.HUKS_TAG_PURPOSE,
      value: purpose
    }, {
      tag: huks.HuksTag.HUKS_TAG_PADDING,
      value: huks.HuksKeyPadding.HUKS_PADDING_NONE
    }, {
      tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE,
      value: huks.HuksCipherMode.HUKS_MODE_GCM
    }, {
      tag: huks.HuksTag.HUKS_TAG_NONCE,
      value: nonce
    }, {
      tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA,
      value: SecureAccountVault.AAD
    }];
    if (authTag !== undefined) {
      properties.push({ tag: huks.HuksTag.HUKS_TAG_AE_TAG, value: authTag });
    }
    return properties;
  }

  private async encrypt(value: string): Promise<EncryptedAccountPayload> {
    if (canIUse('SystemCapability.Security.CryptoFramework.Rand')) {
      try {
        // @SuppressWarnings syscap
        const nonce: Uint8Array = cryptoFramework.createRandom().generateRandomSync(12).data;
        const options: huks.HuksOptions = {
          properties: this.operationProperties(huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT, nonce),
          inData: new util.TextEncoder().encodeInto(value)
        };
        const session: huks.HuksSessionHandle = await huks.initSession(SecureAccountVault.KEY_ALIAS, options);
        const result: huks.HuksReturnResult = await huks.finishSession(session.handle, options);
        const cipher: Uint8Array = result.outData ?? new Uint8Array();
        return {
          nonce: this.base64.encodeToStringSync(nonce),
          cipher: this.base64.encodeToStringSync(cipher)
        };
      } catch (error) {
        console.error('SecureAccountVault.encrypt failed');
        throw error as Error;
      }
    }
    throw new Error('Required system capability unavailable for encrypt');
  }

  private async decrypt(envelope: EncryptedAccountPayload): Promise<string> {
    try {
      const nonce: Uint8Array = this.base64.decodeSync(envelope.nonce);
      const cipher: Uint8Array = this.base64.decodeSync(envelope.cipher);
      if (cipher.length <= 16) {
        throw new Error('Invalid encrypted account payload');
      }
      const options: huks.HuksOptions = {
        properties: this.operationProperties(huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT, nonce,
          cipher.slice(cipher.length - 16)),
        inData: cipher.slice(0, cipher.length - 16)
      };
      const session: huks.HuksSessionHandle = await huks.initSession(SecureAccountVault.KEY_ALIAS, options);
      const result: huks.HuksReturnResult = await huks.finishSession(session.handle, options);
      return new util.TextDecoder().decodeToString(result.outData ?? new Uint8Array());
    } catch (error) {
      console.error('SecureAccountVault.decrypt failed');
      throw error as Error;
    }
  }
}

export const secureAccountVault: SecureAccountVault = new SecureAccountVault();
