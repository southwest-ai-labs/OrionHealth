import { b64u, canonical } from '../crypto/index';

export type EdgeBlobTipo = 'ckpt' | 'backup' | 'mbox' | 'recovery' | 'bundle';

export const EDGE_MIN_BLOB_BYTES = 4096;
export const EDGE_MAX_BLOB_BYTES = 8 * 1024 * 1024;

export interface PqDeviceIdentity {
  devId: string;
  pubKeyB64u: string;
  sign(message: Uint8Array): Promise<Uint8Array> | Uint8Array;
}

export interface EdgeBlobMeta {
  tipo: EdgeBlobTipo;
  blobId: string;
  r2Key: string;
  sizeBytes: number;
  epoch: number;
  updatedAt: number;
}

export interface EdgeQuotaInfo {
  day: string;
  writesUsed: number;
  writesMax: number;
  bytesUsed: number;
  bytesMax: number;
}

/**
 * Pads an encrypted blob to a power-of-2 bucket (>= 4 KiB, <= 8 MiB)
 * with a 4-byte big-endian length prefix so `swal-edge` never learns exact sizes.
 */
export function padBlobPowerOfTwo(plaintextCiphertext: Uint8Array): Uint8Array {
  const needed = 4 + plaintextCiphertext.byteLength;
  if (needed > EDGE_MAX_BLOB_BYTES) {
    throw new Error(`Blob exceeds max size (${EDGE_MAX_BLOB_BYTES} bytes)`);
  }
  let bucket = EDGE_MIN_BLOB_BYTES;
  while (bucket < needed) bucket *= 2;

  const out = new Uint8Array(bucket);
  const view = new DataView(out.buffer);
  view.setUint32(0, plaintextCiphertext.byteLength, false);
  out.set(plaintextCiphertext, 4);
  if (bucket > needed && typeof crypto !== 'undefined' && crypto.getRandomValues) {
    // Fill padding with random bytes in <= 64 KiB chunks (WebCrypto limit)
    for (let offset = needed; offset < bucket; offset += 65536) {
      const len = Math.min(65536, bucket - offset);
      crypto.getRandomValues(out.subarray(offset, offset + len));
    }
  }
  return out;
}

export function unpadBlobPowerOfTwo(padded: Uint8Array): Uint8Array {
  if (padded.byteLength < EDGE_MIN_BLOB_BYTES) {
    throw new Error('Padded blob smaller than minimum bucket');
  }
  const view = new DataView(padded.buffer, padded.byteOffset, padded.byteLength);
  const len = view.getUint32(0, false);
  if (4 + len > padded.byteLength) {
    throw new Error('Corrupted blob length prefix');
  }
  return padded.slice(4, 4 + len);
}

export interface EdgeClientOptions {
  /** Same-origin base URL, e.g. `https://orionhealth.swal.network` */
  baseUrl?: string;
  appId?: string;
  instId: string;
  identity: PqDeviceIdentity;
  fetchImpl?: typeof fetch;
  nowSec?: () => number;
}

export class SwalEdgeClient {
  private readonly baseUrl: string;
  private readonly appId: string;
  private readonly instId: string;
  private readonly identity: PqDeviceIdentity;
  private readonly fetchImpl: typeof fetch;
  private readonly nowSec: () => number;
  private token: string | null = null;

  constructor(opts: EdgeClientOptions) {
    this.baseUrl = (opts.baseUrl ?? 'https://orionhealth.swal.network').replace(/\/$/, '');
    this.appId = opts.appId ?? 'orionhealth';
    this.instId = opts.instId;
    this.identity = opts.identity;
    this.fetchImpl = opts.fetchImpl ?? fetch;
    this.nowSec = opts.nowSec ?? (() => Math.floor(Date.now() / 1000));
  }

  async activate(): Promise<{ ok: boolean; epoch: number }> {
    const ts = this.nowSec();
    const msg = canonical([
      'swal-edge-activate/v1',
      this.appId,
      this.instId,
      this.identity.devId,
      ts,
    ]);
    const sig = await this.identity.sign(msg);
    const res = await this.fetchImpl(`${this.baseUrl}/v1/activate`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        inst: this.instId,
        pubKey: this.identity.pubKeyB64u,
        sig: b64u(sig),
        ts,
      }),
    });
    if (!res.ok) throw new Error(`swal-edge activate failed (${res.status})`);
    return (await res.json()) as { ok: boolean; epoch: number };
  }

  async authenticate(): Promise<string> {
    const ts = this.nowSec();
    const msg = canonical([
      'swal-edge-auth/v1',
      this.appId,
      this.instId,
      this.identity.devId,
      ts,
    ]);
    const sig = await this.identity.sign(msg);
    const res = await this.fetchImpl(`${this.baseUrl}/v1/auth`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        inst: this.instId,
        dev: this.identity.devId,
        ts,
        sig: b64u(sig),
      }),
    });
    if (!res.ok) throw new Error(`swal-edge auth failed (${res.status})`);
    const data = (await res.json()) as { token: string };
    this.token = data.token;
    return data.token;
  }

  private async authHeader(): Promise<Record<string, string>> {
    const tok = this.token ?? (await this.authenticate());
    return { authorization: `Bearer ${tok}` };
  }

  private async fetchWithAuth(url: string, init: RequestInit): Promise<Response> {
    const firstHeaders = { ...(init.headers as Record<string, string> | undefined), ...(await this.authHeader()) };
    const res = await this.fetchImpl(url, { ...init, headers: firstHeaders });
    if (res.status !== 401) return res;
    // Token may have expired (>24h): clear cache and retry once with a fresh token
    this.token = null;
    const retryHeaders = { ...(init.headers as Record<string, string> | undefined), ...(await this.authHeader()) };
    return this.fetchImpl(url, { ...init, headers: retryHeaders });
  }

  async putEncryptedBlob(
    tipo: EdgeBlobTipo,
    blobId: string,
    encryptedBytes: Uint8Array,
  ): Promise<{ ok: boolean; size: number }> {
    const padded = padBlobPowerOfTwo(encryptedBytes);
    const body = new ArrayBuffer(padded.byteLength);
    new Uint8Array(body).set(padded);
    const res = await this.fetchWithAuth(
      `${this.baseUrl}/v1/${this.instId}/blob/${tipo}/${blobId}`,
      {
        method: 'PUT',
        body,
      },
    );
    if (!res.ok) throw new Error(`swal-edge putBlob failed (${res.status})`);
    return (await res.json()) as { ok: boolean; size: number };
  }

  async getEncryptedBlob(tipo: EdgeBlobTipo, blobId: string): Promise<Uint8Array | null> {
    const res = await this.fetchWithAuth(
      `${this.baseUrl}/v1/${this.instId}/blob/${tipo}/${blobId}`,
      {
        method: 'GET',
      },
    );
    if (res.status === 404) return null;
    if (!res.ok) throw new Error(`swal-edge getBlob failed (${res.status})`);
    const padded = new Uint8Array(await res.arrayBuffer());
    return unpadBlobPowerOfTwo(padded);
  }

  async listBlobs(sinceMs = 0): Promise<EdgeBlobMeta[]> {
    const res = await this.fetchWithAuth(
      `${this.baseUrl}/v1/${this.instId}/index?since=${sinceMs}`,
      {
        method: 'GET',
      },
    );
    if (!res.ok) throw new Error(`swal-edge listBlobs failed (${res.status})`);
    const data = (await res.json()) as { blobs: EdgeBlobMeta[] };
    return data.blobs;
  }

  async getQuota(): Promise<EdgeQuotaInfo> {
    const res = await this.fetchWithAuth(`${this.baseUrl}/v1/quota`, {
      method: 'GET',
    });
    if (!res.ok) throw new Error(`swal-edge getQuota failed (${res.status})`);
    return (await res.json()) as EdgeQuotaInfo;
  }
}
