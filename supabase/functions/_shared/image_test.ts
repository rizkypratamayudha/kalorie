import { assertEquals } from 'jsr:@std/assert@1';
import { bytesToBase64, detectImageMime } from './image.ts';

Deno.test('detectImageMime identifies JPEG, PNG and WebP by magic bytes', () => {
  assertEquals(detectImageMime(new Uint8Array([0xff, 0xd8, 0xff, 0xe0])), 'image/jpeg');
  assertEquals(
    detectImageMime(new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])),
    'image/png',
  );
  assertEquals(
    detectImageMime(new Uint8Array([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50])),
    'image/webp',
  );
});

Deno.test('detectImageMime rejects unknown, truncated and non-WebP RIFF bytes', () => {
  assertEquals(detectImageMime(new Uint8Array([])), null);
  assertEquals(detectImageMime(new Uint8Array([0xff, 0xd8])), null);
  assertEquals(detectImageMime(new TextEncoder().encode('not an image')), null);
  assertEquals(detectImageMime(new TextEncoder().encode('GIF89a......')), null);
  // RIFF container that is not WebP (WAVE).
  assertEquals(
    detectImageMime(new Uint8Array([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x41, 0x56, 0x45])),
    null,
  );
});

Deno.test('bytesToBase64 encodes raw bytes', () => {
  assertEquals(bytesToBase64(new Uint8Array([0xff, 0xd8, 0xff])), '/9j/');
});
