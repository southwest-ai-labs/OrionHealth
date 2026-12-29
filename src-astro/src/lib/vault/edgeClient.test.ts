import { describe, expect, it, vi } from 'vitest';
import {
  EDGE_MIN_BLOB_BYTES,
  SwalEdgeClient,
  padBlobPowerOfTwo,
  unpadBlobPowerOfTwo,
} from './edgeClient';

describe('SwalEdgeClient & power-of-2 padding', () => {
  it('pads and unpads encrypted blobs to power-of-2 buckets (>= 4 KiB)', () => {
    const raw = new Uint8Array([1, 2, 3, 4, 5, 99]);
    const padded = padBlobPowerOfTwo(raw);
    expect(padded.byteLength).toBe(EDGE_MIN_BLOB_BYTES);
    expect(unpadBlobPowerOfTwo(padded)).toEqual(raw);

    const medium = new Uint8Array(5000);
    medium[0] = 7;
    medium[4999] = 13;
    const paddedMed = padBlobPowerOfTwo(medium);
    expect(paddedMed.byteLength).toBe(8192);
    expect(unpadBlobPowerOfTwo(paddedMed)).toEqual(medium);
  });

  it('activates, authenticates, puts and gets padded blobs', async () => {
    const stored = new Map<string, Uint8Array>();
    const fetchMock = vi.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url.endsWith('/v1/activate')) {
        return new Response(JSON.stringify({ ok: true, epoch: 1 }), { status: 201 });
      }
      if (url.endsWith('/v1/auth')) {
        return new Response(JSON.stringify({ token: 'v1.orionhealth.inst1.dev1.owner.1.9999999999.mac' }), {
          status: 200,
        });
      }
      if (url.includes('/blob/bundle/main') && init?.method === 'PUT') {
        const bytes = new Uint8Array(init.body as ArrayBuffer);
        stored.set('bundle/main', bytes);
        return new Response(JSON.stringify({ ok: true, size: bytes.byteLength }), { status: 200 });
      }
      if (url.includes('/blob/bundle/main') && init?.method === 'GET') {
        const bytes = stored.get('bundle/main');
        if (!bytes) return new Response(null, { status: 404 });
        const buf = new ArrayBuffer(bytes.byteLength);
        new Uint8Array(buf).set(bytes);
        return new Response(buf, { status: 200 });
      }
      return new Response(null, { status: 404 });
    });

    const client = new SwalEdgeClient({
      instId: 'inst1',
      identity: {
        devId: 'dev1',
        pubKeyB64u: 'pub',
        sign: () => new Uint8Array(32),
      },
      fetchImpl: fetchMock as unknown as typeof fetch,
      nowSec: () => 1_700_000_000,
    });

    expect(await client.activate()).toEqual({ ok: true, epoch: 1 });
    const payload = new Uint8Array([10, 20, 30, 40]);
    const put = await client.putEncryptedBlob('bundle', 'main', payload);
    expect(put).toEqual({ ok: true, size: 4096 });

    const got = await client.getEncryptedBlob('bundle', 'main');
    expect(got).toEqual(payload);
  });
});
